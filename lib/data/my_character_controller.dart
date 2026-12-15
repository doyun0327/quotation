import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ScaffoldMessenger, SnackBar, Text;
import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:path_provider/path_provider.dart';
import 'package:quotation/data/cloud_consent.dart';
import 'package:quotation/data/invite_deep_link.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/data/billing_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:quotation/data/sunflower_seeds_controller.dart';

/// One character made from the user's photo (server: functions_ai).
class MyCharacter {
  const MyCharacter({required this.id, required this.url, this.createdAt});
  final String id;
  final String url;
  final DateTime? createdAt;
}

/// A generation the user asked for that has not produced a character yet
/// (or just failed).
class MyCharacterJob {
  const MyCharacterJob({
    required this.id,
    required this.status,
    this.reason,
    this.createdAt,
    this.startedAt,
  });
  final String id;

  /// requested, charging, queued (waiting in line), running, done,
  /// rejected, failed.
  final String status;
  final String? reason;
  final DateTime? createdAt;

  /// When drawing began (it waits in line before that).
  final DateTime? startedAt;

  /// Checked and waiting in line for a free drawing slot.
  bool get waiting =>
      status == 'requested' || status == 'charging' || status == 'queued';

  bool get inProgress =>
      status == 'requested' ||
      status == 'charging' ||
      status == 'queued' ||
      status == 'running';
}

/// Generated characters: the user's own list and jobs, and a file cache of
/// every generated character this phone has drawn (friends' too).
///
/// Ids start with [prefix]. The PNG is downloaded once to the app's support
/// folder; until then [pathFor] is null and callers draw the default.
class MyCharacterController extends ChangeNotifier {
  static const prefix = 'my_';
  static const seedCost = 10;

  /// TESTING ONLY: true skips the payment step (the server's FREE_TEST
  /// in functions_ai/main.py charges nothing). Keep false in production.
  static const freeTest = false;

  final _db = FirebaseFirestore.instance;
  Directory? _dir;
  final Map<String, String> _paths = {};

  /// The url each downloaded file came from (`{id}.url` next to the PNG).
  /// A different url means the owner edited the picture: download again.
  final Map<String, String> _urls = {};

  /// Files on this phone whose url was checked against the server this run
  /// (friends' characters: their owner may have edited them).
  final Set<String> _checked = {};

  /// Live watch on friends' characters drawn on this phone: when the owner
  /// saves an edit the url changes and the new picture is fetched at once
  /// (and the home widgets redrawn), not only on the next app start.
  final Map<String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>
  _watches = {};

  /// Called after a friend's character picture was replaced (home widgets
  /// redraw with it). Set by the app at start.
  static VoidCallback? onFriendArtChanged;
  final Set<String> _loading = {};
  List<MyCharacter> _mine = const [];
  List<MyCharacterJob> _jobs = const [];

  /// Uses in the billing period stored on the quota doc ({period, used}).
  int _periodUsed = 0;
  String? _quotaPeriod;
  StreamSubscription<User?>? _authSub;
  final List<StreamSubscription<dynamic>> _subs = [];

  List<MyCharacter> get mine => _mine;

  /// The own list has arrived from the server at least once this run.
  bool listLoaded = false;
  List<MyCharacterJob> get jobs => _jobs;
  bool get hasJobInProgress => _jobs.any((j) => j.inProgress);

  static bool isMine(String? id) => id != null && id.startsWith(prefix);

  bool owns(String id) => _mine.any((c) => c.id == id);

  /// Subscribers get one free generation per subscription renewal period.
  bool get monthlyFreeLeft {
    if (!membershipController.isPremium) return false;
    final period = billingController.premiumPeriodKey;
    final same = _samePeriod(_quotaPeriod, period);
    if (period != null && same) {
      return _periodUsed < 1;
    }
    // New period (or no quota yet) → free left. Legacy calendar docs have
    // no [period] field; then [_periodUsed] is that month's count.
    if (period != null && _quotaPeriod != null && !same) {
      return true;
    }
    return _periodUsed < 1;
  }

  /// The server keys the period by RevenueCat's REST date
  /// ("2026-12-01T05:00:00Z"), the app by the SDK's, which may be written
  /// differently ("...00.000Z"): compare the instants, not the text.
  static bool _samePeriod(String? a, String? b) {
    if (a == null || b == null) return false;
    if (a == b) return true;
    final da = DateTime.tryParse(a), db = DateTime.tryParse(b);
    if (da == null || db == null) return false;
    return da.toUtc().difference(db.toUtc()).inSeconds.abs() < 2;
  }

  static String get _legacyMonth {
    final kst = DateTime.now().toUtc().add(const Duration(hours: 9));
    return '${kst.year}-${kst.month.toString().padLeft(2, '0')}';
  }

