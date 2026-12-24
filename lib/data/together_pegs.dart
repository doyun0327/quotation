import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:quotation/data/character_art_insets.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';

/// A picture drawn over the people: the two clothes pegs holding [uid], what
/// TogetherLunch puts on the table, or what is in their hands (TogetherHeld).
class TogetherPeg {
  const TogetherPeg({
    required this.uid,
    required this.asset,
    required this.center,
    required this.size,
    this.rotation = 0,
    this.daily = const [],
  });

  final String uid;

  /// Today's picture.
  final String asset;

  /// In dp from the card's top left.
  final Offset center;
  final Size size;

  /// Clockwise degrees.
  final double rotation;

  /// A new picture every day: the one for day d (days since 1970, by the
  /// phone's own calendar) is `daily[d % daily.length]`. The home widgets
  /// count the same way, so they change at midnight on their own.
  final List<String> daily;

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// Days since 1970, by the phone's own calendar.
  static int dayNumber() {
    final now = clock();
    return DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  }

  static T today<T>(List<T> daily) => daily[dayNumber() % daily.length];

  /// [daily] for a widget: the different pictures once, and which of them
  /// each day shows.
  Map<String, Object> dailyJson(Map<String, String> files) {
    final kinds = daily.toSet().toList();
    return {
      'of': [for (final kind in kinds) files[kind] ?? kind],
      'days': [for (final day in daily) kinds.indexOf(day)],
    };
  }
}

/// The washing-line background: whoever is upside down at the line hangs
/// from it by two pegs in their own color.
///
/// Nothing extra is saved. A hanging person is a position and a rotation
/// like any other, so every phone works out the same pegs from the room's
/// layout. Characters have different margins and cards different heights;
/// [settle] takes up the slack so the feet always meet the line.
abstract final class TogetherPegs {
  static const colors = ['pink', 'mint', 'yellow', 'blue'];

  static String assetFor(String color) =>
      'assets/images/widgetbackground/widget_peg_$color.webp';

  /// How far (dp) the feet may be from the line and still be caught by it.
  static const reach = 10.0;

  static bool isOn(String themeId) => themeId == TogetherBgTheme.clotheslineId;

  // The picture: 1100x514 px, cells of 3 px starting one px above the top
  // (tool/widget_bg/tilt_pack.py, rope_y).
  static const _pxW = 1100.0;
  static const _pxH = 514.0;

  /// The free stretch of line between the sock and the towel, in cells.
  static const _freeFrom = 97.0;
  static const _freeTo = 319.0;

  /// The line's distance from the card's top at [dx] dp from its left.
  static double lineY(double dx, double width, double height) {
    final x = dx / width * _pxW / 3;
    final sag = (x - 190) / 200;
    final cell = (23 + 13 * (1 - sag * sag) + (x - 190) * .008).round();
    return (cell * 3 + .5) / _pxH * height;
  }

  static ({double left, double right, double top, double bottom}) _gaps(
    TogetherPlaced person,
    double w,
    double h,
  ) => CharacterArtInsets.forAsset(
    AppCharacter.byId(person.characterId).assetPath,
  ).gaps(w, h);

  static bool _upsideDown(TogetherPlaced person) =>
      (person.rotationDegrees - 180).abs() <= 12;

  /// Where the feet of an upside-down [person] are across the card, and the
  /// `y` at which they meet the line.
  static ({double feetX, double y}) _hung(
    TogetherPlaced person,
    double scale,
    Size box,
    Size sprite,
  ) {
    final w = sprite.width * scale;
    final h = sprite.height * scale;
    final gap = _gaps(person, w, h);
    // Turned over, the art's left margin is on the right.
    final feetX = 4 + person.x + w / 2 + (gap.right - gap.left) / 2;
    // The feet reach a little over the line, for the pegs to bite on.
    final top = lineY(feetX, box.width, box.height) - 1.4 * scale - gap.bottom;
    return (feetX: feetX, y: box.height - top - h);
  }

  static bool isHanging(
    TogetherPlaced person, {
    required String themeId,
    required double scale,
    required Size box,
    required Size sprite,
  }) =>
      isOn(themeId) &&
      _upsideDown(person) &&
      (person.y - _hung(person, scale, box, sprite).y).abs() <= reach;

