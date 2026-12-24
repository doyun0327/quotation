import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quotation/data/auth_controller.dart';
import 'package:quotation/data/blocked_users_controller.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/dday_friend_models.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_sign_names.dart';
import 'package:quotation/data/together_props.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/together_editing.dart';
import 'package:quotation/data/together_guide.dart';
import 'package:quotation/data/home_widget_sync.dart';
import 'package:quotation/data/widget_album_background.dart';
import 'package:quotation/data/together_cheer_repository.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/l10n/locale_controller.dart';
import 'package:quotation/screens/dday_invite_screen.dart';
import 'package:quotation/screens/safety_report_sheet.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/theme/style_text_scale.dart';
import 'package:quotation/widgets/app_pixel_icon.dart';
import 'package:quotation/widgets/dday_pixel_icon.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:quotation/widgets/character_art.dart';

class TogetherRoomScreen extends StatefulWidget {
  const TogetherRoomScreen({
    super.key,
    required this.roomId,
    this.decorateWithTutorial = false,
  });

  final String roomId;
  final bool decorateWithTutorial;

  /// Route name so a widget/notification tap can find an already-open room
  /// instead of stacking another copy on top.
  static String routeNameFor(String roomId) => '/together_room/$roomId';

  /// [decorateWithTutorial]: just joined by invite, so the decorator opens
  /// right away with its tutorial.
  static Route<void> route(
    String roomId, {
    bool decorateWithTutorial = false,
  }) => MaterialPageRoute<void>(
    settings: RouteSettings(name: routeNameFor(roomId)),
    builder: (_) => TogetherRoomScreen(
      roomId: roomId,
      decorateWithTutorial: decorateWithTutorial,
    ),
  );

  @override
  State<TogetherRoomScreen> createState() => _TogetherRoomScreenState();
}

class _TogetherRoomScreenState extends State<TogetherRoomScreen> {
  Set<String> _invited = {};
  Set<String> _decorated = {};
  bool _openingDecorate = false;

  /// Dim + spinner while the edit lock is checked before decorating.
  bool _checkingLock = false;
  Timer? _checkingDelay;

