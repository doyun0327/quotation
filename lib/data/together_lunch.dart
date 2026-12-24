import 'dart:math' as math;
import 'dart:ui';

import 'package:quotation/data/character_art_insets.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_pegs.dart';

/// The school-lunch background: everyone sits behind one long table, which
/// is drawn over their legs, with a tray each.
///
/// Nothing extra is saved. Only where people are across the card counts;
/// [settle] sits them down, whatever height the layout has for them, so a
/// friend who has just joined gets a seat and a tray too.
abstract final class TogetherLunch {
  static const table = 'assets/images/widgetbackground/widget_lunch_table.webp';

  /// Four trays with different helpings.
  static const trays = 4;

  static String trayAsset(int i) =>
      'assets/images/widgetbackground/widget_lunch_tray${i % trays + 1}.webp';

  static bool isOn(String themeId) => themeId == TogetherBgTheme.lunchId;

  // The picture: 514 px high, cells of 3 px starting one px above the top
  // (tool/widget_bg/lunch.py).
  static double _row(double cell, double height) =>
      (cell * 3 - 1) / 514 * height;

  /// The far edge of the table, and how far down a tray may stand.
  static const _edge = 115.0;
  static const _front = 158.0;

  /// The part of a character that shows above the table.
  static const _above = .75;

  /// One dot of the character art in dp: the trays are drawn as fine.
  static double _dot(Size sprite, double scale) =>
      sprite.width * scale * 3 / 263;

  /// The cheer text sits over the kitchen, clear of the heads. As an offset
  /// from the middle of the card, up.
  static double textY(double height) => height * .29;

  /// Lower than this it would be behind the table.
  static double minTextY(double height) => -height * .06;

  /// Layout size for [count] people in one row: full size up to five.
  static double _fit(int count, double width, Size sprite) =>
      math.min(1, width * .96 / (count * 60 * _dot(sprite, 1)));

  static ({double left, double right, double top, double bottom}) _gaps(
    TogetherPlaced person,
    double w,
    double h,
  ) => CharacterArtInsets.forAsset(
    AppCharacter.byId(person.characterId).assetPath,
  ).gaps(w, h);

  /// The middle of the drawn character, from its `x`.
  static double _middle(TogetherPlaced person, double scale, Size sprite) {
    final w = sprite.width * scale;
    final gap = _gaps(person, w, sprite.height * scale);
    return 4 + w / 2 + (gap.left - gap.right) / 2;
  }

  /// Sizes the group for one row. With someone new in it ([saved] does not
  /// know them) all move up: the others in their order, then the new ones.
  static List<TogetherPlaced> arrange(
    List<TogetherPlaced> people, {
    required Set<String> saved,
    required double width,
    required Size sprite,
  }) {
    if (people.isEmpty) return people;
    final scale = _fit(people.length, width, sprite);
    final sized = [for (final person in people) person.copyWith(scale: scale)];
    if (sized.every((person) => saved.contains(person.uid))) return sized;
    final order = [
      ...sized.where((person) => saved.contains(person.uid)).toList()
        ..sort((a, b) => a.x.compareTo(b.x)),
      ...sized.where((person) => !saved.contains(person.uid)),
    ];
    final seated = {
      for (final person in inRow(
        order,
        scaleOf: (person) => person.scale,
        width: width,
        sprite: sprite,
      ))
        person.uid: person,
    };
    return [for (final person in sized) seated[person.uid]!];
  }

  /// [people] side by side along the table, in this order.
  static List<TogetherPlaced> inRow(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required double width,
    required Size sprite,
  }) {
    if (people.isEmpty) return people;
    final dot = _dot(sprite, people.first.scale);
    final step = math.min(width * .96 / people.length, 66 * dot);
    // The spoon and chopsticks stick out on the right.
    final first = width / 2 - 2 * dot - step * (people.length - 1) / 2;
    return [
      for (final (i, person) in people.indexed)
        person.copyWith(
          x: first + step * i - _middle(person, scaleOf(person), sprite),
        ),
    ];
  }

  /// Everyone on their seat.
  static List<TogetherPlaced> settle(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) => [
    for (final person in people)
      () {
        final scale = scaleOf(person);
        final h = sprite.height * scale;
        final gap = _gaps(person, sprite.width * scale, h);
        final headUp = (person.rotationDegrees - 180).abs() > 90;
        final art = h - gap.top - gap.bottom;
        final top =
            _row(_edge, box.height) -
            art * _above -
            (headUp ? gap.top : gap.bottom);
        return person.copyWith(y: box.height - top - h);
      }(),
  ];

  /// The table, then a tray in front of each of [people] (already settled).
  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    // By uid, not by drawing order: that differs from phone to phone.
    final order = [for (final person in people) person.uid]..sort();
    return [
      TogetherPeg(
        uid: '',
        asset: table,
        center: box.center(Offset.zero),
        size: box,
      ),
      for (final person in people)
        () {
          final scale = scaleOf(person);
          // Grows with its owner as far as the table is deep.
          final dot = _dot(sprite, math.min(scale, 1.25));
          final middle = person.x + _middle(person, scale, sprite);
          final bottom = math.min(
            _row(_edge + 6, box.height) + 27 * dot,
            _row(_front, box.height),
          );
          // 58x39 dots: the plate's middle is 26 from the left, its lower
          // edge 36 from the top.
          return TogetherPeg(
            uid: person.uid,
            asset: trayAsset(order.indexOf(person.uid)),
            center: Offset(middle + 3 * dot, bottom - 16.5 * dot),
            size: Size(58 * dot, 39 * dot),
          );
        }(),
    ];
  }
}
