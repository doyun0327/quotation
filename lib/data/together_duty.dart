import 'dart:ui';

import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_draw.dart';
import 'package:quotation/data/together_held.dart';
import 'package:quotation/data/together_pegs.dart';

/// The classroom: every day one person of the room has cleaning duty and
/// holds the broom, their name on the blackboard (see TogetherSignLayout).
/// Everyone else has a snack in one hand.
///
/// Nothing is saved: the date and the room's people decide, so every phone
/// shows the same on the same day.
abstract final class TogetherDuty {
  static const broom = 'assets/images/widgetbackground/widget_duty_item1.webp';

  /// Three snacks, each in the left and in the right hand.
  static const snacks = 6;

  static String snackAsset(int i) =>
      'assets/images/widgetbackground/widget_duty_item${i + 2}.webp';

  static bool isOn(String themeId) => themeId == TogetherBgTheme.dutyId;

  /// Who is on duty, day by day.
  static List<String> turns(Iterable<String> uids) => TogetherDraw.turns(uids);

  static List<String> _daysOf(String uid, List<String> turns) {
    final draw = TogetherDraw('snack $uid');
    return [
      for (final onDuty in turns)
        () {
          final snack = draw.next(snacks);
          return onDuty == uid ? broom : snackAsset(snack);
        }(),
    ];
  }

  /// [everyone] in the room, also those not among [people] (blocked).
  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required Iterable<String> everyone,
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    final days = turns(everyone);
    return TogetherHeld.build(
      people,
      scaleOf: scaleOf,
      box: box,
      sprite: sprite,
      dots: const Size(80, 64),
      grip: const Offset(40.5, 46.5),
      daysOf: (uid) => _daysOf(uid, days),
    );
  }
}
