import 'package:flutter/material.dart';
import 'package:quotation/l10n/locale_controller.dart';

/// The two tabs of the background picker.
enum TogetherBgTab { pastel, theme }

/// Background themes for the Together home widget (image assets).
class TogetherBgTheme {
  const TogetherBgTheme({
    required this.id,
    required this._assetPath,
    this.localized = false,
  });

  final String id;

  final String _assetPath;

  /// The picture has words in it, one file per app language
  /// (name_ko.webp, name_en.webp, name_ja.webp). [_assetPath] is then the name
  /// without the language, so each friend sees their own language.
  final bool localized;

  /// Empty = transparent / no image.
  String get assetPath => localized
      ? '${_assetPath}_${localeController.language.id}.webp'
      : _assetPath;

  bool get isNone => _assetPath.isEmpty;

  /// Backgrounds with two lines for the room's names (see
  /// TogetherSignLayout).
  static const marriageId = 'contract_marriage';
  static const friendsId = 'contract_friends';
  static const ticketId = 'scene_ticket';

  static const chatId = 'scene_chat';
  static const filmId = 'scene_film';

  /// People turned upside down hang here (see TogetherPegs).
  static const clotheslineId = 'scene_clothesline';

  /// Everyone sits at a table with a tray (see TogetherLunch).
  static const lunchId = 'scene_lunch';

  /// Everyone lifts something, new every day (see TogetherGym).
  static const gymId = 'scene_gym';

  /// Everyone holds their luck of the day (see TogetherFortune).
  static const fortuneId = 'scene_fortune';

  /// One person a day has cleaning duty (see TogetherDuty).
  static const dutyId = 'scene_duty';

  /// One person a day is king (see TogetherKing).
  static const kingId = 'scene_king';

  /// iPhone “투명” stand-in: frosted glass fill baked into the widget PNG
  /// (wallpaper cannot show through; Color.clear becomes a white plate).
  static const iosGlassFill = Color(0x72EEF1F5);

  /// Light edge highlight for the glass fill.
  static const iosGlassHighlight = Color(0x55FFFFFF);

  /// Cool shade so the glass reads as translucent, not paper white.
  static const iosGlassShade = Color(0x2894A0B0);

  /// iPhone, no home-screenshot registered: the pastel PNGs are mostly
  /// see-through, so a glass plate behind them looked white. The widget draws
  /// this soft base color instead. Null for every other theme.
  static const _iosPastelTints = <String, String>{
    'pastel_1': 'E3EBF3',
    'pastel_2': 'F6D9E4',
    'pastel_3': 'FCE6E6',
    'pastel_4': 'EFEEEE',
    'pastel_5': 'EBF4FD',
    'pastel_6': 'F0F8FD',
    'pastel_7': 'D7E5D1',
    'pastel_8': 'F1EFF3',
    'pastel_9': 'F4EED6',
    'pastel_10': 'DFE9D6',
  };

  static String? iosPastelTint(String? themeId) => _iosPastelTints[themeId];

  /// Pastel themes that cover the whole widget (no see-through pixels), so
  /// no home photo is needed behind them on iPhone: the polaroid.
  static const _opaquePastels = {'pastel_11'};

  /// A shape with see-through space around it: "투명" or a pastel other than
  /// [_opaquePastels]. On iPhone these show the registered home photo.
  static bool isSeeThrough(String themeId) =>
      themeId == none.id ||
      (themeId.startsWith('pastel_') && !_opaquePastels.contains(themeId));

  /// Photo picked from the device album. The file path is stored separately.
  static const albumId = 'album';

  static const none = TogetherBgTheme(id: 'none', assetPath: '');

