import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:quotation/data/push_trace.dart';
import 'package:quotation/data/cloud_consent.dart';
import 'package:quotation/data/blocked_users_controller.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/sticker_unlock.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_bubble.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_editing.dart';
import 'package:quotation/data/dday_friend_models.dart';
import 'package:quotation/data/dday_invite_repository.dart';
import 'package:quotation/data/home_widget_sync.dart';
import 'package:quotation/data/widget_card_upload.dart';
import 'package:quotation/data/together_test_room.dart';
import 'package:quotation/data/user_profile_sync.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A friend's home-widget apply that has already been written on this phone.
class TogetherLayoutNotice {
  const TogetherLayoutNotice({
    required this.roomId,
    required this.roomTitle,
    required this.actorName,
    required this.stamp,
  });

  final String roomId;
  final String roomTitle;
  final String actorName;
  final String stamp;
}

/// Keeps local D-Days + membership friend lists in sync with Firestore.
class DdayCloudSync {
  DdayCloudSync._();

  static final _db = FirebaseFirestore.instance;
  static final Map<
    String,
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>
  >
  _roomSubs = {};
  static final Map<String, String> _seenLayoutNotify = {};

  /// Last widget-edit notice per `room|friend`, for the one-per-minute limit.
  static final Map<String, DateTime> _lastNoticeAt = {};
  static const _noticeGap = Duration(minutes: 1);
  static bool _started = false;
  static bool _roomsHooked = false;

  /// Fired after a friend's applied layout is saved on this phone.
  static void Function(TogetherLayoutNotice notice)? onRemoteWidgetEdit;

  static Future<void> start() async {
    if (!CloudConsent.accepted) return;
    await stop();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    _started = true;
    if (!_roomsHooked) {
      ddayController.addListener(_onRoomsChanged);
      _roomsHooked = true;
    }
    // Rooms saved under another account must not be pushed or drawn as
    // this one's (see DdayController.dropRoomsOutside).
    if (!await _adoptAccount(uid)) return;
    await UserProfileSync.upsertCurrentUser();
    unawaited(stickerUnlock.syncFromCloud());
    await pushOwnedDdays();
    await pullMemberships();
    _bindRoomWatches();
    unawaited(retryPendingLeaves());
  }

  /// Makes the saved rooms belong to [uid]. False when the account changed
  /// but its rooms could not be read (offline): sync waits for the next
  /// start rather than pushing the old account's rooms under this one.
  static Future<bool> _adoptAccount(String uid) async {
    final previous = await ddayController.roomsOwnerUid();
    if (previous == null || previous == uid) {
      if (previous == null) await ddayController.setRoomsOwnerUid(uid);
      return true;
    }
    try {
      final docs = await DdayInviteRepository.allMembershipsForUser(uid);
      final dropped = await ddayController.dropRoomsOutside({
        for (final d in docs) d.id,
      });
      debugPrint('Account changed: dropped $dropped rooms of the old account');
      await ddayController.setRoomsOwnerUid(uid);
      return true;
    } catch (e) {
      debugPrint('adopt account $uid: $e');
      _started = false;
      return false;
    }
  }

  static void _onRoomsChanged() {
    if (!_started) return;
    _bindRoomWatches();
  }

