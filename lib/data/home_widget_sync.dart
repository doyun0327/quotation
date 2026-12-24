import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:quotation/widgets/film_look.dart';
import 'package:quotation/widgets/polaroid_frame.dart';
import 'package:quotation/data/push_trace.dart';
import 'package:quotation/data/blocked_users_controller.dart';
import 'package:quotation/data/auth_controller.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/my_character_controller.dart';
import 'package:quotation/data/together_bubble.dart';
import 'package:quotation/data/together_sign_names.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_props.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_sticker.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:quotation/data/quote_models.dart';
import 'package:quotation/data/selection_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/user_profile_sync.dart';
import 'package:quotation/data/widget_album_background.dart';
import 'package:quotation/data/together_cheer_layout.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/theme_controller.dart';
import 'package:quotation/theme/visual_style_controller.dart';
import 'package:quotation/widgets/together_ios_snapshot.dart';
import 'package:quotation/data/together_ios_card_spec.dart';
import 'package:quotation/l10n/locale_controller.dart';

/// Mirrors the home-screen character, date, and quote onto home-screen widgets.
typedef _IosRoomCard = ({
  DdayItem item,
  String meId,
  Size box,
  String label,
  int textScale,
  List<TogetherPlaced> placed,
  List<TogetherSignText> signs,
  List<TogetherPeg> pegs,
});

/// What [HomeWidgetSync.syncAndOfferPinTogetherWidget] did.
enum TogetherPinResult {
  /// The system add-to-home sheet was shown.
  sheetShown,

  /// The room already has a widget on the home screen; it was redrawn.
  alreadyOnHome,

  /// Nothing to show (no room, iPhone, or the launcher refused).
  notShown,
}

abstract final class HomeWidgetSync {
  static const appGroupId = 'group.com.dearly.quoteswidget';
  static const iosDailyWordName = 'DailyWordWidget';
  static const iosQuoteOnlyName = 'QuoteOnlyWidget';
  static const iosTogetherName = 'TogetherWidget';

  /// App language ('ko' / 'en' / 'ja') for the iOS widget's own labels.
  static const keyAppLanguage = 'appLanguage';
  static const keyDdayLeftRoomIds = 'ddayLeftRoomIds';

  /// Gallery pages "방 1"…: 방 1 is [iosTogetherName], then TogetherRoom2…N.
  static const iosTogetherRoomSlots = 5;
  static const androidProviderName = 'DailyWordWidgetProvider';
  static const androidBubbleProviderName = 'DailyWordBubbleWidgetProvider';
  static const androidProviderQualified =
      'com.quotation.quotation.DailyWordWidgetProvider';
  static const androidDdayProviderQualified =
      'com.quotation.quotation.DdayWidgetProvider';
  static const keyCharacterImage = 'characterImage';
  static const keyPawImage = 'pawImage';
  static const keyTogetherBgImage = 'togetherBgImage';

  /// Full Together card PNG (decorate-sized) for the iOS home widget.
  static const keyTogetherCardImage = 'togetherCardImage';

  /// iOS room picker data: `[{id, title, imageKey}]`, one card PNG per room.
  static const keyDdayRoomIndex = 'ddayRoomIndex';
  static const keyDdayRoomCardSignatures = 'ddayRoomCardSignatures';

  /// Chip id → Android provider (3×3 / 4×2 / 4×3 / 3×2).
  static const _ddayProviders = <({String key, String name, String qualified})>[
    (
      key: 's33',
      name: 'DdayWidgetProviderSq',
      qualified: 'com.quotation.quotation.DdayWidgetProviderSq',
    ),
    (
      key: 's42',
      name: 'DdayWidgetProvider',
      qualified: 'com.quotation.quotation.DdayWidgetProvider',
    ),
    (
      key: 's43',
      name: 'DdayWidgetProviderXl',
      qualified: 'com.quotation.quotation.DdayWidgetProviderXl',
    ),
    (
      key: 's32',
      name: 'DdayWidgetProviderM',
      qualified: 'com.quotation.quotation.DdayWidgetProviderM',
    ),
    // Legacy receivers — still refresh if left on the home screen.
    (
      key: 'legacy_s',
      name: 'DdayWidgetProviderS',
      qualified: 'com.quotation.quotation.DdayWidgetProviderS',
    ),
    (
      key: 'legacy_tall',
      name: 'DdayWidgetProviderTall',
      qualified: 'com.quotation.quotation.DdayWidgetProviderTall',
    ),
  ];

  static const keyQuoteId = 'quoteId';
  static const keyQuoteText = 'quoteText';
  static const keyAuthor = 'author';
  static const keyCategoryId = 'categoryId';
  static const keySubCategoryId = 'subCategoryId';
  static const keyCategoryTitle = 'categoryTitle';
  static const keyQuotePool = 'quotePool';

  /// JSON list of {i, t, c, s} for consecutive half-hour slots, starting at
  /// [keyQuoteScheduleStart] (slot = epoch ms ~/ 30 min). Widgets pick the
  /// entry for the current slot on their own between app launches.
  static const keyQuoteSchedule = 'quoteSchedule';
  static const keyQuoteScheduleStart = 'quoteScheduleStart';

  /// Three days of half-hour slots.
  static const _quoteScheduleLength = 144;

  /// Name tag under the character on the home character widget.
  static const keyNickname = 'nickname';
  static const keyThemeAccent = 'themeAccent';
  static const keyThemeBorder = 'themeBorder';
  static const keyThemeWindowBar = 'themeWindowBar';
  static const keyDdayRoomId = 'ddayRoomId';
  static const keyDdayRoomsJson = 'ddayRoomsJson';
  static const keyDdayWidgetBindings = 'ddayWidgetBindings';
  static const keyDdayPendingRoomId = 'ddayPendingRoomId';
  static const keyDdayKnownWidgetIds = 'ddayKnownWidgetIds';
  static const keyDdayLegacyRoomId = 'ddayLegacyRoomId';
  static const keyDdayHostByRoom = 'ddayHostByRoom';
  static const keyDdayTitle = 'ddayTitle';
  static const keyDdayLabel = 'ddayLabel';
  static const keyDdayDate = 'ddayDate';
  static const keyDdayIconId = 'ddayIconId';
  static const keyDdayCharMe = 'ddayCharMe';
  static const keyDdayCharFriend = 'ddayCharFriend';
  static const keyDdayDuoPose = 'ddayDuoPose';
  static const keyDdayMeOffsetX = 'ddayMeOffsetX';
  static const keyDdayMeOffsetY = 'ddayMeOffsetY';
  static const keyDdayFriendOffsetX = 'ddayFriendOffsetX';
  static const keyDdayFriendOffsetY = 'ddayFriendOffsetY';
  static const keyDdayTextOffsetX = 'ddayTextOffsetX';
  static const keyDdayTextOffsetY = 'ddayTextOffsetY';
  static const keyDdayCharScale = 'ddayCharScale';
  static const keyDdayFriendCharScale = 'ddayFriendCharScale';
  static const keyDdayTextScale = 'ddayTextScale';
  static const keyDdayBgColor = 'ddayBgColor';
  static const keyDdayBgOpacity = 'ddayBgOpacity';
  static const keyDdayBgTheme = 'ddayBgTheme';
  static const keyDdayBgAsset = 'ddayBgAsset';
  static const keyDdayTextColor = 'ddayTextColor';
  static const keyDdayShape = 'ddayShape';
  static const keyDdayWidgetSize = 'ddayWidgetSize';
  static const keyDdayDesignWidth = 'ddayDesignWidth';
  static const keyDdayDesignHeight = 'ddayDesignHeight';
  static const keyDdayScreenWidthDp = 'ddayScreenWidthDp';
  static const keyDdayHostWidthDp = 'ddayHostWidthDp';
  static const keyDdayHostHeightDp = 'ddayHostHeightDp';
  static const keyDdayHostWidthExact = 'ddayHostWidthExact';
  static const keyDdayHostHeightExact = 'ddayHostHeightExact';
  static const keyDdayHostSizeId = 'ddayHostSizeId';
  static const keyDdayHostCornerDp = 'ddayHostCornerDp';
  static const keyVisualStyle = 'visualStyle';
  static const keyCharacterId = 'characterId';
  static const _pinChannel = MethodChannel(
    'com.quotation.quotation/widget_pin',
  );

