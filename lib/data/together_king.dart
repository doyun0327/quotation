import 'dart:math' as math;
import 'dart:ui';

import 'package:quotation/data/character_art_insets.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_draw.dart';
import 'package:quotation/data/together_pegs.dart';

/// The throne room: every day one person of the room is king, sits on the
/// throne with a crown on, and has their name on the banner (see
/// TogetherSignLayout). The day after they are back where they stood.
///
/// Nothing is saved: the date and the room's people decide, so every phone
/// shows the same on the same day.
abstract final class TogetherKing {
  static const crown = 'assets/images/widgetbackground/widget_king_crown.webp';

  /// Nothing at all: no crown today.
  static const noCrown = 'assets/images/widgetbackground/widget_blank.webp';

  static bool isOn(String themeId) => themeId == TogetherBgTheme.kingId;

  /// Who is king, day by day.
  static List<String> turns(Iterable<String> uids) =>
      TogetherDraw.turns(uids, game: 'king ');

  // The picture: 1100x514 px, cells of 3 px (tool/widget_bg/king.py).
  static double _cellX(Size box) => box.width * 3 / 1100;
  static double _cellY(Size box) => box.height * 3 / 514;

  /// The middle of the throne, and where the king's feet are.
  static const _throneX = 294.5;
  static const _throneFeet = 129.0;

  /// The floor left of the steps, and where feet are on it.
  static const _floorFrom = 4.0;
  static const _floorTo = 212.0;
  static const _floorFeet = 164.0;
  static const _backFeet = 139.0;

  static ({double left, double right, double top, double bottom}) _gaps(
    TogetherPlaced person,
    double w,
    double h,
  ) => CharacterArtInsets.forAsset(
    AppCharacter.byId(person.characterId).assetPath,
  ).gaps(w, h);

  /// [person] drawn at [scale] with their feet at [cellX], [cellFeet].
  static TogetherPlaced _stand(
    TogetherPlaced person,
    double scale, {
    required double cellX,
    required double cellFeet,
    required Size box,
    required Size sprite,
  }) {
    final w = sprite.width * scale;
    final gap = _gaps(person, w, sprite.height * scale);
    return person.copyWith(
      x: cellX * _cellX(box) - w / 2 - (gap.left - gap.right) / 2 - 4,
      y: box.height - cellFeet * _cellY(box) - gap.bottom,
      rotation: 0,
    );
  }

  /// The size everyone has on the throne, whatever their own.
  static double _throneScale(Size box, Size sprite) =>
      72 / 301 * box.width / sprite.width;

  /// Today's king moves to the throne. Everyone gets both their places
  /// ([TogetherPlaced.places]), so the home widgets can change kings at
  /// midnight on their own.
  static List<TogetherPlaced> settle(
    List<TogetherPlaced> people, {
    required Iterable<String> everyone,
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    final kings = turns(everyone);
    if (kings.isEmpty) return people;
    final scale = _throneScale(box, sprite);
    return [
      for (final person in people)
        () {
          final days = [for (final uid in kings) uid == person.uid ? 1 : 0];
          // [scaleOf] may add a size slider to the layout's own scale.
          final slider = person.scale > 0 ? scaleOf(person) / person.scale : 1;
          final places = [
            person,
            _stand(
              person,
              scale,
              cellX: _throneX,
              cellFeet: _throneFeet,
              box: box,
              sprite: sprite,
            ).copyWith(scale: scale / slider),
          ];
          final today = places[TogetherPeg.today(days)];
          return TogetherPlaced(
            uid: person.uid,
            characterId: person.characterId,
            x: today.x,
            y: today.y,
            scale: today.scale,
            rotation: today.rotation,
            places: places,
            days: days,
          );
        }(),
    ];
  }

  /// A crown for each of [people] (already settled), there on their days.
  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required Size box,
    required Size sprite,
  }) {
    final scale = _throneScale(box, sprite);
    final w = sprite.width * scale;
    final h = sprite.height * scale;
    final dot = w * 3 / 263;
    return [
      for (final person in people)
        if (person.days.isNotEmpty)
          () {
            final top =
                box.height - person.places[1].y - h + _gaps(person, w, h).top;
            final days = [
              for (final day in person.days) day == 1 ? crown : noCrown,
            ];
            return TogetherPeg(
              uid: person.uid,
              asset: TogetherPeg.today(days),
              // Between the ears, a little into the hair.
              center: Offset(_throneX * _cellX(box), top + 1.5 * dot),
              size: Size(19 * dot, 13 * dot),
              daily: days,
            );
          }(),
    ];
  }

  /// Layout size for [count] people on the floor left of the throne.
  static double _fit(int count, Size box, Size sprite) {
    final row = count <= 5 ? count : (count + 1) ~/ 2;
    final cells = (_floorTo - _floorFrom) / (row * 44);
    final fit = math.min(count <= 5 ? 1.0 : .8, cells);
    return math.min(1, _throneScale(box, sprite) * fit);
  }

  /// Everyone side by side left of the throne, in this order; from six
  /// people on in two rows.
  static List<TogetherPlaced> lineUp(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    final count = people.length;
    final back = count <= 5 ? 0 : count ~/ 2;
    return [
      for (final (i, person) in people.indexed)
        () {
          final inBack = i < back;
          final row = inBack ? back : count - back;
          final at = inBack ? i : i - back;
          final step = math.min((_floorTo - _floorFrom) / row, 62.0);
          const middle = (_floorFrom + _floorTo) / 2;
          return _stand(
            person,
            scaleOf(person),
            cellX: middle + (at - (row - 1) / 2) * step,
            cellFeet: inBack ? _backFeet : _floorFeet,
            box: box,
            sprite: sprite,
          );
        }(),
    ];
  }

  /// Sizes the group for the floor. With someone new in it ([saved] does not
  /// know them) everyone lines up again.
  static List<TogetherPlaced> arrange(
    List<TogetherPlaced> people, {
    required Set<String> saved,
    required Size box,
    required Size sprite,
  }) {
    final scale = _fit(people.length, box, sprite);
    final sized = [for (final person in people) person.copyWith(scale: scale)];
    if (sized.every((person) => saved.contains(person.uid))) return sized;
    return lineUp(
      sized,
      scaleOf: (person) => person.scale,
      box: box,
      sprite: sprite,
    );
  }

  /// The cheer text goes on the banner, under the king's name: offsets from
  /// the middle of the card, to the right and up. [textWidth] keeps a long
  /// one on the card.
  static Offset text(Size box, double textWidth) => Offset(
    math.min(0, math.max(-.155 * box.width, (textWidth - box.width) / 2 + 8)),
    box.height * .13,
  );
}