  /// Each open room listens to its own membership document.
  /// A document read is allowed for any signed-in user, so a friend sees
  /// character, background, and cheer updates without a collection query.
  static void _bindRoomWatches() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final ids = ddayController.items.map((e) => e.id).toSet();
    for (final id in _roomSubs.keys.toList()) {
      if (ids.contains(id)) continue;
      _roomSubs.remove(id)?.cancel();
      _layoutSig.remove(id);
    }
    for (final id in ids) {
      if (_roomSubs.containsKey(id)) continue;
      var first = true;
      _roomSubs[id] = _db
          .collection('dday_memberships')
          .doc(id)
          .snapshots()
          .listen((snap) async {
            final data = snap.data();
            if (data == null || !_started) return;
            togetherEditing.applyDoc(snap.id, data);
            // Someone opening/closing the decorator only touches `editLock`.
            // Skip the layout apply and the (heavy) widget redraw for that.
            final sig = (Map.of(data)..remove('editLock')).toString();
            if (!first && sig == _layoutSig[id]) return;
            _layoutSig[id] = sig;
            final notify = !first;
            first = false;
            try {
              final notice = await _applyMembershipDoc(
                snap.id,
                data,
                uid,
                notifyRemote: notify,
              );
              // My own unconfirmed write echoes back first; local state already
              // has it, and the server-confirmed snapshot redraws once.
              if (!snap.metadata.hasPendingWrites) {
                await HomeWidgetSync.syncDday();
              }
              if (notice != null) onRemoteWidgetEdit?.call(notice);
            } catch (e) {
              debugPrint('room watch $id: $e');
            }
          }, onError: (Object e) => debugPrint('room watch $id: $e'));
    }
  }

  /// Last membership doc per room without `editLock`, to spot presence-only
  /// snapshots.
  static final Map<String, String> _layoutSig = {};

  static Future<void> stop() async {
    for (final s in _roomSubs.values) {
      await s.cancel();
    }
    _roomSubs.clear();
    _layoutSig.clear();
    _started = false;
  }

  static Future<void> pushOwnedDdays() async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    for (final item in ddayController.items) {
      if (item.cloudOwnerUid != null && item.cloudOwnerUid != uid) {
        continue; // joined dday owned by someone else
      }
      try {
        await _db.collection('ddays').doc(item.id).set({
          'ownerUid': uid,
          'title': item.title,
          'targetDate': Timestamp.fromDate(
            DateTime(
              item.targetDate.year,
              item.targetDate.month,
              item.targetDate.day,
            ),
          ),
          'iconId': item.iconId,
          'repeatYearly': item.repeatYearly,
          'status': item.hasFriend ? 'paired' : 'solo',
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('pushOwnedDdays ${item.id}: $e');
      }
    }
  }

  static Future<void> pushDday(DdayItem item) async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    if (item.cloudOwnerUid != null && item.cloudOwnerUid != uid) return;
    await _db.collection('ddays').doc(item.id).set({
      'ownerUid': uid,
      'title': item.title,
      'targetDate': Timestamp.fromDate(
        DateTime(
          item.targetDate.year,
          item.targetDate.month,
          item.targetDate.day,
        ),
      ),
      'iconId': item.iconId,
      'repeatYearly': item.repeatYearly,
      'status': item.hasFriend ? 'paired' : 'solo',
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    try {
      await DdayInviteRepository.ensureHostMembership(item.id);
    } catch (e) {
      debugPrint('ensureHostMembership after pushDday: $e');
    }
  }

  /// Room name, date, icon and yearly repeat on the room's membership doc,
  /// which every member already listens to. Any member may write it, so an
  /// edit from a friend reaches everyone, not only the host's.
  /// A room without a membership doc (solo, never shared) has no one to tell.
  static Future<void> pushRoomInfo(DdayItem item) async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await _db.collection('dday_memberships').doc(item.id).update({
        'roomTitle': item.title,
        'roomTargetDate': Timestamp.fromDate(
          DateTime(
            item.targetDate.year,
            item.targetDate.month,
            item.targetDate.day,
          ),
        ),
        'roomIconId': item.iconId,
        'roomRepeatYearly': item.repeatYearly,
        'roomInfoBy': uid,
        'roomInfoAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('pushRoomInfo ${item.id}: $e');
    }
  }

  /// [syncWidgets] false skips the home-widget redraw at the end, for a
  /// caller that redraws itself right after (joining by invite).
  static Future<void> pullMemberships({bool syncWidgets = true}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final docs = await DdayInviteRepository.allMembershipsForUser(uid);
      for (final doc in docs) {
        // Still listed as a member of a room I left: the leave did not reach
        // the cloud, so send it again rather than bringing the room back.
        if (ddayController.hasLeft(doc.id)) {
          await leaveRoom(doc.id);
          continue;
        }
        await _applyMembershipDoc(doc.id, doc.data(), uid);
      }
      if (syncWidgets) await HomeWidgetSync.syncDday();
    } catch (e) {
      unawaited(PushTrace.add('pullMemberships failed: $e'));
    }
  }

  static String? _cheerForDevice(String roomId, Map<String, dynamic> data) {
    final text = (data['latestCheer'] as String?)?.trim();
    final author = data['latestCheerAuthorUid'] as String?;
    final visible = blockedUsersController.visibleCheer(
      roomId,
      text,
      authorUid: author,
    );
    return visible.isEmpty ? null : visible;
  }

  static Future<TogetherLayoutNotice?> _applyMembershipDoc(
    String ddayId,
    Map<String, dynamic> data,
    String myUid, {
    bool notifyRemote = false,
  }) async {
    final hostUid = data['hostUid'] as String? ?? '';
    // A room I left stays gone, whatever the cloud copy still says.
    if (ddayController.hasLeft(ddayId)) return null;
    final hostCharacterId = data['hostCharacterId'] as String? ?? 'basic';
    final layoutBy = (data['layoutUpdatedBy'] as String?)?.trim() ?? '';
    final layoutName = (data['layoutUpdatedByName'] as String?)?.trim() ?? '';
    final cheerBy = (data['latestCheerAuthorUid'] as String?)?.trim() ?? '';
    final cheerName = (data['latestCheerAuthorName'] as String?)?.trim() ?? '';
    Future<String> nameFor(String uid, String current) async {
      final trimmed = current.trim();
      if (trimmed.isNotEmpty) return trimmed;
      if (uid.isNotEmpty && uid == layoutBy && layoutName.isNotEmpty) {
        return layoutName;
      }
      if (uid.isNotEmpty && uid == cheerBy && cheerName.isNotEmpty) {
        return cheerName;
      }
      if (uid.isEmpty || uid == myUid) return '';
      return _profileName(uid);
    }

    var hostName = await nameFor(
      hostUid,
      data['hostDisplayName'] as String? ?? '',
    );
    final membersRaw = data['members'] as List<dynamic>? ?? [];
    final members = membersRaw
        .map(
          (e) => DdayFriendMember.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .where((m) => m.uid.isNotEmpty)
        .toList();
    final namedMembers = <DdayFriendMember>[];
    for (final member in members) {
      final name = await nameFor(member.uid, member.displayName ?? '');
      namedMembers.add(
        DdayFriendMember(
          uid: member.uid,
          characterId: member.characterId,
          displayName: name.isEmpty ? null : name,
        ),
      );
    }
    final rawCheer = (data['latestCheer'] as String?)?.trim() ?? '';
    final latestCheer = _cheerForDevice(ddayId, data);
    // Saved blank on purpose (see TogetherCheerRepository.save).
    final cheerCleared = data.containsKey('latestCheer') && rawCheer.isEmpty;
    if (rawCheer.isNotEmpty && (latestCheer == null || latestCheer.isEmpty)) {
      final stored = ddayController.items.where((e) => e.id == ddayId);
      final localCheer = stored.isEmpty
          ? ''
          : (stored.first.latestCheer ?? '').trim();
      if (localCheer.isEmpty || localCheer == rawCheer) {
        await ddayController.setRoomCheer(ddayId, '');
      }
    }

    // The old test room can no longer be joined: never bring it back.
    if (ddayId == LegacyTestRoom.roomId) {
      if (ddayController.items.any((e) => e.id == ddayId)) {
        await ddayController.remove(ddayId);
      }
      return null;
    }

    // Friends shown to me: if I'm host → guests; if I'm guest → host + other guests.
    final List<DdayFriendMember> friendsForMe;
    if (myUid == hostUid) {
      friendsForMe = namedMembers;
    } else {
      friendsForMe = [
        DdayFriendMember(
          uid: hostUid,
          characterId: hostCharacterId,
          displayName: hostName.isEmpty ? null : hostName,
        ),
        ...namedMembers.where((m) => m.uid != myUid),
      ].toList();
    }
    final shownFriends = TogetherCrowdLayout.withoutMe(
      friendsForMe,
      myIds: {myUid, 'local'},
      myCharacterId: ddayController.meCharacterIdForRoom(ddayId),
    );

    // My own character in this room (set per room in the decorator; the
    // main-screen character is only the default when none was stored).
    String? myRoomChar;
    if (myUid == hostUid) {
      myRoomChar = data['hostCharacterId'] as String?;
    } else {
      for (final m in members) {
        if (m.uid == myUid) myRoomChar = m.characterId;
      }
    }
    if (myRoomChar != null && myRoomChar.isNotEmpty) {
      await ddayController.setMeCharacterForRoom(ddayId, myRoomChar);
    }

    final hasLocal = ddayController.items.any((e) => e.id == ddayId);
    final guestUids = [
      for (final g in data['guestUids'] as List<dynamic>? ?? const [])
        g.toString(),
    ];
    final iAmMember = hostUid == myUid || guestUids.contains(myUid);
    if (!hasLocal && !iAmMember) {
      return null;
    }

    if (!hasLocal) {
      // Guest may not have the room locally — pull from cloud.
      final ddaySnap = await _db.collection('ddays').doc(ddayId).get();
      final dday = ddaySnap.data();
      if (dday == null) return null;
      final target =
          (dday['targetDate'] as Timestamp?)?.toDate() ?? DateTime.now();
      await ddayController.upsertFromCloud(
        DdayItem(
          id: ddayId,
          title: dday['title'] as String? ?? 'Together',
          targetDate: target,
          iconId: dday['iconId'] as String? ?? 'heart',
          repeatYearly: dday['repeatYearly'] as bool? ?? false,
          cloudOwnerUid: hostUid,
          friends: shownFriends,
          latestCheer: (latestCheer == null || latestCheer.isEmpty)
              ? null
              : latestCheer,
        ),
        cheerAuthorUid: data['latestCheerAuthorUid'] as String?,
        cheerCleared: cheerCleared,
      );
    } else {
      await ddayController.applyFriendsFromCloud(
        ddayId: ddayId,
        friends: shownFriends,
        cloudOwnerUid: hostUid,
        latestCheer: (latestCheer == null || latestCheer.isEmpty)
            ? null
            : latestCheer,
        latestCheerAuthorUid: data['latestCheerAuthorUid'] as String?,
        cheerCleared: cheerCleared,
      );
    }

    // Room info a member edited. Older app versions never wrote it, so a
    // missing field keeps what this phone (or the ddays doc above) has.
    if (data.containsKey('roomTitle')) {
      final changed = await ddayController.applyRoomInfoFromCloud(
        ddayId,
        title: data['roomTitle'] as String?,
        targetDate: (data['roomTargetDate'] as Timestamp?)?.toDate(),
        iconId: data['roomIconId'] as String?,
        repeatYearly: data['roomRepeatYearly'] as bool?,
      );
      // The host keeps the D-day doc in step for friends who join later.
      if (changed && myUid == hostUid) {
        final room = ddayController.items.where((e) => e.id == ddayId);
        if (room.isNotEmpty) {
          unawaited(
            pushDday(room.first).catchError((Object e) {
              debugPrint('pushDday after room info: $e');
            }),
          );
        }
      }
    }

    final actor =
        (data['updatedBy'] ?? data['layoutUpdatedBy'])?.toString() ?? '';
    // Our own write is already in local dp. Applying it again would scale it
    // a second time when this phone's canvas differs from the saved one.
    // A blocked friend's edit is not applied here either; the room keeps it
    // and it reaches this phone only through someone else's later save.
    final blockedActor = blockedUsersController.isBlocked(actor);
    // ...unless this phone has no layout for the room at all (a reinstall
    // or a new phone): then my own last save is the only copy there is.
    final mineButMissing =
        actor == myUid && !ddayController.hasSavedLayout(ddayId);
    // Only a room look that changed since this phone last took it. Pushes
    // and pulls arrive for other reasons too (a friend's character, the edit
    // lock); taking the same saved look again would wipe my edits that are
    // not applied yet, and the home widget would jump back to the old look.
    final layoutSig = _layoutSignature(data);
    final seenSig = await _layoutSeen(ddayId);
    // A fingerprint from before v2 counted characters and names too: take
    // the new one quietly instead of treating every room as changed once.
    final oldFormat = seenSig != null && !seenSig.startsWith(_layoutSigVersion);
    // Open in the decorator here, or my "적용" is still on its way up: the
    // room's look must not replace what is on screen / just saved.
    final localId = ddayController.currentRoomId(ddayId);
    final editingHere =
        editingRoomIds.contains(localId) || sharingRoomIds.contains(localId);
    final layoutChanged = !oldFormat && !editingHere && seenSig != layoutSig;
    if ((layoutChanged || (mineButMissing && !editingHere)) &&
        (actor.isEmpty || actor != myUid || mineButMissing) &&
        !blockedActor) {
      await _applySharedLayout(ddayId, data, myUid == hostUid);
    }
    // A friend's new look skipped only because I was editing is not "seen":
    // the next update takes it, unless my own save has replaced it by then.
    // Marking it seen here lost it for good, and my next save sent the old
    // look (e.g. their bubble words) back to the room.
    final skippedForEdit = editingHere && !oldFormat && seenSig != layoutSig;
    if (!skippedForEdit) await _rememberLayoutSeen(ddayId, layoutSig);
    await _rememberCrowd(ddayId, myUid);

    final stamp = _layoutStamp(data['layoutNotifyAt']);
    final unseen = stamp.isNotEmpty && _seenLayoutNotify[ddayId] != stamp;
    if (stamp.isNotEmpty) _seenLayoutNotify[ddayId] = stamp;
    if (!notifyRemote ||
        !unseen ||
        actor.isEmpty ||
        actor == myUid ||
        blockedActor) {
      return null;
    }
    // Same limit as the push function: one notice per friend per room per
    // minute. The layout above is still applied, so the widget keeps up.
    final throttleKey = '$ddayId|$actor';
    final now = DateTime.now();
    final lastNotice = _lastNoticeAt[throttleKey];
    if (lastNotice != null && now.difference(lastNotice) < _noticeGap) {
      return null;
    }
    _lastNoticeAt[throttleKey] = now;
    final local = ddayController.items.where((e) => e.id == ddayId);
    final roomTitle = local.isEmpty ? '' : local.first.title;
    var actorName = (data['layoutUpdatedByName'] as String?)?.trim() ?? '';
    if (actorName.isEmpty) {
      for (final member in members) {
        final name = member.displayName?.trim() ?? '';
        if (member.uid == actor && name.isNotEmpty) {
          actorName = name;
          break;
        }
      }
    }
    if (actorName.isEmpty) actorName = await _profileName(actor);
    return TogetherLayoutNotice(
      roomId: ddayId,
      roomTitle: roomTitle,
      actorName: actorName,
      stamp: stamp,
    );
  }

  static const _layoutSeenKey = 'dday_layout_seen_v1';

  /// Short stable fingerprint of the room's shared look (every `layout*`
  /// field), so a re-sent copy of the same look is told apart from a new one.
  /// Fingerprint of the room *look* only. Left out: who saved it (name),
  /// and each person's character inside `layoutCrowd`, which a friend's
  /// character change rewrites. Counting those made a character change or
  /// a nickname edit look like a new decoration, and the room's old look
  /// was put back over edits not applied yet.
  static const _layoutSigVersion = 'v2:';
  static const _layoutSigSkip = {'layoutUpdatedBy', 'layoutUpdatedByName'};

  static String _layoutSignature(Map<String, dynamic> data) {
    final keys =
        data.keys
            .where((k) => k.startsWith('layout') && !_layoutSigSkip.contains(k))
            .toList()
          ..sort();
    final text = StringBuffer();
    for (final key in keys) {
      var value = data[key];
      if (key == 'layoutCrowd' && value is List) {
        value = [
          for (final entry in value)
            if (entry is Map)
              {
                for (final e in entry.entries)
                  if (e.key != 'characterId') e.key: e.value,
              }
            else
              entry,
        ];
      }
      text
        ..write(key)
        ..write('=')
        ..write(value)
        ..write(';');
    }
    // FNV-1a (32-bit): the same on every run, unlike String.hashCode.
    var hash = 0x811c9dc5;
    for (final unit in text.toString().codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return '$_layoutSigVersion${keys.length}:${hash.toRadixString(16)}';
  }

  /// Rooms whose decorator is open on this phone. A friend cannot decorate
  /// then (the edit lock), so a look change arriving meanwhile is a side
  /// effect (a leave, a character) and must not undo what is on screen.
  static final Set<String> editingRoomIds = {};

  /// Rooms whose "적용" is saved on this phone and still being sent to the
  /// room (see the decorator's background share).
  static final Set<String> sharingRoomIds = {};

  /// Read fresh each time: the FCM background isolate writes this too.
  static Future<Map<String, String>> _layoutSeenMap() async {
    final map = <String, String>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString(_layoutSeenKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            map['${entry.key}'] = '${entry.value}';
          }
        }
      }
    } catch (_) {}
    return map;
  }

  static Future<String?> _layoutSeen(String roomId) async =>
      (await _layoutSeenMap())[roomId];

  static Future<void> _rememberLayoutSeen(String roomId, String sig) async {
    final map = await _layoutSeenMap();
    if (map[roomId] == sig) return;
    map[roomId] = sig;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_layoutSeenKey, jsonEncode(map));
    } catch (_) {}
  }

  static Future<String> _profileName(String uid) async {
    try {
      final profile = await UserProfileSync.fetchUser(uid);
      return (profile?['displayName'] as String?)?.trim() ?? '';
    } catch (e) {
      debugPrint('profile name $uid: $e');
      return '';
    }
  }

  static String _layoutStamp(dynamic value) {
    if (value is Timestamp) return value.millisecondsSinceEpoch.toString();
    return value?.toString() ?? '';
  }

  /// Stores the current arrangement so a new friend can be added without
  /// moving people who are already on the widget.
  static Future<void> _rememberCrowd(String ddayId, String myUid) async {
    final matches = ddayController.items.where((e) => e.id == ddayId);
    if (matches.isEmpty || myUid.isEmpty) return;
    final room = matches.first;
    final people = TogetherCrowdLayout.roster(
      myUid: myUid,
      myCharacterId: ddayController.meCharacterIdForRoom(ddayId),
      myIds: {myUid, 'local'},
      hostUid: room.cloudOwnerUid,
      friends: room.friends,
    );
    if (people.isEmpty) return;
    final key = TogetherCrowdLayout.keyFor(people);
    final saved = ddayController.crowdForRoom(ddayId);
    if (key == ddayController.crowdKeyForRoom(ddayId) &&
        saved.length == people.length) {
      return;
    }
    final canvas = await _localCanvas(ddayId);
    final placed = TogetherCrowdLayout.resolve(
      people: people,
      canvasW: canvas.width,
      canvasH: canvas.height,
      saved: saved,
      themeId: ddayController.bgThemeForRoom(ddayId),
    );
    if (placed.isEmpty) return;
    // Someone joined: keep everyone's saved size; the newcomer starts unset.
    final scales = TogetherCrowdLayout.scalesOf(saved);
    await ddayController.setDuoOffsets(
      roomId: ddayId,
      crowdKey: key,
      crowd: [
        for (final slot in placed)
          (
            uid: slot.uid,
            x: slot.x.round(),
            y: slot.y.round(),
            rotation: slot.rotationDegrees,
            scale: scales[slot.uid] ?? 0,
          ),
      ],
      fromCloud: true,
    );
  }

  /// Host-centric layout → this phone, so both widgets match.
  static Future<void> _applySharedLayout(
    String roomId,
    Map<String, dynamic> data,
    bool iAmHost,
  ) async {
    if (!data.containsKey('layoutHostX') &&
        !data.containsKey('layoutGuestX') &&
        !data.containsKey('layoutCharScale') &&
        !data.containsKey('layoutHostScale') &&
        !data.containsKey('layoutGuestScale') &&
        !data.containsKey('layoutShape') &&
        !data.containsKey('layoutWidgetSize') &&
        !data.containsKey('layoutBgColor') &&
        !data.containsKey('layoutBgOpacity') &&
        !data.containsKey('layoutTextColor') &&
        !data.containsKey('layoutTextFont') &&
        !data.containsKey('layoutTextX') &&
        !data.containsKey('layoutCrowdKey') &&
        !data.containsKey('layoutBubbles') &&
        !data.containsKey('layoutStickers') &&
        !data.containsKey('layoutSigns')) {
      return;
    }
    final local = await _localCanvas(roomId);
    final sx = _canvasRatio(
      local.width,
      (data['layoutCanvasW'] as num?)?.toDouble(),
    );
    final sy = _canvasRatio(
      local.height,
      (data['layoutCanvasH'] as num?)?.toDouble(),
    );
    int ax(int v) => (v * sx).round();
    int ay(int v) => (v * sy).round();
    // Scale is a percent, not a canvas offset. Do not stretch it per phone.
    int? aScale(int? v) => v;
    final hostX = ax((data['layoutHostX'] as num?)?.toInt() ?? 0);
    final hostY = ay((data['layoutHostY'] as num?)?.toInt() ?? 0);
    final guestX = ax((data['layoutGuestX'] as num?)?.toInt() ?? 0);
    final guestY = ay((data['layoutGuestY'] as num?)?.toInt() ?? 0);
    final rawTextX = (data['layoutTextX'] as num?)?.toInt();
    final rawTextY = (data['layoutTextY'] as num?)?.toInt();
    final textX = rawTextX == null ? null : ax(rawTextX);
    final textY = rawTextY == null ? null : ay(rawTextY);
    final textRotation = (data['layoutTextRotation'] as num?)?.toInt();
    final legacyScale = (data['layoutCharScale'] as num?)?.toInt();
    final hostScale = aScale(
      (data['layoutHostScale'] as num?)?.toInt() ?? legacyScale,
    );
    final guestScale = aScale(
      (data['layoutGuestScale'] as num?)?.toInt() ?? legacyScale,
    );
    final textScale = aScale((data['layoutTextScale'] as num?)?.toInt());
    final rawBg = data['layoutBgTheme'] as String?;
    final bgTheme = rawBg == TogetherBgTheme.albumId ? null : rawBg;
    final textColor = (data['layoutTextColor'] as num?)?.toInt();
    final textFontId = data['layoutTextFont'] as String?;
    final textFont = textFontId == null ? null : WidgetFont.byId(textFontId);
    final shapeId = data['layoutShape'] as String?;
    final shape = shapeId == null ? null : TogetherWidgetShape.byId(shapeId);
    final sizeId = data['layoutWidgetSize'] as String?;
    final widgetSize = sizeId == null ? null : TogetherWidgetSize.byId(sizeId);
    final crowdKey = data['layoutCrowdKey'] as String?;
    final crowd = _crowdPoints(data['layoutCrowd'], ax, ay);
    final sharedCrowd = crowd.isEmpty ? null : crowd;
    final sharedCrowdKey = (crowdKey == null || crowdKey.isEmpty)
        ? null
        : crowdKey;
    // Absent on layouts pushed by older app versions: keep what we have.
    // Stickers are stored apart so older apps never draw them as empty
    // speech bubbles.
    final bubbles =
        data.containsKey('layoutBubbles') || data.containsKey('layoutStickers')
        ? [
            for (final key in const ['layoutBubbles', 'layoutStickers'])
              ...TogetherBubble.listFromJson(
                data[key],
                ax: ax,
                ay: ay,
                fallbackAuthor: data['layoutUpdatedBy']?.toString() ?? '',
              ),
          ]
        : null;
    // Absent until someone shares from a version that has them.
    final signs = data.containsKey('layoutSigns')
        ? TogetherSigns.fromJson(data['layoutSigns'])
        : null;
    final paidLooks = PaidLook.parse(data['layoutPaidLooks']);
    if (iAmHost) {
      await ddayController.setDuoOffsets(
        roomId: roomId,
        meX: hostX,
        meY: hostY,
        friendX: guestX,
        friendY: guestY,
        textX: textX,
        textY: textY,
        textRotation: textRotation,
        charScale: hostScale,
        friendScale: guestScale,
        textScale: textScale,
        bgTheme: bgTheme,
        textColor: textColor,
        textFont: textFont,
        shape: shape,
        widgetSize: widgetSize,
        crowdKey: sharedCrowd == null ? null : sharedCrowdKey,
        crowd: sharedCrowd,
        bubbles: bubbles,
        signs: signs,
        paidLooks: paidLooks,
        fromCloud: true,
      );
    } else {
      await ddayController.setDuoOffsets(
        roomId: roomId,
        meX: guestX,
        meY: guestY,
        friendX: hostX,
        friendY: hostY,
        textX: textX,
        textY: textY,
        textRotation: textRotation,
        charScale: guestScale,
        friendScale: hostScale,
        textScale: textScale,
        bgTheme: bgTheme,
        textColor: textColor,
        textFont: textFont,
        shape: shape,
        widgetSize: widgetSize,
        crowdKey: sharedCrowd == null ? null : sharedCrowdKey,
        crowd: sharedCrowd,
        bubbles: bubbles,
        signs: signs,
        paidLooks: paidLooks,
        fromCloud: true,
      );
    }
  }

  static List<TogetherCrowdSaved> _crowdPoints(
    Object? raw,
    int Function(int) ax,
    int Function(int) ay,
  ) {
    if (raw is! List) return const [];
    final out = <TogetherCrowdSaved>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final uid = entry['uid']?.toString() ?? '';
      if (uid.isEmpty) continue;
      out.add((
        uid: uid,
        x: ax((entry['x'] as num?)?.toInt() ?? 0),
        y: ay((entry['y'] as num?)?.toInt() ?? 0),
        rotation:
            (entry['rotation'] as num?)?.toInt() ??
            (entry['r'] as num?)?.toInt() ??
            0,
        // A percent, not a canvas offset: the same on every phone.
        scale: (entry['s'] as num?)?.toInt() ?? 0,
      ));
    }
    return out;
  }

  /// Push duo offsets as shared host/guest layout for a room.
  /// Preview size this phone draws the together widget at.
  static Future<Size> _localCanvas(String roomId) async {
    final host = await HomeWidgetSync.loadHostPreviewSize(roomId: roomId);
    return TogetherWidgetPreview.sizeForShape(
      TogetherWidgetShape.square,
      TogetherWidgetSize.s42,
      host?.size,
      host?.forSize,
    );
  }

  /// Map a sender-canvas dp value onto this phone's canvas.
  static double _canvasRatio(double local, double? sender) {
    if (sender == null || sender < 40 || local < 40) return 1;
    final ratio = local / sender;
    if (!ratio.isFinite || ratio <= 0) return 1;
    return ratio.clamp(0.5, 2.2);
  }

  static Future<void> pushSharedLayout({
    String? roomId,
    bool notifyFriends = false,
    double? canvasW,
    double? canvasH,
  }) async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    DdayItem? item = ddayController.widgetDday;
    if (roomId != null) {
      final matches = ddayController.items.where((e) => e.id == roomId);
      item = matches.isEmpty ? null : matches.first;
    }
    if (uid == null || item == null) return;

    try {
      await DdayInviteRepository.ensureHostMembership(item.id);
    } catch (_) {}

    final meX = ddayController.meOffsetXForRoom(item.id);
    final meY = ddayController.meOffsetYForRoom(item.id);
    final friendX = ddayController.friendOffsetXForRoom(item.id);
    final friendY = ddayController.friendOffsetYForRoom(item.id);
    final textX = ddayController.textOffsetXForRoom(item.id);
    final textY = ddayController.textOffsetYForRoom(item.id);
    final textRotation = ddayController.textRotationForRoom(item.id);
    final meScale = ddayController.charScaleForRoom(item.id);
    final friendScale = ddayController.friendScaleForRoom(item.id);
    final textScale = ddayController.textScaleForRoom(item.id);
    // Saved picks, not this phone's free fallback: a free member applying
    // the widget must not strip a subscriber's background for everyone.
    final looks = ddayController.sharedLooksForRoom(item.id);
    final bgTheme = looks.bgTheme;
    final textColor = ddayController.textColorForRoom(item.id);
    final textFont = looks.textFont;
    const shape = TogetherWidgetShape.square;
    final widgetSize = ddayController.widgetSizeForRoom(item.id);
    final crowdKey = ddayController.crowdKeyForRoom(item.id);
    final crowd = ddayController.crowdForRoom(item.id);
    final bubbles = looks.bubbles;
    var hostUid = item.cloudOwnerUid ?? '';
    try {
      final mem = await _db.collection('dday_memberships').doc(item.id).get();
      final remoteHost = mem.data()?['hostUid'] as String?;
      if (remoteHost != null && remoteHost.isNotEmpty) hostUid = remoteHost;
    } catch (_) {}
    final people = TogetherCrowdLayout.roster(
      myUid: uid,
      myCharacterId: ddayController.meCharacterIdForRoom(item.id),
      myIds: {uid, 'local'},
      hostUid: hostUid.isEmpty ? item.cloudOwnerUid : hostUid,
      friends: item.friends,
    );
    final charByUid = {
      for (final person in people) person.uid: person.characterId,
    };
    final iAmHost = hostUid.isEmpty || hostUid == uid;
    final hostX = iAmHost ? meX : friendX;
    final hostY = iAmHost ? meY : friendY;
    final guestX = iAmHost ? friendX : meX;
    final guestY = iAmHost ? friendY : meY;
    final hostScale = iAmHost ? meScale : friendScale;
    final guestScale = iAmHost ? friendScale : meScale;
    var cw = canvasW;
    var ch = canvasH;
    if (cw == null || ch == null || cw < 40 || ch < 40) {
      final canvas = await _localCanvas(item.id);
      cw = canvas.width;
      ch = canvas.height;
    }

    // Friends' iPhones show this picture straight from the notice
    // (notification service extension), even when the app is not running.
    final cardId = notifyFriends
        ? await WidgetCardUpload.upload(item.id)
        : null;
    try {
      await _db.collection('dday_memberships').doc(item.id).set({
        'layoutCanvasW': cw,
        'layoutCanvasH': ch,
        'layoutHostX': hostX,
        'layoutHostY': hostY,
        'layoutGuestX': guestX,
        'layoutGuestY': guestY,
        'layoutTextX': textX,
        'layoutTextY': textY,
        'layoutTextRotation': textRotation,
        'layoutCharScale': hostScale,
        'layoutHostScale': hostScale,
        'layoutGuestScale': guestScale,
        'layoutTextScale': textScale,
        'layoutBgTheme': bgTheme,
        'layoutTextColor': textColor,
        'layoutTextFont': textFont.id,
        'layoutShape': shape.id,
        'layoutWidgetSize': widgetSize.id,
        if (crowdKey.isNotEmpty) 'layoutCrowdKey': crowdKey,
        if (crowd.isNotEmpty)
          'layoutCrowd': [
            for (final slot in crowd)
              {
                'uid': slot.uid,
                'x': slot.x,
                'y': slot.y,
                'rotation': slot.rotation,
                if (slot.scale > 0) 's': slot.scale,
                if ((charByUid[slot.uid] ?? '').isNotEmpty)
                  'characterId': charByUid[slot.uid],
              },
          ],
        // Always written so a deleted bubble disappears for friends too.
        'layoutBubbles': [
          for (final b in bubbles)
            if (!b.isSticker) b.toJson(),
        ],
        'layoutStickers': [
          for (final b in bubbles)
            if (b.isSticker) b.toJson(),
        ],
        'layoutSigns': ddayController.signsForRoom(item.id).toJson(),
        'layoutPaidLooks': looks.paidLooks.toList(),
        'layoutUpdatedBy': uid,
        'layoutUpdatedByName': (await UserProfileSync.savedNickname()) ?? '',
        'updatedBy': uid,
        'updatedAt': FieldValue.serverTimestamp(),
        if (cardId != null) 'widgetCardId': cardId,
        if (cardId != null) 'widgetCardAt': FieldValue.serverTimestamp(),
        if (notifyFriends) 'layoutNotifyAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('pushSharedLayout: $e');
    }
  }

  /// Drop me from the shared membership so friends' widgets lose my character.
  /// Host with remaining guests hands the room to the first guest.
  static const _pendingLeavesKey = 'dday_pending_leaves_v1';

  /// Leaves the shared room: off the roster, out of the widget crowd, and
  /// the words this person wrote (bubbles, latest cheer) go with them.
  /// Friends' widgets redraw quietly; leaving is not "edited the widget".
  /// A leave that fails (offline) is retried by [retryPendingLeaves].
  /// Writes down that [roomId] is being left, before anything is removed
  /// on this phone, so the leave still finishes on the next start if the
  /// app is closed right after (see [retryPendingLeaves]).
  static Future<void> queueLeave(String roomId) async {
    if (!CloudConsent.accepted) return;
    if (FirebaseAuth.instance.currentUser == null || roomId.isEmpty) return;
    await _setPendingLeave(roomId, pending: true);
  }

  static Future<void> leaveRoom(String roomId) async {
    if (!CloudConsent.accepted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || roomId.isEmpty) return;

    await _setPendingLeave(roomId, pending: true);
    final ref = _db.collection('dday_memberships').doc(roomId);
    // What the transaction did to the room, for its invite codes below.
    var roomDeleted = false;
    String? handedTo;
    try {
      await _db.runTransaction((tx) async {
        roomDeleted = false;
        handedTo = null;
        final snap = await tx.get(ref);
        if (!snap.exists) return;
        final data = snap.data() ?? {};
        final hostUid = data['hostUid'] as String? ?? '';
        final members = (data['members'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final crowd = (data['layoutCrowd'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((m) => (m['uid'] as String? ?? '') != uid)
            .toList();
        final mine = <String, dynamic>{
          for (final key in const ['layoutBubbles', 'layoutStickers'])
            if (data[key] is List)
              key: [
                for (final b in data[key] as List<dynamic>)
                  if (b is! Map || b['by'] != uid) b,
              ],
          if (data['layoutSigns'] is Map)
            'layoutSigns': TogetherSigns.withoutAuthor(
              data['layoutSigns'],
              uid,
            ),
          if (data['latestCheerAuthorUid'] == uid) ...{
            'latestCheer': '',
            'latestCheerAuthorUid': FieldValue.delete(),
            'latestCheerAuthorName': FieldValue.delete(),
          },
          'layoutCrowd': crowd,
          'updatedBy': uid,
          'updatedAt': FieldValue.serverTimestamp(),
          // Silent redraw for friends (no "edited the widget" alert).
          'widgetRefreshAt': FieldValue.serverTimestamp(),
        };

        if (hostUid == uid) {
          if (members.isEmpty) {
            tx.delete(ref);
            roomDeleted = true;
            return;
          }
          final next = members.removeAt(0);
          handedTo = next['uid'] as String?;
          // merge: the room's look, cheer and invite settings stay.
          tx.set(ref, {
            ...mine,
            'hostUid': next['uid'],
            'hostCharacterId': next['characterId'] ?? 'basic',
            'hostDisplayName': next['displayName'],
            'members': members,
            'guestUids': [for (final m in members) m['uid'] as String? ?? '']
              ..removeWhere((id) => id.isEmpty),
          }, SetOptions(merge: true));
          return;
        }

        final before = members.length;
        members.removeWhere((m) => m['uid'] == uid);
        if (members.length == before &&
            !(data['guestUids'] as List<dynamic>? ?? []).contains(uid)) {
          // Not in this room's cloud roster — nothing to update.
          return;
        }
        tx.set(ref, {
          ...mine,
          'members': members,
          'guestUids': [for (final m in members) m['uid'] as String? ?? '']
            ..removeWhere((id) => id.isEmpty),
        }, SetOptions(merge: true));
      });
      await _setPendingLeave(roomId, pending: false);
      // Best effort and apart from the leave itself: a failure here must
      // not undo it (the join code also copes with an out-of-date invite).
      await _updateInvitesAfterLeave(
        roomId,
        myUid: uid,
        roomDeleted: roomDeleted,
        handedTo: handedTo,
      );
    } catch (e) {
      debugPrint('leaveRoom $roomId: $e');
    }
  }

  /// The room's invite codes follow what the leave did to the room: they
  /// name the new host when it was handed over (so the same codes keep
  /// working and everyone keeps seeing the same code), and are closed when
  /// the room went away with its last person.
  static Future<void> _updateInvitesAfterLeave(
    String roomId, {
    required String myUid,
    required bool roomDeleted,
    required String? handedTo,
  }) async {
    if (!roomDeleted && (handedTo == null || handedTo.isEmpty)) return;
    try {
      final mine = await _db
          .collection('dday_invites')
          .where('hostUid', isEqualTo: myUid)
          .limit(40)
          .get();
      for (final doc in mine.docs) {
        if (doc.data()['ddayId'] != roomId) continue;
        await doc.reference.update(
          roomDeleted
              ? {'status': 'revoked', 'updatedAt': FieldValue.serverTimestamp()}
              : {
                  'hostUid': handedTo,
                  'updatedAt': FieldValue.serverTimestamp(),
                },
        );
      }
    } catch (e) {
      debugPrint('invites after leave $roomId: $e');
    }
  }

  /// Forgets which room look this phone last took for [roomId] (a room I
  /// left must not keep a stale "already seen" fingerprint).
  static Future<void> forgetLayoutSeen(String roomId) async {
    final map = await _layoutSeenMap();
    if (map.remove(roomId) == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_layoutSeenKey, jsonEncode(map));
    } catch (_) {}
  }

  /// Leaves that could not reach the server (offline) are finished here, so
  /// the room stops notifying and drawing this person.
  static Future<void> retryPendingLeaves() async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(_pendingLeavesKey) ?? const [];
    for (final roomId in pending) {
      await leaveRoom(roomId);
    }
  }

  static Future<void> cancelPendingLeave(String roomId) =>
      _setPendingLeave(roomId, pending: false);

  static Future<void> _setPendingLeave(
    String roomId, {
    required bool pending,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final list = {
      ...prefs.getStringList(_pendingLeavesKey) ?? const <String>[],
    };
    final changed = pending ? list.add(roomId) : list.remove(roomId);
    if (changed) await prefs.setStringList(_pendingLeavesKey, list.toList());
  }

  static bool get isStarted => _started;
}