  /// Themes from [assets/images/widgetbackground/].
  static final all = <TogetherBgTheme>[
    none,
    // Pastel first, right after the sticker tiles (see TogetherSticker).
    // The polaroid (pastel_11, free) leads the pastel line, then the hearts
    // pastel_2 and pastel_3; airplane (pastel_1) sits right after the
    // four-leaf clover (pastel_7).
    for (final i in const [11, 2, 3, 4, 5, 6, 7, 1, 8, 9, 10])
      TogetherBgTheme(
        id: 'pastel_$i',
        assetPath: 'assets/images/widgetbackground/widget_pastel_$i.webp',
      ),
    const TogetherBgTheme(
      id: 'scene_fishbowl',
      assetPath: 'assets/images/widgetbackground/widget_fishbowl.webp',
    ),
    const TogetherBgTheme(
      id: chatId,
      assetPath: 'assets/images/widgetbackground/widget_chat',
      localized: true,
    ),
    const TogetherBgTheme(
      id: ticketId,
      assetPath: 'assets/images/widgetbackground/widget_ticket.webp',
    ),
    const TogetherBgTheme(
      id: filmId,
      assetPath: 'assets/images/widgetbackground/widget_film.webp',
    ),
    // Situation comedy pack (tool/widget_bg/situation_pack.py), all free.
    for (final name in const [
      'wanted',
      'news',
      'claw',
      'fight',
      'lovesim',
      'pet',
      'cctv',
      'milkbath',
      'picnic',
      'clothesline',
      'lunch',
      'gym',
      'fortune',
    ])
      TogetherBgTheme(
        id: 'scene_$name',
        assetPath: 'assets/images/widgetbackground/widget_$name.webp',
      ),
    const TogetherBgTheme(
      id: dutyId,
      assetPath: 'assets/images/widgetbackground/widget_duty',
      localized: true,
    ),
    const TogetherBgTheme(
      id: kingId,
      assetPath: 'assets/images/widgetbackground/widget_king',
      localized: true,
    ),
    const TogetherBgTheme(
      id: marriageId,
      assetPath: 'assets/images/widgetbackground/widget_marriage',
      localized: true,
    ),
    const TogetherBgTheme(
      id: friendsId,
      assetPath: 'assets/images/widgetbackground/widget_friends',
      localized: true,
    ),
    TogetherBgTheme(
      id: 'widget_background',
      assetPath: 'assets/images/widgetbackground/widget_background.webp',
    ),
    TogetherBgTheme(
      id: 'widget_background2',
      assetPath: 'assets/images/widgetbackground/widget_background2.webp',
    ),
    TogetherBgTheme(
      id: 'widget_background6',
      assetPath: 'assets/images/widgetbackground/background6.webp',
    ),
    TogetherBgTheme(
      id: 'widget_background7',
      assetPath: 'assets/images/widgetbackground/background7.webp',
    ),
    TogetherBgTheme(
      id: 'widget_background8',
      assetPath: 'assets/images/widgetbackground/background8.webp',
    ),
    TogetherBgTheme(
      id: 'widget_background10',
      assetPath: 'assets/images/widgetbackground/widget_background10.webp',
    ),
    TogetherBgTheme(
      id: 'background11',
      assetPath: 'assets/images/widgetbackground/background11.webp',
    ),
    TogetherBgTheme(
      id: 'background13',
      assetPath: 'assets/images/widgetbackground/backgroudn13.webp',
    ),
    TogetherBgTheme(
      id: 'back_gr',
      assetPath: 'assets/images/widgetbackground/back_gr.webp',
    ),
    for (final i in const [2, 3, 6, 7, 9])
      TogetherBgTheme(
        id: 'background_final_$i',
        assetPath: 'assets/images/widgetbackground/background_final ($i).webp',
      ),
    const TogetherBgTheme(
      id: 'background_final_10',
      assetPath: 'assets/images/widgetbackground/background_final(10).webp',
    ),
  ];

  /// Picker shows transparent plus every bundled photo.
  static List<TogetherBgTheme> get choices => all;

  /// Free scenes drawn in pastel colors; they sit with the pastel line.
  static const _pastelScenes = {
    'scene_milkbath',
    'scene_picnic',
    clotheslineId,
    lunchId,
  };

  TogetherBgTab get tab =>
      id.startsWith('pastel_') || _pastelScenes.contains(id)
      ? TogetherBgTab.pastel
      : TogetherBgTab.theme;

  /// A picker tab: transparent first, then its backgrounds, the free ones
  /// before the paid ones.
  static List<TogetherBgTheme> inTab(TogetherBgTab tab) {
    final own = [
      for (final t in all)
        if (!t.isNone && t.tab == tab) t,
    ];
    return [
      none,
      ...own.where((t) => !requiresPremium(t)),
      ...own.where(requiresPremium),
    ];
  }

  /// Free pastel backgrounds: the polaroid.
  static const _freePastels = {'pastel_11'};

  /// Only the pastel set is paid: airplane (pastel_1), the four hearts
  /// (2-5), cloud (6), four-leaf clover (7), rainbow (8) and the two buses
  /// (9, 10). The polaroid (11) and every other background are free for
  /// good, also once the free trial is over.
  /// By id, so reordering the picker never changes what is locked.
  static bool requiresPremium(TogetherBgTheme theme) =>
      theme.id.startsWith('pastel_') && !_freePastels.contains(theme.id);

  static TogetherBgTheme byId(String? id) {
    if (id == null || id.isEmpty) return none;
    if (id == albumId) return const TogetherBgTheme(id: albumId, assetPath: '');
    for (final t in all) {
      if (t.id == id) return t;
    }
    // Legacy: treat unknown as none.
    return none;
  }
}