  /// A friend is decorating: the same card shows who (character + name)
  /// and closes by itself, or on any tap.
  ({String name, String? asset})? _lockedBy;
  Timer? _lockedTimer;
  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    // Back to the room list: the "applied to home" notice goes with it.
    _messenger?.clearSnackBars();
    _checkingDelay?.cancel();
    _lockedTimer?.cancel();
    super.dispose();
  }

  DdayItem? get _room {
    final matches =
        // Inviting re-keys a new room while this screen is open.
        ddayController.items.where(
          (e) => e.id == ddayController.currentRoomId(widget.roomId),
        );
    return matches.isEmpty ? null : matches.first;
  }

  @override
  void initState() {
    super.initState();
    _loadGuide();
    if (widget.decorateWithTutorial) {
      // After the push slide, so the decorator opens over a settled room.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (!mounted) return;
          _openDecorate(
            ddayController.currentRoomId(widget.roomId),
            tutorial: true,
          );
        });
      });
    }
  }

  Future<void> _loadGuide() async {
    final invited = await TogetherGuide.invitedRooms();
    final decorated = await TogetherGuide.decoratedRooms();
    if (!mounted) return;
    setState(() {
      _invited = invited;
      _decorated = decorated;
    });
  }

  Future<void> _openInvite(DdayItem room) async {
    final invitedRoom = await Navigator.of(context).push<String?>(
      MaterialPageRoute(builder: (_) => DdayInviteScreen(item: room)),
    );
    if (invitedRoom != null) {
      await TogetherGuide.markInvited(invitedRoom);
    }
    await _loadGuide();
  }

  /// Opens the decorate screen, unless a friend is decorating this room right
  /// now: then it stays closed and says who. The room itself stays viewable.
  /// The decorator takes the lock again on entry, for a friend who got in
  /// between this check and the push.
  Future<void> _openDecorate(String roomId, {bool tutorial = false}) async {
    if (_openingDecorate) return;
    _openingDecorate = true;
    try {
      final hasFriends = _room?.friends.isNotEmpty ?? false;
      if (hasFriends) {
        // A quick answer goes straight in; only a slow one shows the dim.
        _checkingDelay?.cancel();
        _checkingDelay = Timer(const Duration(milliseconds: 200), () {
          if (mounted) setState(() => _checkingLock = true);
        });
        final ({bool ok, String holderName, String holderUid}) claim;
        try {
          claim = await TogetherEditingPresence.claimLock(
            roomId,
            myName: authController.nickname?.trim() ?? '',
          );
        } finally {
          _checkingDelay?.cancel();
        }
        if (!mounted) return;
        if (!claim.ok) {
          // The spinner card turns into the answer in place (no flash).
          _showLockedBy(claim.holderName, claim.holderUid);
          return;
        }
        if (_checkingLock) setState(() => _checkingLock = false);
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              DdayWidgetDecorateScreen(roomId: roomId, forceTutorial: tutorial),
        ),
      );
    } finally {
      _openingDecorate = false;
    }
    await _loadGuide();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _buildRoom(context),
        if (_checkingLock || _lockedBy != null)
          Positioned.fill(child: _checkingOverlay(context)),
      ],
    );
  }

  void _showLockedBy(String holderName, String holderUid) {
    final t = AppStrings.current;
    final name = holderName.trim().isEmpty
        ? t.togetherFriendFallbackName
        : holderName.trim();
    final friends = _room?.friends ?? const <DdayFriendMember>[];
    final match = friends.where((f) => f.uid == holderUid);
    final asset = match.isEmpty
        ? null
        : AppCharacter.byId(match.first.characterId).assetPath;
    _lockedTimer?.cancel();
    setState(() {
      _checkingLock = false;
      _lockedBy = (name: name, asset: asset);
    });
    // Long enough to read one line; a tap closes it sooner.
    _lockedTimer = Timer(const Duration(milliseconds: 2500), _hideLockedBy);
  }

  void _hideLockedBy() {
    _lockedTimer?.cancel();
    if (mounted && _lockedBy != null) setState(() => _lockedBy = null);
  }

  /// Dimmed page with a card in the middle: a spinner and "방 확인 중…"
  /// while the edit lock is checked, then who is decorating, if anyone.
  /// It swallows taps so nothing else starts meanwhile.
  Widget _checkingOverlay(BuildContext context) {
    final palette = context.palette;
    final locked = _lockedBy;
    const ink = Color(0xFF3C4C60);
    final Widget content;
    if (locked == null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: palette.accent,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            AppStrings.current.decorateCheckingRoom,
            // Same font as the 위젯 꾸미기 title.
            style: AppTheme.body.copyWith(
              fontFamily: 'Galmuri',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ink,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      );
    } else {
      final asset = locked.asset;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (asset != null) ...[
            characterImage(
              asset,
              width: 64,
              height: 64,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
              isAntiAlias: false,
            ),
            const SizedBox(height: 10),
          ],
          Text(
            AppStrings.current.decorateLockedBy(locked.name),
            textAlign: TextAlign.center,
            style: AppTheme.body.copyWith(
              fontFamily: 'Galmuri',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: ink,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.current.decorateTryLater,
            textAlign: TextAlign.center,
            style: AppTheme.body.copyWith(
              fontFamily: 'Galmuri',
              fontSize: 12,
              color: const Color(0xFF8EA0B5),
              decoration: TextDecoration.none,
            ),
          ),
        ],
      );
    }
    return StyleTextScale.pixelOnly(
      context,
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        // While checking, taps are just swallowed; the answer closes on a tap.
        onTap: locked == null ? () {} : _hideLockedBy,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.35),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 280),
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 180),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoom(BuildContext context) {
    final palette = context.palette;

    return ListenableBuilder(
      listenable: Listenable.merge([
        ddayController,
        localeController,
        characterController,
        blockedUsersController,
        authController,
      ]),
      builder: (context, _) {
        final t = AppStrings.current;
        final room = _room;
        if (room == null) {
          return Scaffold(
            appBar: AppBar(title: Text(t.ddayTitle)),
            body: Center(child: Text(t.ddayEmptyTitle)),
          );
        }
        return Scaffold(
          backgroundColor: const Color(0xFFF7F9FC),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: AppPixelIcon(
                          AppGlyph.chevronLeft,
                          size: 20,
                          color: palette.accent,
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DdayPixelIcon(kind: room.iconKind, size: 28),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          room.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: palette.accent,
                          ),
                        ),
                      ),
                      if (room.hasFriend)
                        IconButton(
                          tooltip: t.safetyReport,
                          onPressed: () => showSafetyReportSheet(
                            context: context,
                            room: room,
                          ),
                          icon: Icon(
                            Icons.flag_outlined,
                            color: palette.accent,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    children: [
                      _FriendsCard(
                        room: room,
                        showInviteNudge:
                            TogetherCrowdLayout.withoutMe(
                              room.friends,
                              myIds: authController.myIds,
                              myCharacterId: ddayController
                                  .meCharacterIdForRoom(room.id),
                            ).isEmpty &&
                            !_invited.contains(room.id),
                        onInvite: () => _openInvite(room),
                      ),
                      const SizedBox(height: 18),
                      if (_invited.contains(room.id) &&
                          !_decorated.contains(room.id))
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: _NudgeBubble(
                            textKey: _NudgeKind.decorate,
                            tail: _NudgeTail.down,
                            alignEnd: false,
                          ),
                        ),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => _openDecorate(room.id),
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    t.ddayDuoDecorateOpen,
                                    style: AppTheme.body.copyWith(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF2C3340),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: Color(0xFF2C3340),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      StreamBuilder<TogetherCheer?>(
                        stream: TogetherCheerRepository.watch(room.id),
                        builder: (context, snap) {
                          final cheer = snap.data;
                          final local = room.latestCheer?.trim();
                          // Typed text wins immediately. Cloud fills in only when
                          // nothing has been saved on this device yet.
                          final raw = (local != null && local.isNotEmpty)
                              ? local
                              : cheer?.text;
                          final text = blockedUsersController.visibleCheer(
                            room.id,
                            raw,
                            authorUid: cheer?.authorUid,
                          );
                          return _RoomWidgetPreview(
                            room: room,
                            cheerText: text,
                            onOpenDecorate: () => _openDecorate(room.id),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FriendsCard extends StatelessWidget {
  const _FriendsCard({
    required this.room,
    required this.onInvite,
    required this.showInviteNudge,
  });

  final DdayItem room;
  final VoidCallback onInvite;
  final bool showInviteNudge;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final palette = context.palette;
    // My character in this room (main-screen pick is only the default).
    final me = ddayController.meCharacterForRoom(room.id);
    final friends = TogetherCrowdLayout.withoutMe(
      room.friends,
      myIds: authController.myIds,
      myCharacterId: me.id,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4ECF7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _CharBubble(asset: me.assetPath, label: _meName(t)),
                      for (final f in friends)
                        if (!blockedUsersController.isBlocked(f.uid)) ...[
                          const SizedBox(width: 12),
                          _CharBubble(
                            asset: AppCharacter.byId(f.characterId).assetPath,
                            label: _friendLabel(f),
                          ),
                        ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: palette.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: onInvite,
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(
                      Icons.add_rounded,
                      color: palette.accent,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (showInviteNudge) ...[
            const SizedBox(height: 10),
            const Align(
              alignment: Alignment.centerRight,
              child: _NudgeBubble(
                textKey: _NudgeKind.invite,
                tail: _NudgeTail.up,
                alignEnd: true,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _meName(AppStrings t) {
    final name = authController.nickname?.trim();
    if (name != null && name.isNotEmpty) return name;
    return t.meLabel;
  }

  String _friendLabel(DdayFriendMember f) {
    final name = f.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return AppStrings.current.togetherFriendFallbackName;
  }
}

class _CharBubble extends StatelessWidget {
  const _CharBubble({required this.asset, required this.label});

  final String asset;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: characterImage(
              asset,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              cacheWidth: (52 * MediaQuery.devicePixelRatioOf(context))
                  .round()
                  .clamp(1, 512),
              filterQuality: FilterQuality.none,
              isAntiAlias: false,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.body.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomWidgetPreview extends StatefulWidget {
  const _RoomWidgetPreview({
    required this.room,
    required this.cheerText,
    required this.onOpenDecorate,
  });

  final DdayItem room;
  final String? cheerText;
  final VoidCallback onOpenDecorate;

  @override
  State<_RoomWidgetPreview> createState() => _RoomWidgetPreviewState();
}

class _RoomWidgetPreviewState extends State<_RoomWidgetPreview> {
  Size? _hostSize;
  TogetherWidgetSize? _hostForSize;
  double _hostCornerDp = TogetherWidgetSize.defaultCornerDp;

  @override
  void initState() {
    super.initState();
    _loadHostSize();
  }

  Future<void> _loadHostSize() async {
    // Opening the room only reads the launcher cell. Redrawing the home
    // widget here decodes the full background and characters during the
    // page transition.
    final host = await HomeWidgetSync.loadHostPreviewSize(
      roomId: widget.room.id,
    );
    if (!mounted || host == null) return;
    setState(() {
      _hostSize = host.size;
      _hostForSize = host.forSize;
      _hostCornerDp = host.cornerDp;
    });
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final cheerText = widget.cheerText;
    final onOpenDecorate = widget.onOpenDecorate;
    final cheer = cheerText?.trim();
    final label = (cheer != null && cheer.isNotEmpty) ? cheer : '';
    final friendId = room.friendCharacterId;
    final friendBlocked =
        friendId != null &&
        room.friends.any(
          (friend) =>
              friend.characterId == friendId &&
              blockedUsersController.isBlocked(friend.uid),
        );
    final meX = ddayController.meOffsetXForRoom(room.id).toDouble();
    final meY = ddayController.meOffsetYForRoom(room.id).toDouble();
    final friendX = ddayController.friendOffsetXForRoom(room.id).toDouble();
    final friendY = ddayController.friendOffsetYForRoom(room.id).toDouble();
    final textX = ddayController.textOffsetXForRoom(room.id).toDouble();
    final textY = ddayController.textOffsetYForRoom(room.id).toDouble();
    final widgetSize = ddayController.widgetSizeForRoom(room.id);
    final previewSize = TogetherWidgetPreview.sizeForShape(
      TogetherWidgetShape.square,
      widgetSize,
      _hostSize,
      _hostForSize,
    );
    final charBase = widgetSize.charFactor;
    final people = TogetherCrowdLayout.roster(
      myUid: authController.viewerUid,
      myCharacterId: ddayController.meCharacterIdForRoom(room.id),
      myIds: authController.myIds,
      hostUid: room.cloudOwnerUid,
      friends: room.friends,
    );
    final themeId = ddayController.bgThemeForRoom(room.id);
    final sprite = Size(72 * charBase, 96 * charBase);
    final everyone = TogetherCrowdLayout.withUserScale(
      placed: TogetherCrowdLayout.resolve(
        people: people,
        canvasW: previewSize.width,
        canvasH: previewSize.height,
        charFactor: charBase,
        saved: ddayController.crowdForRoom(room.id),
        themeId: themeId,
      ),
      myUid: authController.viewerUid,
      meScale: ddayController.charScaleForRoom(room.id),
      friendScale: ddayController.friendScaleForRoom(room.id),
      saved: TogetherCrowdLayout.scalesOf(ddayController.crowdForRoom(room.id)),
    );
    final placed = TogetherProps.settle(
      [
        // Blocked friends are not drawn on my widget.
        for (final slot in everyone)
          if (!blockedUsersController.isBlocked(slot.uid)) slot,
      ],
      themeId: themeId,
      scaleOf: (person) => person.scale,
      box: previewSize,
      sprite: sprite,
      everyone: [for (final person in people) person.uid],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpenDecorate,
        borderRadius: BorderRadius.circular(20),
        child: Center(
          child: IgnorePointer(
            child: TogetherWidgetPreview(
              // "투명" stays see-through here on iPhone too, like Galaxy.
              iosGlass: false,
              width: previewSize.width,
              height: previewSize.height,
              charW: 72 * charBase,
              charH: 96 * charBase,
              label: label,
              me: ddayController.meCharacterForRoom(room.id),
              friend: room.hasFriend && friendId != null && !friendBlocked
                  ? AppCharacter.byId(friendId)
                  : null,
              meX: meX,
              meY: meY,
              friendX: friendX,
              friendY: friendY,
              crowd: [
                for (final slot in placed)
                  TogetherPreviewSprite(
                    keyId: slot.uid,
                    isMe: slot.uid == authController.viewerUid,
                    assetPath: slot.uid == authController.viewerUid
                        ? ddayController.meCharacterForRoom(room.id).assetPath
                        : AppCharacter.byId(slot.characterId).assetPath,
                    x: slot.x,
                    y: slot.y,
                    scale: slot.scale,
                    rotation: slot.rotation,
                  ),
              ],
              bubbles: [
                for (final bubble in blockedUsersController.visibleBubbles(
                  room.id,
                  ddayController.bubblesForRoom(room.id),
                ))
                  TogetherPreviewBubble(bubble: bubble),
              ],
              pegs: TogetherProps.build(
                placed,
                themeId: themeId,
                scaleOf: (person) => person.scale,
                box: previewSize,
                sprite: sprite,
                everyone: [for (final person in people) person.uid],
              ),
              signs: TogetherSignLayout.build(
                themeId: ddayController.bgThemeForRoom(room.id),
                names: TogetherSignNames.forRoom(
                  room,
                  signs: ddayController.signsForRoom(room.id),
                  myNickname: authController.nickname,
                ),
                everyone: TogetherSignNames.everyone(
                  room,
                  myNickname: authController.nickname,
                ),
                width: previewSize.width,
                height: previewSize.height,
                font: ddayController.textFontForRoom(room.id),
              ),
              textX: textX,
              textY: textY,
              textRotation: ddayController
                  .textRotationForRoom(room.id)
                  .toDouble(),
              isPixel: true,
              meScale: ddayController.charScaleForRoom(room.id),
              friendScale: ddayController.friendScaleForRoom(room.id),
              textScale: ddayController.textScaleForRoom(room.id),
              bgColor: 0x00000000,
              bgOpacity: 100,
              bgAssetPath: WidgetAlbumBackground.resolvedAsset(
                themeId: ddayController.bgThemeForRoom(room.id),
                roomId: room.id,
              ),
              textColor: ddayController.textColorForRoom(room.id),
              textFont: ddayController.textFontForRoom(room.id),
              shape: TogetherWidgetShape.square,
              cornerRadius: _hostCornerDp,
            ),
          ),
        ),
      ),
    );
  }
}

enum _NudgeKind { invite, decorate }

enum _NudgeTail { up, down }

class _NudgeBubble extends StatelessWidget {
  const _NudgeBubble({
    required this.textKey,
    required this.tail,
    required this.alignEnd,
  });

  final _NudgeKind textKey;
  final _NudgeTail tail;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final text = textKey == _NudgeKind.invite
        ? t.togetherInviteNudge
        : t.togetherDecorateNudge;
    final accent = context.palette.accent;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: AppTheme.body.copyWith(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    final pointer = Padding(
      padding: EdgeInsets.only(
        right: alignEnd ? 12 : 0,
        left: alignEnd ? 0 : 18,
      ),
      child: CustomPaint(
        size: const Size(14, 8),
        painter: _NudgeTailPainter(color: accent, up: tail == _NudgeTail.up),
      ),
    );
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        if (tail == _NudgeTail.up) pointer,
        bubble,
        if (tail == _NudgeTail.down) pointer,
      ],
    );
  }
}

class _NudgeTailPainter extends CustomPainter {
  const _NudgeTailPainter({required this.color, required this.up});

  final Color color;
  final bool up;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (up) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _NudgeTailPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.up != up;
}
