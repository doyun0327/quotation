import 'dart:math' as math;
import 'dart:ui';

import 'package:quotation/data/character_art_insets.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_pegs.dart';

/// Something in everyone's hands, a new one every day: the weights at the gym,
/// the slips at the fortune teller's. It moves, grows and turns with them.
abstract final class TogetherHeld {
  /// The hands, as a part of the drawn character's height.
  static const _hands = .758;

  /// [daysOf] gives a person's pictures day by day (see [TogetherPeg.daily]).
  /// They are [dots] big, with the hands at [grip] (tool/widget_bg/gym.py,
  /// fortune.py, duty.py).
  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
    required List<String> Function(String uid) daysOf,
    Size dots = const Size(80, 42),
    Offset grip = const Offset(40.5, 20.5),
  }) {
    return [
      for (final person in people)
        () {
          final scale = scaleOf(person);
          final w = sprite.width * scale;
          final h = sprite.height * scale;
          final gap = CharacterArtInsets.forAsset(
            AppCharacter.byId(person.characterId).assetPath,
          ).gaps(w, h);
          // One dot of the character art in dp.
          final dot = w * 3 / 263;
          // From the middle of the character, then turned with it.
          final dx =
              (gap.left - gap.right) / 2 + (dots.width / 2 - grip.dx) * dot;
          final dy =
              gap.top +
              (h - gap.top - gap.bottom) * _hands -
              h / 2 +
              (dots.height / 2 - grip.dy) * dot;
          final turn = person.rotation * math.pi / 180;
          final days = daysOf(person.uid);
          return TogetherPeg(
            uid: person.uid,
            asset: TogetherPeg.today(days),
            center:
                Offset(4 + person.x + w / 2, box.height - person.y - h / 2) +
                Offset(
                  dx * math.cos(turn) - dy * math.sin(turn),
                  dx * math.sin(turn) + dy * math.cos(turn),
                ),
            size: dots * dot,
            rotation: person.rotation,
            daily: days,
          );
        }(),
    ];
  }
}
