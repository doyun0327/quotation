import 'dart:ui';

import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_duty.dart';
import 'package:quotation/data/together_fortune.dart';
import 'package:quotation/data/together_gym.dart';
import 'package:quotation/data/together_king.dart';
import 'package:quotation/data/together_lunch.dart';
import 'package:quotation/data/together_pegs.dart';

/// What a background adds around the people: pegs on the washing line, the
/// table and trays at lunch, the weights at the gym, the slips at the fortune
/// teller's, the broom and snacks in the classroom, the king's
/// crown. Every picture of a room (editor, room, widgets) goes through here.
///
/// `everyone` is the uids of the whole room, also people not drawn (blocked):
/// whose day it is must not depend on who is looking.
abstract final class TogetherProps {
  static List<TogetherPlaced> settle(
    List<TogetherPlaced> people, {
    required String themeId,
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
    Iterable<String>? everyone,
  }) {
    if (TogetherLunch.isOn(themeId)) {
      return TogetherLunch.settle(
        people,
        scaleOf: scaleOf,
        box: box,
        sprite: sprite,
      );
    }
    if (TogetherKing.isOn(themeId)) {
      return TogetherKing.settle(
        people,
        everyone: everyone ?? [for (final person in people) person.uid],
        scaleOf: scaleOf,
        box: box,
        sprite: sprite,
      );
    }
    return TogetherPegs.settle(
      people,
      themeId: themeId,
      scaleOf: scaleOf,
      box: box,
      sprite: sprite,
    );
  }

  static List<TogetherPeg> build(
    List<TogetherPlaced> people, {
    required String themeId,
    required double Function(TogetherPlaced) scaleOf,
    required Size box,
    required Size sprite,
    Iterable<String>? everyone,
  }) {
    if (TogetherKing.isOn(themeId)) {
      return TogetherKing.build(people, box: box, sprite: sprite);
    }
    if (TogetherLunch.isOn(themeId)) {
      return TogetherLunch.build(
        people,
        scaleOf: scaleOf,
        box: box,
        sprite: sprite,
      );
    }
    if (TogetherGym.isOn(themeId)) {
      return TogetherGym.build(
        people,
        scaleOf: scaleOf,
        box: box,
        sprite: sprite,
      );
    }
    if (TogetherDuty.isOn(themeId)) {
      return TogetherDuty.build(
        people,
        everyone: everyone ?? [for (final person in people) person.uid],
        scaleOf: scaleOf,
        box: box,
        sprite: sprite,
      );
    }
    if (TogetherFortune.isOn(themeId)) {
      return TogetherFortune.build(
        people,
        scaleOf: scaleOf,
        box: box,
        sprite: sprite,
      );
    }
    return TogetherPegs.build(
      people,
      themeId: themeId,
      scaleOf: scaleOf,
      box: box,
      sprite: sprite,
    );
  }
}
