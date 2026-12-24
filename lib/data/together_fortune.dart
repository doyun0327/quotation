import 'dart:ui';

import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_draw.dart';
import 'package:quotation/data/together_held.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/l10n/locale_controller.dart';

/// The fortune teller's background: everyone holds a slip with their luck
/// of the day.
///
/// Nothing is saved: the date and the person decide, so every phone shows
/// the same luck on the same day, in its own language. Each person draws for
/// themselves; two friends can both be lucky.
abstract final class TogetherFortune {
  /// Out of a hundred days: great, good, so-so and no luck.
  static const odds = [15, 35, 35, 15];

  static String slipAsset(int luck, String language) =>
      'assets/images/widgetbackground/widget_fortune_$language${luck + 1}.webp';

  static bool isOn(String themeId) => themeId == TogetherBgTheme.fortuneId;

  static final _drawn = <String, List<int>>{};

  /// [uid]'s luck day by day: the same hundred slips for everyone, shuffled
  /// by uid.
  static List<int> luckOf(String uid) => _drawn.putIfAbsent(
    uid,
    () => TogetherDraw(uid).shuffled([
      for (final (luck, days) in odds.indexed)
        for (var i = 0; i < days; i++) luck,
    ]),
  );

  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    final language = localeController.language.id;
    return TogetherHeld.build(
      people,
      scaleOf: scaleOf,
      box: box,
      sprite: sprite,
      daysOf: (uid) => [
        for (final luck in luckOf(uid)) slipAsset(luck, language),
      ],
    );
  }
}
