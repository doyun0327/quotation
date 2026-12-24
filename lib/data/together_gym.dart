import 'dart:ui';

import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_held.dart';
import 'package:quotation/data/together_pegs.dart';

/// The gym background: everyone holds a barbell, a kettlebell or dumbbells,
/// dealt anew every day.
///
/// Nothing is saved: the date and the room's people decide, so every phone
/// shows the same on the same day, and the home widgets can pass midnight
/// without the app (they get the whole cycle, see [TogetherPeg.daily]).
abstract final class TogetherGym {
  /// Heavy barbell, light barbell, kettlebell, two dumbbells.
  static const gear = 4;

  static String gearAsset(int i) =>
      'assets/images/widgetbackground/widget_gym_gear${i + 1}.webp';

  static bool isOn(String themeId) => themeId == TogetherBgTheme.gymId;

  /// Who gets what on each day of the cycle: all orders of the four, so
  /// that nobody holds the same thing two days in a row.
  static const _deals = [
    '0123',
    '1230',
    '3012',
    '2301',
    '1032',
    '0321',
    '2103',
    '3210',
    '1302',
    '2031',
    '0213',
    '3120',
    '2013',
    '3102',
    '0231',
    '1320',
    '3201',
    '0132',
    '1023',
    '0312',
    '2130',
    '3021',
    '1203',
    '2310',
  ];

  /// What the [i]th person lifts, day by day.
  static List<String> _days(int i) => [
    for (final deal in _deals) gearAsset(int.parse(deal[i % gear])),
  ];

  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    // By uid, not by drawing order: that differs from phone to phone.
    final order = [for (final person in people) person.uid]..sort();
    return TogetherHeld.build(
      people,
      scaleOf: scaleOf,
      box: box,
      sprite: sprite,
      daysOf: (uid) => _days(order.indexOf(uid)),
    );
  }
}