  /// Whether [person], whichever way up, reaches the line from below: let
  /// go there, the line catches them.
  static bool touches(
    TogetherPlaced person, {
    required double scale,
    required Size box,
    required Size sprite,
  }) {
    final h = sprite.height * scale;
    final gap = _gaps(person, sprite.width * scale, h);
    final top =
        box.height -
        person.y -
        h +
        (_upsideDown(person) ? gap.bottom : gap.top);
    final feetX = _hung(person, scale, box, sprite).feetX;
    return top <= lineY(feetX, box.width, box.height);
  }

  /// [person] turned over with the feet on the line, wherever they were.
  static TogetherPlaced hang(
    TogetherPlaced person, {
    required double scale,
    required Size box,
    required Size sprite,
  }) => person.copyWith(y: _hung(person, scale, box, sprite).y, rotation: 180);

  /// Puts the feet of everyone hanging exactly on the line. [scaleOf] is
  /// the size a person is drawn at; [sprite] the character box at scale 1.
  static List<TogetherPlaced> settle(
    List<TogetherPlaced> people, {
    required String themeId,
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    if (!isOn(themeId)) return people;
    return [
      for (final person in people)
        isHanging(
              person,
              themeId: themeId,
              scale: scaleOf(person),
              box: box,
              sprite: sprite,
            )
            ? person.copyWith(y: _hung(person, scaleOf(person), box, sprite).y)
            : person,
    ];
  }

  /// Everyone in one row on the free stretch of line, close together.
  static List<TogetherPlaced> hangAll(
    List<TogetherPlaced> people, {
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    if (people.isEmpty) return people;
    var widest = 0.0;
    for (final person in people) {
      final w = sprite.width * scaleOf(person);
      final gap = _gaps(person, w, sprite.height * scaleOf(person));
      final art = w - gap.left - gap.right;
      if (art > widest) widest = art;
    }
    final from = _freeFrom * 3 / _pxW * box.width;
    final to = _freeTo * 3 / _pxW * box.width;
    final last = people.length - 1;
    final room = (to - from - widest).clamp(0.0, double.infinity);
    final step = last == 0 ? 0.0 : (room / last).clamp(0.0, widest + 6);
    final first = (from + to) / 2 - step * last / 2;
    return [
      for (final (i, person) in people.indexed)
        () {
          final scale = scaleOf(person);
          final off = _hung(person, scale, box, sprite).feetX - person.x;
          return hang(
            person.copyWith(x: first + step * i - off),
            scale: scale,
            box: box,
            sprite: sprite,
          );
        }(),
    ];
  }

  /// The pegs to draw over [people] (already settled).
  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required String themeId,
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
  }) {
    if (!isOn(themeId)) return const [];
    // By uid, not by drawing order: that differs from phone to phone.
    final order = [for (final person in people) person.uid]..sort();
    return [
      for (final person in people)
        if (isHanging(
          person,
          themeId: themeId,
          scale: scaleOf(person),
          box: box,
          sprite: sprite,
        ))
          () {
            final scale = scaleOf(person);
            final feetX = _hung(person, scale, box, sprite).feetX;
            // One cell of the art, at this person's size.
            final cell = sprite.width * scale * 3 / 263;
            return TogetherPeg(
              uid: person.uid,
              asset: assetFor(
                colors[order.indexOf(person.uid) % colors.length],
              ),
              center: Offset(feetX, lineY(feetX, box.width, box.height)),
              size: Size(13 * cell, 9 * cell),
            );
          }(),
    ];
  }

  /// Android draws these as the lowest stickers (see
  /// `TogetherBubble.widgetJson`): x/y from the card's center, y up.
  static List<Map<String, Object>> widgetJson(
    List<TogetherPeg> pegs,
    Size box,
  ) => [
    for (final peg in pegs)
      {
        'k': peg.asset,
        'kw': peg.size.width,
        'kh': peg.size.height,
        'x': peg.center.dx - box.width / 2,
        'y': box.height / 2 - peg.center.dy,
        'r': ((peg.rotation.round() % 360) + 360) % 360,
        's': 100,
        // Android stretches it over the card, like the background.
        if (peg.size == box) 'full': true,
        if (peg.daily.isNotEmpty) ...peg.dailyJson(const {}),
      },
  ];
}