  /// iOS: WidgetCenter.reloadAllTimelines (AppDelegate.registerWidgetReload).
  static const _reloadChannel = MethodChannel(
    'com.dearly.quoteswidget/widget_reload',
  );

  /// iPhone: redraws every widget kind now, gallery previews included.
  /// Falls back to the Together kind alone if the native call is missing.
  static Future<void> reloadAllIos() async {
    if (!_isIOS) return;
    try {
      await _reloadChannel.invokeMethod<bool>('reloadAll');
    } catch (e) {
      debugPrint('reload all widgets: $e');
      await HomeWidget.updateWidget(iOSName: iosTogetherName);
    }
  }

  /// Pin provider = size chip (default 3×2).
  static ({String key, String name, String qualified}) _providerForSize(
    TogetherWidgetSize size,
  ) {
    return _ddayProviders.firstWhere(
      (p) => p.key == size.id,
      orElse: () => _ddayProviders.firstWhere((p) => p.key == 's42'),
    );
  }

  static TogetherWidgetSize _currentWidgetSize() {
    return TogetherWidgetSize.s42;
  }

  static int _screenWidthDp() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return 360;
    final view = views.first;
    final w = view.physicalSize.width / view.devicePixelRatio;
    if (w.isFinite && w > 0) return w.round();
    return 360;
  }

  /// Measured home-widget host size + corner (written by Android provider).
  static Future<({Size size, TogetherWidgetSize forSize, double cornerDp})?>
  loadHostPreviewSize({String? roomId}) async {
    // Host cell size is reported by the Android launcher only.
    if (!_isAndroid) return null;
    try {
      if (roomId != null && roomId.isNotEmpty) {
        final forRoom = await _hostForRoom(roomId);
        if (forRoom != null) return forRoom;
      }
      final exactW = double.tryParse(
        await HomeWidget.getWidgetData<String>(keyDdayHostWidthExact) ?? '',
      );
      final exactH = double.tryParse(
        await HomeWidget.getWidgetData<String>(keyDdayHostHeightExact) ?? '',
      );
      final w =
          exactW ??
          (await HomeWidget.getWidgetData<int>(keyDdayHostWidthDp))?.toDouble();
      final h =
          exactH ??
          (await HomeWidget.getWidgetData<int>(
            keyDdayHostHeightDp,
          ))?.toDouble();
      final id = await HomeWidget.getWidgetData<String>(keyDdayHostSizeId);
      if (w == null || h == null || w < 40 || h < 40) return null;
      final forSize = TogetherWidgetSize.byId(id);
      final screen = _screenWidthDp().toDouble();
      // Trust the launcher cell. A Pixel grid is not the Samsung 4×2 ratio.
      if (w > screen * 1.25 || h > screen * 1.5) return null;
      // Every device lays out on the shared design card (see homeSize).
      return (
        size: forSize.homeSize(screen),
        forSize: forSize,
        cornerDp: TogetherWidgetSize.defaultCornerDp,
      );
    } catch (e) {
      debugPrint('loadHostPreviewSize: $e');
      return null;
    }
  }

  static bool? _premiumLooks;

  static Future<void> initialize() async {
    if (!_supportsWidgets) return;
    // Trial end or a new subscription changes the background/font the
    // Together widget may use, so redraw it.
    _premiumLooks = membershipController.hasPremiumContent;
    membershipController.addListener(() {
      final now = membershipController.hasPremiumContent;
      if (now == _premiumLooks) return;
      _premiumLooks = now;
      unawaited(syncDday(reloadFromPrefs: false));
    });

    try {
      if (_isIOS) {
        await HomeWidget.setAppGroupId(appGroupId);
      }
      final preferred = await HomeWidget.getWidgetData<String>(keyCategoryId);
      if (preferred != null &&
          preferred.isNotEmpty &&
          preferred != 'follow_app' &&
          preferred != selectionController.mainCategoryId) {
        selectionController.selectMainCategory(preferred);
      }
      await syncFromHome();
      await syncDday();
    } catch (_) {
      // Widget sync is best-effort; never block app start.
    }
  }

  static Future<void> syncFromHome() async {
    if (!_supportsWidgets) return;

    final quote =
        selectionController.bubbleQuote ??
        Quote(id: 'greeting_today', text: AppStrings.current.homeGreeting);
    final categoryId = selectionController.mainCategoryId;
    final categoryTitle = AppStrings.current.mainCategoryTitle(categoryId);
    final palette = themeController.palette;
    final schedule = selectionController.upcomingSchedule(_quoteScheduleLength);
    // The current slot shows what the app shows (a date-tap reshuffle too).
    final scheduleJson = [
      {
        'i': quote.id,
        't': quote.text.trim(),
        'c': categoryId,
        's': selectionController.subCategoryId ?? '',
      },
      for (final line in schedule.lines.skip(1))
        {
          'i': line.quote.id,
          't': line.quote.text.trim(),
          'c': line.mainId,
          's': line.subId,
        },
    ];

    try {
      if (_isIOS) {
        await HomeWidget.setAppGroupId(appGroupId);
      }
      await HomeWidget.saveWidgetData<String>(keyQuoteId, quote.id);
      await HomeWidget.saveWidgetData<String>(keyQuoteText, quote.text);
      await HomeWidget.saveWidgetData<String>(keyAuthor, quote.author);
      await HomeWidget.saveWidgetData<String>(keyCategoryId, categoryId);
      await HomeWidget.saveWidgetData<String>(
        keySubCategoryId,
        selectionController.subCategoryId ?? '',
      );
      await HomeWidget.saveWidgetData<String>(keyCategoryTitle, categoryTitle);
      await HomeWidget.saveWidgetData<String>(
        keyQuoteSchedule,
        jsonEncode(scheduleJson),
      );
      await HomeWidget.saveWidgetData<String>(
        keyQuoteScheduleStart,
        schedule.startSlot.toString(),
      );
      // Older widget builds read this list; keep it to the same lines.
      await HomeWidget.saveWidgetData<String>(
        keyQuotePool,
        jsonEncode([for (final e in scheduleJson) e['t']]),
      );
      await _saveTheme(palette);
      await _saveCharacter();
      await _pushCharacterWidget();
    } catch (_) {
      // Ignore when widget is unavailable.
    }
  }

  static Future<void> syncCharacter() async {
    if (!_supportsWidgets) return;
    try {
      if (_isIOS) {
        await HomeWidget.setAppGroupId(appGroupId);
      }
      await _saveCharacter();
      await _pushCharacterWidget();
      // Together widget also shows my character.
      await syncDday();
    } catch (_) {}
  }

  /// The widget class lives in `com.quotation.quotation`, not the application id.
  static Future<void> _pushCharacterWidget() async {
    if (_isAndroid) {
      try {
        await _pinChannel.invokeMethod<bool>('refreshCharacterWidget');
        return;
      } catch (e) {
        debugPrint('refreshCharacterWidget: $e');
      }
    }
    try {
      await HomeWidget.updateWidget(
        qualifiedAndroidName: androidProviderQualified,
        iOSName: iosDailyWordName,
        name: iosDailyWordName,
      );
    } catch (e) {
      debugPrint('update character widget: $e');
    }
    if (_isIOS) {
      try {
        await HomeWidget.updateWidget(
          iOSName: iosQuoteOnlyName,
          name: iosQuoteOnlyName,
        );
      } catch (e) {
        debugPrint('update quote-only widget: $e');
      }
    }
  }

  static Future<void> _pushTogetherWidget() async {
    unawaited(PushTrace.add('widget reload'));
    if (_isAndroid) {
      try {
        await _pinChannel.invokeMethod<bool>('refreshTogetherWidget');
        return;
      } catch (e) {
        debugPrint('refreshTogetherWidget: $e');
      }
    }
    try {
      await HomeWidget.updateWidget(
        qualifiedAndroidName: androidDdayProviderQualified,
        iOSName: iosTogetherName,
        name: iosTogetherName,
      );
      if (_isIOS) {
        // Room-slot widgets (TogetherRoomSlotWidget) show the same cards.
        // Reload every kind at once: per-kind reloads left the widget
        // gallery's "방 1"… previews in the old room order (favorites).
        try {
          await _reloadChannel.invokeMethod<bool>('reloadAll');
        } catch (e) {
          debugPrint('reload all widgets: $e');
          for (var i = 2; i <= iosTogetherRoomSlots; i++) {
            await HomeWidget.updateWidget(iOSName: 'TogetherRoom$i');
          }
        }
      }
    } catch (e) {
      debugPrint('update together widget: $e');
    }
  }

  static Future<void> _saveCharacter() async {
    await HomeWidget.saveWidgetData<String>(
      keyCharacterId,
      characterController.character.id,
    );
    await HomeWidget.saveWidgetData<String>(
      keyNickname,
      authController.nickname?.trim() ?? '',
    );
    if (_isIOS) {
      await _saveAssetImage(
        key: keyCharacterImage,
        assetPath: characterController.character.assetPath,
      );
      await _saveAssetImage(
        key: 'char_${characterController.character.id}',
        assetPath: characterController.character.assetPath,
      );
      await _saveAssetImage(
        key: keyPawImage,
        assetPath: 'assets/images/like/hamfoot.png',
      );
    }
  }

  static Future<void>? _ddaySync;
  static bool _ddayDirty = false;
  static bool _ddayReload = false;

  /// Redraws the Together widgets. Calls that arrive while one is running
  /// are merged into a single follow-up run (the iOS card render is heavy),
  /// and every caller's future completes after a run that includes it.
  /// A room got a new id (first invite uploads it to the cloud). Home
  /// widgets keep pointing at it; without this, "홈에 적용" no longer found
  /// the room's widget and pinned a second one.
  static Future<void> moveRoom(String oldId, String newId) async {
    if (!_supportsWidgets || oldId.isEmpty || oldId == newId) return;
    try {
      if (_isIOS) await HomeWidget.setAppGroupId(appGroupId);
      // The Android provider also keeps a flutter.* copy of the bindings.
      for (final key in [
        keyDdayWidgetBindings,
        'flutter.$keyDdayWidgetBindings',
      ]) {
        final raw = await HomeWidget.getWidgetData<String>(key) ?? '';
        if (raw.isEmpty) continue;
        final decoded = jsonDecode(raw);
        if (decoded is! Map || !decoded.containsValue(oldId)) continue;
        await HomeWidget.saveWidgetData<String>(
          key,
          jsonEncode({
            for (final entry in decoded.entries)
              '${entry.key}': entry.value == oldId ? newId : entry.value,
          }),
        );
      }
      for (final key in [
        keyDdayRoomId,
        keyDdayPendingRoomId,
        keyDdayLegacyRoomId,
      ]) {
        if (await HomeWidget.getWidgetData<String>(key) == oldId) {
          await HomeWidget.saveWidgetData<String>(key, newId);
        }
      }
      final hosts = await HomeWidget.getWidgetData<String>(keyDdayHostByRoom);
      if (hosts != null && hosts.isNotEmpty) {
        final decoded = jsonDecode(hosts);
        if (decoded is Map && decoded.containsKey(oldId)) {
          decoded[newId] = decoded.remove(oldId);
          await HomeWidget.saveWidgetData<String>(
            keyDdayHostByRoom,
            jsonEncode(decoded),
          );
        }
      }
    } catch (e) {
      debugPrint('move widget room: $e');
    }
    await syncDday();
  }

  static Future<void> syncDday({bool reloadFromPrefs = true}) {
    if (!_supportsWidgets) return Future.value();
    _ddayDirty = true;
    _ddayReload = _ddayReload || reloadFromPrefs;
    return _ddaySync ??= _drainDdaySync().whenComplete(() => _ddaySync = null);
  }

  static Future<void> _drainDdaySync() async {
    while (_ddayDirty) {
      _ddayDirty = false;
      final reload = _ddayReload;
      _ddayReload = false;
      await _syncDdayOnce(reloadFromPrefs: reload);
    }
  }

  static Future<void> _syncDdayOnce({required bool reloadFromPrefs}) async {
    try {
      if (_isIOS) {
        await HomeWidget.setAppGroupId(appGroupId);
      }
      // Pick up offsets changed from the home-widget ⚙ screen.
      if (reloadFromPrefs) {
        await ddayController.reloadOffsetsFromPrefs();
      }
      // Photo characters (mine or a friend's) come from the server: have
      // their PNGs on the phone before drawing, or the default stands in.
      await myCharacterController
          .ensureFiles([
            characterController.character.id,
            for (final item in ddayController.items) ...[
              ddayController.meCharacterIdForRoom(item.id),
              for (final friend in item.friends) friend.characterId,
            ],
          ])
          .timeout(const Duration(seconds: 10), onTimeout: () {});
      await _saveDday();
    } catch (e) {
      unawaited(PushTrace.add('save widget failed: $e'));
    } finally {
      // Reload even after a failure: the room list is already written.
      await _pushTogetherWidget();
    }
  }

  /// Saves every room, then updates only the home widget for [roomId].
  /// A room that is not on the home screen yet gets its own widget.
  /// Widgets already on the home screen stay on their room.
  ///
  /// [force] shows the add-to-home sheet even when the room looks placed:
  /// some launchers (One UI) keep the id of a widget the user removed, so
  /// "placed" can be a widget that is no longer on any screen.
  static Future<TogetherPinResult> syncAndOfferPinTogetherWidget({
    String? roomId,
    String? previousRoomId,
    bool force = false,
  }) async {
    if (!_supportsWidgets) return TogetherPinResult.notShown;
    if (!_isAndroid) {
      await syncDday();
      return TogetherPinResult.notShown;
    }
    try {
      final id = roomId ?? ddayController.widgetDday?.id ?? '';
      final savedRoom =
          await HomeWidget.getWidgetData<String>(keyDdayRoomId) ?? '';
      final previous = previousRoomId?.trim() ?? '';
      final legacyRoom = savedRoom.isNotEmpty ? savedRoom : previous;
      final state = await _togetherWidgetState();
      final installed = state.ids;
      final bindings = state.bindings;
      final hasThisRoom = installed.any(
        (widgetId) => bindings['$widgetId'] == id,
      );
      if (id.isNotEmpty && !hasThisRoom) {
        _lockExistingWidgets(
          roomId: id,
          legacyRoom: legacyRoom,
          installed: installed,
          bindings: bindings,
        );
        await HomeWidget.saveWidgetData<String>(
          keyDdayWidgetBindings,
          jsonEncode(bindings),
        );
      }
      await HomeWidget.saveWidgetData<String>(
        keyDdayKnownWidgetIds,
        jsonEncode({for (final widgetId in installed) '$widgetId': true}),
      );
      final kept = legacyRoom == id ? '' : legacyRoom;
      await HomeWidget.saveWidgetData<String>(keyDdayLegacyRoomId, kept);
      await _saveDday();
      final placed =
          id.isNotEmpty && _roomAlreadyPlaced(id, installed, bindings);
      if (id.isEmpty || (placed && !force)) {
        await HomeWidget.saveWidgetData<String>(keyDdayPendingRoomId, '');
        await _pushTogetherWidget();
        return placed
            ? TogetherPinResult.alreadyOnHome
            : TogetherPinResult.notShown;
      }
      await HomeWidget.saveWidgetData<String>(keyDdayPendingRoomId, id);
      await HomeWidget.saveWidgetData<String>(keyDdayRoomId, id);
      final pinned = await _requestPinTogetherWidgetFast();
      await _pushTogetherWidget();
      return pinned ? TogetherPinResult.sheetShown : TogetherPinResult.notShown;
    } catch (e) {
      debugPrint('syncAndOfferPinTogetherWidget: $e');
      return TogetherPinResult.notShown;
    }
  }

  /// Widgets already on the home screen keep the room they were showing.
  static void _lockExistingWidgets({
    required String roomId,
    required String legacyRoom,
    required List<int> installed,
    required Map<String, String> bindings,
  }) {
    final keep = legacyRoom.isNotEmpty && legacyRoom != roomId
        ? legacyRoom
        : '';
    if (keep.isEmpty) {
      if (legacyRoom == roomId) {
        final unbound = installed
            .where((widgetId) => (bindings['$widgetId'] ?? '').isEmpty)
            .toList();
        if (unbound.isNotEmpty) bindings['${unbound.first}'] = roomId;
      }
      return;
    }
    for (final widgetId in installed) {
      if ((bindings['$widgetId'] ?? '').isEmpty) {
        bindings['$widgetId'] = keep;
      }
    }
  }

  static Future<({List<int> ids, Map<String, String> bindings})>
  _togetherWidgetState() async {
    try {
      final raw = await _pinChannel.invokeMethod<dynamic>(
        'togetherWidgetState',
      );
      if (raw is Map) {
        final ids = <int>[];
        final idRaw = raw['ids'];
        if (idRaw is List) {
          for (final entry in idRaw) {
            final id = entry is int ? entry : int.tryParse('$entry');
            if (id != null) ids.add(id);
          }
        }
        final bindings = <String, String>{};
        final bindingRaw = raw['bindings'];
        if (bindingRaw is Map) {
          for (final entry in bindingRaw.entries) {
            final room = entry.value?.toString() ?? '';
            if (room.isNotEmpty) bindings['${entry.key}'] = room;
          }
        }
        return (ids: ids, bindings: bindings);
      }
    } catch (e) {
      debugPrint('togetherWidgetState: $e');
    }
    return (
      ids: await _installedTogetherIds(),
      bindings: await _readBindings(),
    );
  }

  static bool _roomAlreadyPlaced(
    String roomId,
    List<int> installed,
    Map<String, String> bindings,
  ) {
    return installed.any((widgetId) => bindings['$widgetId'] == roomId);
  }

  static bool _isTogetherProvider(String? className) {
    if (className == null || className.isEmpty) return false;
    return _ddayProviders.any(
      (p) =>
          className == p.qualified ||
          className.endsWith('.${p.name}') ||
          className == p.name,
    );
  }

  static Future<Map<String, String>> _readBindings() async {
    final raw =
        await HomeWidget.getWidgetData<String>(keyDdayWidgetBindings) ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<List<int>> _installedTogetherIds() async {
    final installed = await HomeWidget.getInstalledWidgets();
    final ids = <int>[];
    for (final info in installed) {
      if (!_isTogetherProvider(info.androidClassName)) continue;
      final widgetId = info.androidWidgetId;
      if (widgetId != null) ids.add(widgetId);
    }
    return ids;
  }

  static Future<Map<String, Size>> _readHostByRoom() async {
    final raw = await HomeWidget.getWidgetData<String>(keyDdayHostByRoom) ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, Size>{};
      for (final entry in decoded.entries) {
        if (entry.value is! Map) continue;
        final map = Map<String, dynamic>.from(entry.value as Map);
        final w = double.tryParse('${map['w']}') ?? 0;
        final h = double.tryParse('${map['h']}') ?? 0;
        if (w < 40 || h < 40) continue;
        out[entry.key.toString()] = Size(w, h);
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<({Size size, TogetherWidgetSize forSize, double cornerDp})?>
  _hostForRoom(String roomId) async {
    final raw = await HomeWidget.getWidgetData<String>(keyDdayHostByRoom) ?? '';
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final value = decoded[roomId];
      if (value is! Map) return null;
      final map = Map<String, dynamic>.from(value);
      final w = double.tryParse('${map['w']}') ?? 0;
      final h = double.tryParse('${map['h']}') ?? 0;
      if (w < 40 || h < 40) return null;
      final screen = _screenWidthDp().toDouble();
      if (w > screen * 1.25 || h > screen * 1.5) return null;
      final forSize = TogetherWidgetSize.byId(map['sizeId'] as String?);
      // Every device lays out on the shared design card (see homeSize).
      return (
        size: forSize.homeSize(screen),
        forSize: forSize,
        cornerDp: TogetherWidgetSize.defaultCornerDp,
      );
    } catch (_) {
      return null;
    }
  }

  /// Opens the system sheet to place the home character and speech bubble.
  /// On iPhone there is no pin API — syncs data and returns false so the UI
  /// can tell the user to add the widget from the home screen.
  /// [bubble] places the speech-bubble style (Android only); otherwise the
  /// classic box.
  static Future<bool> pinCharacterWidget({bool bubble = false}) async {
    if (!_supportsWidgets) return false;
    await syncFromHome();
    if (!_isAndroid) return false;
    try {
      final ok = await _pinChannel.invokeMethod<bool>(
        'pinCharacterWidget',
        <String, dynamic>{'style': bubble ? 'bubble' : 'classic'},
      );
      if (ok == true) return true;
    } catch (e) {
      debugPrint('pinCharacterWidget channel: $e');
    }
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported() ?? false;
      if (!supported) return false;
      final name = bubble ? androidBubbleProviderName : androidProviderName;
      await HomeWidget.requestPinWidget(
        name: name,
        androidName: name,
        qualifiedAndroidName: 'com.quotation.quotation.$name',
      );
      return true;
    } catch (e) {
      debugPrint('pinCharacterWidget: $e');
      return false;
    }
  }

  static Future<bool> _requestPinTogetherWidgetFast() async {
    final size = _currentWidgetSize();
    final provider = _providerForSize(size);
    try {
      final ok = await _pinChannel.invokeMethod<bool>(
        'pinTogetherWidget',
        <String, dynamic>{'size': size.id},
      );
      if (ok == true) return true;
    } catch (e) {
      debugPrint('pinTogetherWidget channel: $e');
    }
    try {
      final supported = await HomeWidget.isRequestPinWidgetSupported() ?? false;
      if (!supported) return false;
      await HomeWidget.requestPinWidget(
        name: provider.name,
        androidName: provider.name,
        qualifiedAndroidName: provider.qualified,
      );
      return true;
    } catch (e) {
      debugPrint('requestPinWidget: $e');
      return false;
    }
  }

  /// Blocked friends are not drawn on my widget. Their slot stays in the
  /// shared layout, so the room looks the same for everyone else.
  /// Without blocked people, and with my character last so every widget
  /// draws it in front of the others.
  static List<TogetherPlaced> _withoutBlocked(List<TogetherPlaced> placed) {
    final mine = authController.myIds;
    final shown = [
      for (final slot in placed)
        if (!blockedUsersController.isBlocked(slot.uid)) slot,
    ];
    return [
      for (final slot in shown)
        if (!mine.contains(slot.uid)) slot,
      for (final slot in shown)
        if (mine.contains(slot.uid)) slot,
    ];
  }

  static List<TogetherBubble> _shownBubbles(String roomId) =>
      blockedUsersController.visibleBubbles(
        roomId,
        ddayController.bubblesForRoom(roomId),
      );

  static const _charBox = Size(72, 96);

  static Size get _sprite => _charBox * TogetherWidgetSize.s42.charFactor;

  /// The whole room, blocked people too: whose day it is must be the same
  /// for all.
  static Iterable<String> _everyone(DdayItem item) =>
      TogetherSignNames.everyone(item, myNickname: null).keys;

  /// Everyone drawn on the card, on the washing line or at the table.
  static List<TogetherPlaced> _onLine(
    DdayItem item,
    Size box,
    List<TogetherPlaced> placed,
  ) => TogetherProps.settle(
    _withoutBlocked(placed),
    themeId: ddayController.bgThemeForRoom(item.id),
    scaleOf: (person) => person.scale,
    box: box,
    sprite: _sprite,
    everyone: _everyone(item),
  );

  static List<TogetherPeg> _shownPegs(
    DdayItem item,
    Size box,
    List<TogetherPlaced> placed,
  ) => TogetherProps.build(
    placed,
    themeId: ddayController.bgThemeForRoom(item.id),
    scaleOf: (person) => person.scale,
    box: box,
    sprite: _sprite,
    everyone: _everyone(item),
  );

  /// The names on a contract background's signature lines.
  static List<TogetherSignText> _shownSigns(
    DdayItem item,
    Size box,
    String? myNickname,
  ) => TogetherSignLayout.build(
    themeId: ddayController.bgThemeForRoom(item.id),
    names: TogetherSignNames.forRoom(
      item,
      signs: ddayController.signsForRoom(item.id),
      myNickname: myNickname,
    ),
    everyone: TogetherSignNames.everyone(item, myNickname: myNickname),
    width: box.width,
    height: box.height,
    font: ddayController.textFontForRoom(item.id),
  );

  /// What one room's card is drawn from (the iPhone widgets here, and the
  /// card sent to friends' iPhones, see [renderRoomCardPng]).
  static _IosRoomCard _cardInputs(
    DdayItem item,
    Map<String, Size> hosts,
    String? myNickname,
  ) {
    // My character is chosen per room (main-screen pick is the default).
    final meId = ddayController.meCharacterIdForRoom(item.id);
    final textScale = ddayController.textScaleForRoom(item.id);
    final cheer = blockedUsersController.visibleCheer(
      item.id,
      item.latestCheer,
    );
    final box =
        hosts[item.id] ??
        TogetherWidgetSize.s42.homeSize(_screenWidthDp().toDouble());
    var label = cheer;
    try {
      label = TogetherCheerLayout.wrap(
        text: cheer,
        isPixel: visualStyleController.isPixel,
        textScale: textScale.toDouble(),
        font: ddayController.textFontForRoom(item.id),
      );
    } catch (e) {
      debugPrint('cheer wrap: $e');
    }
    final placed = _onLine(
      item,
      box,
      TogetherCrowdLayout.withUserScale(
        placed: TogetherCrowdLayout.resolve(
          people: TogetherCrowdLayout.roster(
            myUid: authController.viewerUid,
            myCharacterId: meId,
            myIds: authController.myIds,
            hostUid: item.cloudOwnerUid,
            friends: item.friends,
          ),
          canvasW: box.width,
          canvasH: box.height,
          charFactor: TogetherWidgetSize.s42.charFactor,
          saved: ddayController.crowdForRoom(item.id),
          themeId: ddayController.bgThemeForRoom(item.id),
        ),
        myUid: authController.viewerUid,
        meScale: ddayController.charScaleForRoom(item.id),
        friendScale: ddayController.friendScaleForRoom(item.id),
        saved: TogetherCrowdLayout.scalesOf(
          ddayController.crowdForRoom(item.id),
        ),
      ),
    );
    return (
      item: item,
      meId: meId,
      box: box,
      label: label,
      textScale: textScale,
      placed: placed,
      signs: _shownSigns(item, box, myNickname),
      pegs: _shownPegs(item, box, placed),
    );
  }

  static Future<void> _saveAllRooms() async {
    final hosts = await _readHostByRoom();
    final myNickname = await UserProfileSync.savedNickname();
    final rooms = <String, Map<String, Object>>{};
    final iosCards = <_IosRoomCard>[];
    for (final item in ddayController.items) {
      final card = _cardInputs(item, hosts, myNickname);
      final meId = card.meId;
      final textScale = card.textScale;
      final box = card.box;
      final label = card.label;
      final placed = card.placed;
      final themeId = ddayController.bgThemeForRoom(item.id);
      rooms[item.id] = {
        'label': label,
        'me': meId,
        'friend': item.hasFriend ? (item.friendCharacterId ?? '').trim() : '',
        'meX': ddayController.meOffsetXForRoom(item.id),
        'meY': ddayController.meOffsetYForRoom(item.id),
        'friendX': ddayController.friendOffsetXForRoom(item.id),
        'friendY': ddayController.friendOffsetYForRoom(item.id),
        'textX': ddayController.textOffsetXForRoom(item.id),
        'textY': ddayController.textOffsetYForRoom(item.id),
        'textRotation': ddayController.textRotationForRoom(item.id),
        'charScale': ddayController.charScaleForRoom(item.id),
        'friendScale': ddayController.friendScaleForRoom(item.id),
        'textScale': textScale,
        'bgAsset':
            WidgetAlbumBackground.resolvedAsset(
              themeId: themeId,
              roomId: item.id,
            ) ??
            '',
        'textColor': _hex(Color(ddayController.textColorForRoom(item.id))),
        // Android loads this from flutter_assets. Empty keeps the style font.
        'textFont': ddayController.textFontForRoom(item.id).asset ?? '',
        'chars': TogetherCrowdLayout.widgetChars(placed),
        'bubbles': [
          ...TogetherPegs.widgetJson(card.pegs, box),
          ...TogetherBubble.widgetJson(
            _shownBubbles(item.id),
            roomTextColor: ddayController.textColorForRoom(item.id),
          ),
        ],
        'signs': TogetherSignLayout.widgetJson(
          card.signs,
          box.width,
          box.height,
        ),
      };
      iosCards.add((
        item: item,
        meId: meId,
        box: box,
        label: label,
        textScale: textScale,
        placed: placed,
        signs: card.signs,
        pegs: card.pegs,
      ));
    }
    await HomeWidget.saveWidgetData<String>(
      keyDdayRoomsJson,
      jsonEncode(rooms),
    );
    if (_isIOS) {
      try {
        await _saveIosRoomCards(iosCards, rooms);
      } catch (e) {
        debugPrint('save iOS room cards: $e');
      }
    }
  }

  /// Draws one card per room so each iPhone widget can show the room picked
  /// in its Edit Widget screen. Unchanged rooms keep their existing PNG.
  static Future<void> _saveIosRoomCards(
    List<_IosRoomCard> cards,
    Map<String, Map<String, Object>> rooms,
  ) async {
    final previous = await _readIosRoomImageKeys();
    final savedSignatures = await _readIosCardSignatures();
    String keyPart(String id) =>
        base64Url.encode(utf8.encode(id)).replaceAll('=', '');
    // The room list goes first, before any card is drawn: a card that fails
    // or stalls (Flutter cannot draw in the background) used to leave the
    // old list behind, so the widget gallery kept showing rooms I had left.
    final index = <Map<String, String>>[
      for (final card in cards)
        {
          'id': card.item.id,
          'title': card.item.title,
          'imageKey': 'togetherCard_${keyPart(card.item.id)}',
          'specKey': 'togetherSpec_${keyPart(card.item.id)}',
          if (_iosGlassTheme(card.item.id)) 'glass': '1',
          // Polaroid: the widget draws its grey frame along its own corner.
          if (PolaroidFrame.isFramed(
            TogetherBgTheme.byId(
              ddayController.bgThemeForRoom(card.item.id),
            ).assetPath,
          ))
            'frame': '1',
          if (TogetherBgTheme.iosPastelTint(
                ddayController.bgThemeForRoom(card.item.id),
              ) !=
              null)
            'tint': TogetherBgTheme.iosPastelTint(
              ddayController.bgThemeForRoom(card.item.id),
            )!,
        },
    ];
    await HomeWidget.saveWidgetData<String>(
      keyDdayRoomIndex,
      jsonEncode(index),
    );
    final current = {for (final card in cards) card.item.id};
    var roomsGone = false;
    for (final entry in previous.entries) {
      if (current.contains(entry.key)) continue;
      roomsGone = true;
      await _deleteWidgetFile(entry.value);
      await HomeWidget.saveWidgetData<String>(
        'togetherSpec_${keyPart(entry.key)}',
        null,
      );
    }
    // A room left or deleted: refresh the widgets (and the add-widget
    // gallery, 위젯 편집's room list) now, not after every card is redrawn
    // below, which takes seconds and stalls while the app is in the
    // background.
    if (roomsGone || previous.length != current.length) {
      await reloadAllIos();
    }
    final signatures = <String, String>{};
    // Layouts first: they are what the widgets draw from, and quick. The
    // widgets and the add-widget gallery refresh as soon as they are in,
    // not after the slow fallback images below (seconds per room).
    for (final card in cards) {
      try {
        await _saveIosRoomCard(
          card,
          rooms,
          savedSignatures,
          signatures,
          specOnly: true,
        );
      } catch (e) {
        debugPrint('iOS room spec ${card.item.id}: $e');
      }
    }
    await reloadAllIos();
    for (final card in cards) {
      try {
        await _saveIosRoomCard(
          card,
          rooms,
          savedSignatures,
          signatures,
          specOnly: false,
        );
      } catch (e) {
        // One bad room must not keep the other cards from updating.
        debugPrint('iOS room card ${card.item.id}: $e');
      }
    }
    await HomeWidget.saveWidgetData<String>(
      keyDdayRoomCardSignatures,
      jsonEncode(signatures),
    );
  }

  static bool _iosGlassTheme(String roomId) {
    final themeId = ddayController.bgThemeForRoom(roomId);
    // iPhone only: “투명” → widget chrome uses ultraThinMaterial.
    return themeId == TogetherBgTheme.none.id || themeId.isEmpty;
  }

  /// One room's widget data (keys as in the room list). [specOnly]: just
  /// the native draw commands, which the widget draws from and which are
  /// quick to write; otherwise the fallback PNG, which is slow (Flutter has
  /// to draw it) and only matters when the spec is missing.
  static Future<void> _saveIosRoomCard(
    _IosRoomCard card,
    Map<String, Map<String, Object>> rooms,
    Map<String, String> savedSignatures,
    Map<String, String> signatures, {
    required bool specOnly,
  }) async {
    {
      final item = card.item;
      final bgAsset = rooms[item.id]?['bgAsset'] as String? ?? '';
      final imageKey =
          'togetherCard_${base64Url.encode(utf8.encode(item.id)).replaceAll('=', '')}';
      final signature = _iosCardSignature(card, rooms[item.id], bgAsset);
      // Native draw commands for the widget. Built without the GPU, so a
      // friend's edit redraws the widget even while the app is in the
      // background (see TogetherIosCardSpec).
      final specKey =
          'togetherSpec_${base64Url.encode(utf8.encode(item.id)).replaceAll('=', '')}';
      if (specOnly) {
        try {
          final spec = await TogetherIosCardSpec.build(
            box: card.box,
            corner: TogetherWidgetSize.defaultCornerDp,
            label: card.label,
            isPixel: visualStyleController.isPixel,
            textColor: ddayController.textColorForRoom(item.id),
            textScale: card.textScale,
            textX: ddayController.textOffsetXForRoom(item.id).toDouble(),
            textY: ddayController.textOffsetYForRoom(item.id).toDouble(),
            textRotation: ddayController
                .textRotationForRoom(item.id)
                .toDouble(),
            textFont: ddayController.textFontForRoom(item.id),
            bgAsset: bgAsset,
            placed: card.placed,
            charW: 72 * TogetherWidgetSize.s42.charFactor,
            charH: 96 * TogetherWidgetSize.s42.charFactor,
            bubbles: _shownBubbles(item.id),
            signs: card.signs,
            pegs: card.pegs,
          );
          if (spec != null) {
            await HomeWidget.saveWidgetData<String>(specKey, spec);
            // The widget shows a card a friend's edit delivered (notification
            // service extension) only while it is newer than this spec.
            await HomeWidget.saveWidgetData<int>(
              'togetherSpecAt_${base64Url.encode(utf8.encode(item.id)).replaceAll('=', '')}',
              DateTime.now().millisecondsSinceEpoch,
            );
          }
        } catch (e) {
          debugPrint('iOS card spec: $e');
        }
        return;
      }
      var ready =
          savedSignatures[item.id] == signature &&
          await _widgetFileExists(imageKey);
      // The Flutter-drawn PNG is only a fallback now. In the background the
      // engine would hold the render until the app opens, stalling this sync.
      if (!ready) {
        ready = await _renderIosTogetherCard(
          imageKey: imageKey,
          box: card.box,
          corner: TogetherWidgetSize.defaultCornerDp,
          label: card.label,
          meId: card.meId,
          textColor: ddayController.textColorForRoom(item.id),
          textScale: card.textScale,
          textX: ddayController.textOffsetXForRoom(item.id).toDouble(),
          textY: ddayController.textOffsetYForRoom(item.id).toDouble(),
          textRotation: ddayController.textRotationForRoom(item.id).toDouble(),
          textFont: ddayController.textFontForRoom(item.id),
          bgAsset: bgAsset,
          placed: card.placed,
          bubbles: _shownBubbles(item.id),
          signs: card.signs,
          pegs: card.pegs,
        );
      }
      if (ready) signatures[item.id] = signature;
    }
  }

  /// Covers every input of [_renderIosTogetherCard]; [room] holds the rest.
  static String _iosCardSignature(
    _IosRoomCard card,
    Map<String, Object>? room,
    String bgAsset,
  ) {
    var bgModified = '';
    if (bgAsset.isNotEmpty && !bgAsset.startsWith('assets/')) {
      try {
        bgModified = File(bgAsset).lastModifiedSync().toIso8601String();
      } catch (_) {}
    }
    return jsonEncode({
      'room': room,
      'w': card.box.width,
      'h': card.box.height,
      'pixel': visualStyleController.isPixel,
      'bgModified': bgModified,
      // Bump when iOS transparent switches to material (clear PNG).
      'iosGlass': 'material',
    });
  }

  static Future<Map<String, String>> _readIosRoomImageKeys() async {
    final raw = await HomeWidget.getWidgetData<String>(keyDdayRoomIndex) ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return {};
      return {
        for (final room in decoded.whereType<Map>())
          '${room['id']}': '${room['imageKey']}',
      };
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, String>> _readIosCardSignatures() async {
    final raw =
        await HomeWidget.getWidgetData<String>(keyDdayRoomCardSignatures) ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<bool> _widgetFileExists(String key) async {
    final path = await HomeWidget.getWidgetData<String>(key) ?? '';
    return path.isNotEmpty && File(path).existsSync();
  }

  static Future<void> _deleteWidgetFile(String key) async {
    try {
      final path = await HomeWidget.getWidgetData<String>(key) ?? '';
      if (path.isNotEmpty && File(path).existsSync()) {
        await File(path).delete();
      }
      await HomeWidget.saveWidgetData<String>(key, null);
    } catch (e) {
      debugPrint('delete widget file $key: $e');
    }
  }

  static Future<void> _saveDday() async {
    // Widget labels (gallery names, empty-slot hint) follow the app language.
    await HomeWidget.saveWidgetData<String>(
      keyAppLanguage,
      localeController.language.id,
    );
    final item = ddayController.widgetDday;
    // Widgets still on a room I left say so (and ask to be removed) instead
    // of quietly switching to another room.
    await HomeWidget.saveWidgetData<String>(
      keyDdayLeftRoomIds,
      jsonEncode(ddayController.leftRoomIds.toList()),
    );
    await _saveAllRooms();
    final roomId = item?.id;
    final meId = ddayController.meCharacterIdForRoom(roomId);
    final charScale = roomId == null
        ? 100
        : ddayController.charScaleForRoom(roomId);
    final friendScale = roomId == null
        ? 100
        : ddayController.friendScaleForRoom(roomId);
    final textScale = roomId == null
        ? 100
        : ddayController.textScaleForRoom(roomId);
    final bgThemeId = roomId == null
        ? 'pastel_11'
        : ddayController.bgThemeForRoom(roomId);
    final bgAsset = roomId == null
        ? TogetherBgTheme.byId(bgThemeId).assetPath
        : (WidgetAlbumBackground.resolvedAsset(
                themeId: bgThemeId,
                roomId: roomId,
              ) ??
              '');
    final textColor = roomId == null
        ? 0xFFF26B8A
        : ddayController.textColorForRoom(roomId);
    const shape = TogetherWidgetShape.square;
    final widgetSize = TogetherWidgetSize.s42;
    final textOffsetX = roomId == null
        ? 0
        : ddayController.textOffsetXForRoom(roomId);
    final textOffsetY = roomId == null
        ? 0
        : ddayController.textOffsetYForRoom(roomId);
    // Same screen width the app preview uses → identical cellDp on the home widget.
    await HomeWidget.saveWidgetData<int>(
      keyDdayScreenWidthDp,
      _screenWidthDp(),
    );
    await HomeWidget.saveWidgetData<String>(
      keyVisualStyle,
      visualStyleController.style.id,
    );
    final meOffsetX = roomId == null
        ? 0
        : ddayController.meOffsetXForRoom(roomId);
    final meOffsetY = roomId == null
        ? 0
        : ddayController.meOffsetYForRoom(roomId);
    final friendOffsetX = roomId == null
        ? 0
        : ddayController.friendOffsetXForRoom(roomId);
    final friendOffsetY = roomId == null
        ? 0
        : ddayController.friendOffsetYForRoom(roomId);
    await HomeWidget.saveWidgetData<int>(keyDdayMeOffsetX, meOffsetX);
    await HomeWidget.saveWidgetData<int>(keyDdayMeOffsetY, meOffsetY);
    await HomeWidget.saveWidgetData<int>(keyDdayFriendOffsetX, friendOffsetX);
    await HomeWidget.saveWidgetData<int>(keyDdayFriendOffsetY, friendOffsetY);
    await HomeWidget.saveWidgetData<int>(keyDdayTextOffsetX, textOffsetX);
    await HomeWidget.saveWidgetData<int>(keyDdayTextOffsetY, textOffsetY);
    await HomeWidget.saveWidgetData<int>(keyDdayCharScale, charScale);
    await HomeWidget.saveWidgetData<int>(keyDdayFriendCharScale, friendScale);
    await HomeWidget.saveWidgetData<int>(keyDdayTextScale, textScale);
    await HomeWidget.saveWidgetData<String>(keyDdayBgTheme, bgThemeId);
    await HomeWidget.saveWidgetData<String>(
      'ddayBgTint',
      TogetherBgTheme.iosPastelTint(bgThemeId) ?? '',
    );
    await HomeWidget.saveWidgetData<String>(keyDdayBgAsset, bgAsset);
    await HomeWidget.saveWidgetData<String>(
      keyDdayTextColor,
      _hex(Color(textColor)),
    );
    await HomeWidget.saveWidgetData<String>(keyDdayShape, shape.id);
    await HomeWidget.saveWidgetData<String>(keyDdayWidgetSize, widgetSize.id);
    await HomeWidget.saveWidgetData<String>(keyDdayRoomId, roomId ?? '');
    if (item == null) {
      // Title/date kept empty — widget shows cheer text only.
      await HomeWidget.saveWidgetData<String>(keyDdayTitle, '');
      await HomeWidget.saveWidgetData<String>(keyDdayLabel, '');
      await HomeWidget.saveWidgetData<String>(keyDdayDate, '');
      await HomeWidget.saveWidgetData<String>(keyDdayIconId, '');
      await HomeWidget.saveWidgetData<String>(keyDdayCharMe, meId);
      await HomeWidget.saveWidgetData<String>(keyDdayCharFriend, '');
      await HomeWidget.saveWidgetData<String>(keyDdayDuoPose, 'handhold');
      if (_isIOS) {
        final emptyBox = widgetSize.homeSize(_screenWidthDp().toDouble());
        await HomeWidget.saveWidgetData<String>(
          keyDdayDesignWidth,
          emptyBox.width.toString(),
        );
        await HomeWidget.saveWidgetData<String>(
          keyDdayDesignHeight,
          emptyBox.height.toString(),
        );
        await _renderIosTogetherCard(
          box: emptyBox,
          corner: TogetherWidgetSize.defaultCornerDp,
          label: '',
          meId: meId,
          textColor: textColor,
          textScale: textScale,
          textX: 0,
          textY: 0,
          textRotation: 0,
          textFont: WidgetFont.basic,
          bgAsset: bgAsset,
          placed: [
            TogetherPlaced(
              uid: authController.viewerUid,
              characterId: meId,
              x: 0,
              y: 0,
              scale: 1,
            ),
          ],
        );
      }
      return;
    }
    final rawLabel = blockedUsersController.visibleCheer(
      item.id,
      item.latestCheer,
    );
    final host = await loadHostPreviewSize();
    final box = host?.size ?? widgetSize.homeSize(_screenWidthDp().toDouble());
    final corner = host?.cornerDp ?? TogetherWidgetSize.defaultCornerDp;
    var label = rawLabel;
    try {
      label = TogetherCheerLayout.wrap(
        text: rawLabel,
        isPixel: visualStyleController.isPixel,
        textScale: textScale.toDouble(),
        font: ddayController.textFontForRoom(item.id),
      );
    } catch (e) {
      debugPrint('cheer wrap: $e');
      label = rawLabel;
    }
    await HomeWidget.saveWidgetData<String>(keyDdayTitle, '');
    await HomeWidget.saveWidgetData<String>(keyDdayLabel, label);
    await HomeWidget.saveWidgetData<String>(keyDdayDate, '');
    await HomeWidget.saveWidgetData<String>(keyDdayIconId, item.iconId);
    await HomeWidget.saveWidgetData<String>(keyDdayCharMe, meId);
    await HomeWidget.saveWidgetData<String>(
      keyDdayCharFriend,
      item.hasFriend ? (item.friendCharacterId ?? '').trim() : '',
    );
    await HomeWidget.saveWidgetData<String>(keyDdayDuoPose, 'handhold');
    if (_isIOS) {
      await HomeWidget.saveWidgetData<String>(
        keyDdayDesignWidth,
        box.width.toString(),
      );
      await HomeWidget.saveWidgetData<String>(
        keyDdayDesignHeight,
        box.height.toString(),
      );
      final placed = _onLine(
        item,
        box,
        TogetherCrowdLayout.withUserScale(
          placed: TogetherCrowdLayout.resolve(
            people: TogetherCrowdLayout.roster(
              myUid: authController.viewerUid,
              myCharacterId: meId,
              myIds: authController.myIds,
              hostUid: item.cloudOwnerUid,
              friends: item.friends,
            ),
            canvasW: box.width,
            canvasH: box.height,
            charFactor: TogetherWidgetSize.s42.charFactor,
            saved: ddayController.crowdForRoom(item.id),
            themeId: ddayController.bgThemeForRoom(item.id),
          ),
          myUid: authController.viewerUid,
          meScale: ddayController.charScaleForRoom(item.id),
          friendScale: ddayController.friendScaleForRoom(item.id),
          saved: TogetherCrowdLayout.scalesOf(
            ddayController.crowdForRoom(item.id),
          ),
        ),
      );
      await _renderIosTogetherCard(
        box: box,
        corner: corner,
        label: label,
        meId: meId,
        textColor: textColor,
        textScale: textScale,
        textX: textOffsetX.toDouble(),
        textY: textOffsetY.toDouble(),
        textRotation: ddayController.textRotationForRoom(item.id).toDouble(),
        textFont: ddayController.textFontForRoom(item.id),
        bgAsset: bgAsset,
        placed: placed,
        bubbles: _shownBubbles(item.id),
        signs: _shownSigns(item, box, await UserProfileSync.savedNickname()),
        pegs: _shownPegs(item, box, placed),
      );
    }
  }

  /// Renders the decorate preview at its real size into a transparent PNG.
  static Future<bool> _renderIosTogetherCard({
    String imageKey = keyTogetherCardImage,
    required Size box,
    required double corner,
    required String label,
    required String meId,
    required int textColor,
    required int textScale,
    required double textX,
    required double textY,
    required double textRotation,
    required WidgetFont textFont,
    required String bgAsset,
    required List<TogetherPlaced> placed,
    List<TogetherBubble> bubbles = const [],
    List<TogetherSignText> signs = const [],
    List<TogetherPeg> pegs = const [],
  }) async {
    if (!_isIOS) return false;
    final path = await _renderTogetherCardFile(
      imageKey: imageKey,
      box: box,
      corner: corner,
      label: label,
      meId: meId,
      textColor: textColor,
      textScale: textScale,
      textX: textX,
      textY: textY,
      textRotation: textRotation,
      textFont: textFont,
      bgAsset: bgAsset,
      placed: placed,
      bubbles: bubbles,
      signs: signs,
      pegs: pegs,
    );
    return path != null;
  }

  /// Draws a Together card to a PNG file (iOS or Android) and returns its
  /// path, or null. Needs the app on screen: in the background the engine
  /// holds the render until the app is opened.
  static Future<String?> _renderTogetherCardFile({
    required String imageKey,
    required Size box,
    required double corner,
    required String label,
    required String meId,
    required int textColor,
    required int textScale,
    required double textX,
    required double textY,
    required double textRotation,
    required WidgetFont textFont,
    required String bgAsset,
    required List<TogetherPlaced> placed,
    List<TogetherBubble> bubbles = const [],
    List<TogetherSignText> signs = const [],
    List<TogetherPeg> pegs = const [],
    double pixelRatio = 3,
  }) async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return null;
    }
    final decoded = <String, ui.Image>{};
    ui.Image? bgImage;
    ui.Image? filmOverlay;
    try {
      final bgPath = bgAsset.trim();
      final bgIsFile = bgPath.isNotEmpty && !bgPath.startsWith('assets/');
      if (bgPath.isNotEmpty) {
        bgImage = await _decodeUiImage(bgPath);
      }
      if (FilmLook.isOn(bgPath)) {
        filmOverlay = await _decodeUiImage(FilmLook.overlay);
      }
      final stickerImages = <String, ui.Image>{};
      for (final b in bubbles) {
        final asset = TogetherSticker.styleFor(b.sticker)?.asset;
        if (asset == null || stickerImages.containsKey(asset)) continue;
        final image = await _decodeUiImage(asset);
        if (image != null) stickerImages[asset] = image;
      }
      for (final peg in pegs) {
        if (stickerImages.containsKey(peg.asset)) continue;
        final image = await _decodeUiImage(peg.asset);
        if (image != null) stickerImages[peg.asset] = image;
      }
      for (final slot in placed) {
        final id = slot.characterId;
        if (decoded.containsKey(id)) continue;
        final path = AppCharacter.byId(id).assetPath;
        final image = await _decodeUiImage(path);
        if (image != null) decoded[id] = image;
      }
      final charBase = TogetherWidgetSize.s42.charFactor;
      final isPixel = visualStyleController.isPixel;
      // Exact decorate bounds; alpha stays clear so the home widget can letterbox.
      return await HomeWidget.renderFlutterWidget(
        SizedBox(
          width: box.width,
          height: box.height,
          child: ColoredBox(
            color: const Color(0x00000000),
            child: TogetherIosSnapshot(
              width: box.width,
              height: box.height,
              charW: 72 * charBase,
              charH: 96 * charBase,
              label: label,
              placed: placed,
              images: decoded,
              bgImage: bgImage,
              filmOverlay: filmOverlay,
              bgIsFile: bgIsFile,
              isPixel: isPixel,
              textColor: textColor,
              textScale: textScale,
              textX: textX,
              textY: textY,
              textRotation: textRotation,
              textFont: textFont,
              cornerRadius: corner,
              bubbles: bubbles,
              signs: signs,
              pegs: pegs,
              stickerImages: stickerImages,
            ),
          ),
        ),
        key: imageKey,
        logicalSize: Size(box.width, box.height),
        pixelRatio: pixelRatio,
      );
    } catch (e) {
      debugPrint('render together card: $e');
      return null;
    } finally {
      bgImage?.dispose();
      filmOverlay?.dispose();
      for (final image in decoded.values) {
        image.dispose();
      }
    }
  }

  /// Room [roomId]'s card as PNG bytes, drawn like the iPhone widget (iOS or
  /// Android). Sent with a widget edit so friends' iPhones can show it from
  /// the notice without opening the app. Null when it cannot be drawn (app
  /// not on screen, room unknown).
  static Future<Uint8List?> renderRoomCardPng(String roomId) async {
    final matches = ddayController.items.where((e) => e.id == roomId);
    if (matches.isEmpty) return null;
    final card = _cardInputs(
      matches.first,
      await _readHostByRoom(),
      await UserProfileSync.savedNickname(),
    );
    final item = card.item;
    final path = await _renderTogetherCardFile(
      imageKey: 'togetherUploadCard',
      box: card.box,
      corner: TogetherWidgetSize.defaultCornerDp,
      label: card.label,
      meId: card.meId,
      textColor: ddayController.textColorForRoom(item.id),
      textScale: card.textScale,
      textX: ddayController.textOffsetXForRoom(item.id).toDouble(),
      textY: ddayController.textOffsetYForRoom(item.id).toDouble(),
      textRotation: ddayController.textRotationForRoom(item.id).toDouble(),
      textFont: ddayController.textFontForRoom(item.id),
      bgAsset:
          WidgetAlbumBackground.resolvedAsset(
            themeId: ddayController.bgThemeForRoom(item.id),
            roomId: item.id,
          ) ??
          '',
      placed: card.placed,
      bubbles: _shownBubbles(item.id),
      signs: card.signs,
      pegs: card.pegs,
      // 2x keeps the picture well under Firestore's 1 MB document limit and
      // is still sharp on the widget.
      pixelRatio: 2,
    );
    if (path == null) return null;
    try {
      return await File(path).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image?> _decodeUiImage(String path) async {
    try {
      final Uint8List bytes;
      if (path.startsWith('assets/')) {
        bytes = (await rootBundle.load(path)).buffer.asUint8List();
      } else {
        final file = File(path);
        if (!file.existsSync()) return null;
        bytes = await file.readAsBytes();
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (e) {
      debugPrint('decode widget image: $e');
      return null;
    }
  }

  static Future<void> syncThemeOnly() async {
    if (!_supportsWidgets) return;
    try {
      if (_isIOS) {
        await HomeWidget.setAppGroupId(appGroupId);
      }
      await _saveTheme(themeController.palette);
      await _pushCharacterWidget();
    } catch (_) {}
  }

  /// Copies a Flutter asset (or on-disk album photo) into the App Group so the
  /// iOS WidgetKit extension can draw it without Flutter.
  static Future<void> _saveAssetImage({
    required String key,
    required String assetPath,
  }) async {
    final path = assetPath.trim();
    if (path.isEmpty) return;
    try {
      final Uint8List bytes;
      var extension = 'png';
      if (path.startsWith('assets/')) {
        final data = await rootBundle.load(path);
        bytes = data.buffer.asUint8List();
        final lower = path.toLowerCase();
        if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
          extension = 'jpg';
        }
      } else {
        final file = File(path);
        if (!file.existsSync()) return;
        bytes = await file.readAsBytes();
        final lower = path.toLowerCase();
        if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
          extension = 'jpg';
        }
      }
      await HomeWidget.saveFile(key, bytes, extension: extension);
    } catch (e) {
      debugPrint('save widget image $key: $e');
    }
  }

  static Future<void> _saveTheme(AppPalette palette) async {
    // Store as hex strings — Android SharedPreferences may widen Dart ints to Long.
    await HomeWidget.saveWidgetData<String>(
      keyThemeAccent,
      _hex(palette.accent),
    );
    await HomeWidget.saveWidgetData<String>(
      keyThemeBorder,
      _hex(palette.border),
    );
    await HomeWidget.saveWidgetData<String>(
      keyThemeWindowBar,
      _hex(palette.windowBar),
    );
    await HomeWidget.saveWidgetData<String>(
      keyVisualStyle,
      visualStyleController.style.id,
    );
  }

  static String _hex(Color color) {
    final a = (color.a * 255.0).round() & 0xff;
    final r = (color.r * 255.0).round() & 0xff;
    final g = (color.g * 255.0).round() & 0xff;
    final b = (color.b * 255.0).round() & 0xff;
    final value = (a << 24) | (r << 16) | (g << 8) | b;
    return value.toUnsigned(32).toRadixString(16).padLeft(8, '0');
  }

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get _supportsWidgets => _isAndroid || _isIOS;
}