  Future<void> load() async {
    final base = await getApplicationSupportDirectory();
    _dir = Directory('${base.path}/my_characters');
    if (!_dir!.existsSync()) _dir!.createSync(recursive: true);
    for (final f in _dir!.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (name.endsWith('.png')) {
        _paths[name.substring(0, name.length - 4)] = f.path;
      } else if (name.endsWith('.url')) {
        try {
          _urls[name.substring(0, name.length - 4)] = f.readAsStringSync();
        } catch (_) {}
      }
    }
    _authSub = FirebaseAuth.instance.authStateChanges().listen(
      (_) => _listen(),
    );
    _listen();
  }

  void _listen() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    for (final w in _watches.values) {
      w.cancel();
    }
    _watches.clear();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || !CloudConsent.accepted) {
      _mine = const [];
      _jobs = const [];
      notifyListeners();
      return;
    }
    _subs.add(
      _db
          .collection('myCharacters')
          .where('uid', isEqualTo: uid)
          .snapshots()
          .listen((snap) {
            final list =
                [
                  for (final d in snap.docs)
                    MyCharacter(
                      id: d.id,
                      url: (d.data()['url'] as String?) ?? '',
                      createdAt: (d.data()['createdAt'] as Timestamp?)
                          ?.toDate(),
                    ),
                ]..sort(
                  (a, b) => (b.createdAt ?? DateTime(2100)).compareTo(
                    a.createdAt ?? DateTime(2100),
                  ),
                );
            _mine = list;
            listLoaded = true;
            for (final c in list) {
              unawaited(_download(c.id, c.url));
            }
            notifyListeners();
          }, onError: (e) => debugPrint('myCharacters: $e')),
    );
    _subs.add(
      _db
          .collection('myCharacterJobs')
          .where('uid', isEqualTo: uid)
          .snapshots()
          .listen((snap) {
            final cutoff = DateTime.now().subtract(const Duration(days: 2));
            final before = {for (final j in _jobs) j.id: j.status};
            final next = <String, String>{
              for (final d in snap.docs)
                d.id: (d.data()['status'] as String?) ?? '',
            };
            // The server took or gave back seeds: catch the balance up.
            if (next.entries.any(
              (e) => before[e.key] != e.value && e.value != 'requested',
            )) {
              unawaited(sunflowerSeedsController.sync());
            }
            _jobs = [
              for (final d in snap.docs)
                if (((d.data()['createdAt'] as Timestamp?)?.toDate() ??
                        DateTime.now())
                    .isAfter(cutoff))
                  MyCharacterJob(
                    id: d.id,
                    status: (d.data()['status'] as String?) ?? 'requested',
                    reason: d.data()['reason'] as String?,
                    startedAt: (d.data()['startedAt'] as Timestamp?)?.toDate(),
                    createdAt: (d.data()['createdAt'] as Timestamp?)?.toDate(),
                  ),
            ];
            notifyListeners();
          }, onError: (e) => debugPrint('myCharacterJobs: $e')),
    );
    _subs.add(
      _db.collection('myCharacterQuota').doc(uid).snapshots().listen((snap) {
        final data = snap.data() ?? const <String, dynamic>{};
        if (data.containsKey('period')) {
          _quotaPeriod = data['period'] as String?;
          _periodUsed = (data['used'] as num?)?.toInt() ?? 0;
        } else {
          // Pre-period docs: YYYY-MM counters in KST.
          _quotaPeriod = null;
          _periodUsed = (data[_legacyMonth] as num?)?.toInt() ?? 0;
        }
        notifyListeners();
      }, onError: (e) => debugPrint('myCharacterQuota: $e')),
    );
  }

  /// The download folder; works before [load] (the background push isolate
  /// never calls it) by finding files already on disk.
  Future<Directory> _folder() async {
    if (_dir != null) return _dir!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/my_characters');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    _dir = dir;
    return dir;
  }

  /// Makes sure each photo character in [ids] is on this phone, downloading
  /// the missing ones and waiting for them. Home widgets call this before
  /// they draw, so a friend's character is never drawn as the default
  /// just because the app has not shown it yet (or runs in the background).
  Future<void> ensureFiles(Iterable<String> ids) async {
    final wanted = ids.where(isMine).toSet();
    if (wanted.isEmpty) return;
    try {
      final dir = await _folder();
      for (final id in wanted) {
        if (_paths.containsKey(id)) {
          // A friend's picture already here: make sure it is the latest.
          if (!owns(id) && _checked.add(id)) await _resolve(id);
          continue;
        }
        final file = File('${dir.path}/$id.png');
        if (file.existsSync()) {
          _paths[id] = file.path;
          continue;
        }
        await _resolve(id);
      }
    } catch (e) {
      debugPrint('ensureFiles: $e');
    }
  }

  /// Local PNG of a generated character, or null until it is downloaded.
  /// An unknown id (a friend's character) starts the download.
  String? pathFor(String id) {
    final path = _paths[id];
    if (path != null) {
      // Someone else's character: follow its owner's edits.
      if (!owns(id)) _watch(id);
      return path;
    }
    unawaited(_resolve(id));
    return null;
  }

  void _watch(String id) {
    if (_watches.containsKey(id) || FirebaseAuth.instance.currentUser == null) {
      return;
    }
    _watches[id] = _db.collection('myCharacters').doc(id).snapshots().listen((
      snap,
    ) async {
      final url = snap.data()?['url'] as String?;
      if (url == null || url == _urls[id]) return;
      final had = _paths.containsKey(id);
      await _download(id, url);
      if (had && _urls[id] == url) onFriendArtChanged?.call();
    }, onError: (e) => debugPrint('watch $id: $e'));
  }

  Future<void> _resolve(String id) async {
    if (_loading.contains(id) || FirebaseAuth.instance.currentUser == null) {
      return;
    }
    _loading.add(id);
    try {
      final doc = await _db.collection('myCharacters').doc(id).get();
      final url = doc.data()?['url'] as String?;
      if (url != null) await _download(id, url);
    } catch (e) {
      debugPrint('resolve $id: $e');
    } finally {
      _loading.remove(id);
    }
  }

  Future<void> _download(String id, String url) async {
    if (_dir == null || url.isEmpty) return;
    // This phone's own edit is still on its way up: its picture is the
    // newer one, do not fetch an older server copy over it.
    if (_uploads.containsKey(id)) return;
    // Already here from this url. A file from before urls were kept is
    // fetched once more, since its owner may have edited it meanwhile.
    if (_paths.containsKey(id) && _urls[id] == url) return;
    try {
      final client = HttpClient();
      final res = await (await client.getUrl(Uri.parse(url))).close();
      if (res.statusCode != 200) return;
      final bytes = await consolidateHttpClientResponseBytes(res);
      final file = File('${_dir!.path}/$id.png');
      final replaced = _paths.containsKey(id);
      await file.writeAsBytes(bytes, flush: true);
      await File('${_dir!.path}/$id.url').writeAsString(url, flush: true);
      _paths[id] = file.path;
      _urls[id] = url;
      // Same file name, new picture: drop what Flutter decoded from it.
      if (replaced) {
        try {
          PaintingBinding.instance.imageCache
            ..clear()
            ..clearLiveImages();
        } catch (_) {}
      }
      notifyListeners();
    } catch (e) {
      debugPrint('download $id: $e');
    }
  }

  /// Edits being sent, per character, one after another.
  final Map<String, Future<void>> _uploads = {};

  /// Per character: the picture the server last confirmed, to go back to if
  /// a send fails.
  final Map<String, Uint8List> _confirmed = {};

  /// Saves the owner's hand edit right away on this phone ([png640]: the
  /// picture as drawn everywhere) and sends it to the server in the
  /// background ([gridPng]: the 160x160 grid). The editor keeps the face,
  /// ears and height locked, so the server's copy comes out the same. If
  /// the send fails, the picture goes back to the last saved one and the
  /// user is told.
  Future<void> saveEdit(String id, Uint8List png640, Uint8List gridPng) async {
    final path = _paths[id];
    if (path == null) throw StateError('no_file');
    final file = File(path);
    _confirmed.putIfAbsent(id, () => file.readAsBytesSync());
    await file.writeAsBytes(png640, flush: true);
    _dropDecoded();
    notifyListeners();
    final send = (_uploads[id] ?? Future<void>.value()).then(
      (_) => _send(id, png640, gridPng),
    );
    _uploads[id] = send;
    unawaited(
      send.whenComplete(() {
        if (identical(_uploads[id], send)) {
          _uploads.remove(id);
          _confirmed.remove(id);
        }
      }),
    );
  }

  Future<void> _send(String id, Uint8List png640, Uint8List gridPng) async {
    try {
      final res = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('edit_my_character')
          .call<Map<String, dynamic>>({
            'characterId': id,
            'png': base64Encode(gridPng),
          });
      final url = res.data['url'] as String?;
      if (url != null && _dir != null) {
        // The picture here is already this one: just remember its url.
        _urls[id] = url;
        await File('${_dir!.path}/$id.url').writeAsString(url, flush: true);
      }
      _confirmed[id] = png640;
    } catch (e) {
      debugPrint('edit send $id: $e');
      final back = _confirmed[id];
      final path = _paths[id];
      if (back != null && path != null) {
        await File(path).writeAsBytes(back, flush: true);
        _dropDecoded();
        notifyListeners();
      }
      final context = InviteDeepLink.navigatorKey?.currentContext;
      if (context != null && context.mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(AppStrings.current.myCharacterEditFailed)),
          );
      }
    }
  }

  /// Same file name, new picture: drop what Flutter decoded from it.
  void _dropDecoded() {
    try {
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
    } catch (_) {}
  }

  /// Files a generation. [photo] is the picked (already compressed) image,
  /// [crop] the person's box in 0..1 of it. The server charges, generates
  /// and pushes the result; this only writes the request.
  Future<void> request({
    required Uint8List photo,
    required Rect crop,
    required bool monthly,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('not_signed_in');
    await _db.collection('myCharacterJobs').add({
      'uid': uid,
      'status': 'requested',
      'pay': monthly ? 'monthly' : 'seeds',
      'photo': Blob(photo),
      'crop': {
        'x': crop.left,
        'y': crop.top,
        'w': crop.width,
        'h': crop.height,
      },
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

final myCharacterController = MyCharacterController();
