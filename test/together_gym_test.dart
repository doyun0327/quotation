import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_gym.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_props.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_bg_picker.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _box = Size(301, 140.6);
const _gym = TogetherBgTheme.gymId;

/// Set GYM_SHOTS to a folder to look at the screens.
final _shots = Platform.environment['GYM_SHOTS'];

List<TogetherPeg> _gear(int n, {bool reversed = false}) {
  final people = TogetherCrowdLayout.resolve(
    people: [
      for (var i = 0; i < n; i++)
        TogetherCrowdPerson(uid: 'u$i', characterId: 'basic'),
    ],
    canvasW: _box.width,
    canvasH: _box.height,
    saved: const [],
    themeId: _gym,
  );
  return TogetherProps.build(
    reversed ? people.reversed.toList() : people,
    themeId: _gym,
    scaleOf: (p) => p.scale,
    box: _box,
    sprite: const Size(72, 96),
  );
}

Map<String, String> _held(List<TogetherPeg> gear) => {
  for (final g in gear) g.uid: g.asset,
};

void main() {
  tearDown(() => TogetherPeg.clock = DateTime.now);

  test('new weights every day, the same on every phone', () {
    Map<String, String>? yesterday;
    final seen = <String, Set<String>>{};
    for (var d = 1; d <= 60; d++) {
      TogetherPeg.clock = () => DateTime(2026, 12, d);
      final held = _held(_gear(4));
      expect(held.values.toSet(), hasLength(4));
      expect(_held(_gear(4, reversed: true)), held);
      TogetherPeg.clock = () => DateTime(2026, 12, d, 23, 59, 59);
      expect(_held(_gear(4)), held);
      for (final e in held.entries) {
        seen.putIfAbsent(e.key, () => {}).add(e.value);
        expect(e.value, isNot(yesterday?[e.key]), reason: '${e.key} day $d');
      }
      yesterday = held;
    }
    expect([for (final s in seen.values) s.length], everyElement(4));
  });

  test('the widgets can tell the day by themselves', () {
    TogetherPeg.clock = () => DateTime(2026, 12, 24);
    final gear = _gear(5);
    final json = TogetherPegs.widgetJson(gear, _box);
    // 2026-12-24 is day 20811 since 1970.
    expect(DateTime.utc(1970).add(const Duration(days: 20811)).day, 24);
    for (final (i, j) in json.indexed) {
      final of = j['of']! as List;
      final days = j['days']! as List;
      expect(of, hasLength(4));
      expect(days, hasLength(24));
      expect(of[days[20811 % 24] as int], gear[i].asset);
    }
    expect(jsonEncode(json).length, lessThan(3500));
  });

  testWidgets('gear follows its person in the editor', (tester) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TogetherPeg.clock = () => DateTime(2026, 12, 24);
    SharedPreferences.setMockInitialValues({
      'decorate_coach_done_v1': true,
      'dday_items_v1': jsonEncode([
        for (final (id, n) in [('r', 3), ('s', 6)])
          {
            'id': id,
            'title': 'Room',
            'targetDate': '2026-12-01',
            'latestCheer': 'One more!',
            'friends': [
              for (var i = 0; i < n; i++) {'uid': 'f$i', 'characterId': 'basic'},
            ],
          },
      ]),
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await ddayController.load();

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> open(String id) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            child: DdayWidgetDecorateScreen(key: ValueKey(id), roomId: id),
          ),
        ),
      );
      await settle();
    }

    Future<void> shot(String name) async {
      if (_shots == null) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 600)),
      );
      await settle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    TogetherWidgetPreview preview() =>
        tester.widget(find.byType(TogetherWidgetPreview));
    TogetherPreviewSprite sprite(String uid) =>
        preview().crowd!.firstWhere((s) => s.keyId == uid);
    TogetherPeg gear(String uid) =>
        preview().pegs.firstWhere((p) => p.uid == uid);
    Offset at(String uid) {
      final p = preview();
      final s = sprite(uid);
      return tester.getTopLeft(find.byType(TogetherWidgetPreview)) +
          Offset(
            4 + s.x + p.charW * s.scale / 2,
            p.height - s.y - p.charH * s.scale * .55,
          );
    }

    Future<void> pick(String id) async {
      final tile = find.byKey(ValueKey('bg-$id'));
      final row = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> && key.value.startsWith('bg-');
      });
      final rowAt = Offset(195, tester.getCenter(row.first).dy);
      await tester.dragFrom(rowAt, const Offset(3000, 0));
      await settle();
      for (var i = 0; i < 30 && tile.evaluate().isEmpty; i++) {
        await tester.dragFrom(rowAt, const Offset(-150, 0));
        await settle();
      }
      await tester.ensureVisible(tile);
      await settle();
      await tester.tap(tile);
      await settle();
    }

    Future<void> otherTab() async {
      final tabs = find.descendant(
        of: find.byType(TogetherBgTabs),
        matching: find.byType(GestureDetector),
      );
      await tester.ensureVisible(tabs.last);
      await tester.tap(tabs.last);
      await settle();
    }

    await open('r');
    // Not a pastel one: it is in the other tab.
    await otherTab();
    await pick(_gym);
    expect(ddayController.bgThemeForRoom('r'), _gym);
    expect(preview().pegs, hasLength(4));
    await shot('gym4');

    await tester.tapAt(at('f1'));
    await settle();
    final person = Offset(sprite('f1').x, sprite('f1').y);
    final held = gear('f1');
    await tester.dragFrom(at('f1'), const Offset(25, -40));
    await settle();
    final moved = Offset(sprite('f1').x, sprite('f1').y) - person;
    expect(moved.dx, greaterThan(5));
    expect(moved.dy, greaterThan(5));
    expect(gear('f1').center.dx - held.center.dx, closeTo(moved.dx, .01));
    expect(held.center.dy - gear('f1').center.dy, closeTo(moved.dy, .01));
    expect(gear('f1').asset, held.asset);

    sprite('f1').onPinchStart!();
    sprite('f1').onPinch!(1.4);
    await settle();
    expect(gear('f1').size.width, closeTo(held.size.width * 1.4, .5));
    await shot('gym_big');

    await open('s');
    await otherTab();
    await pick(_gym);
    expect(preview().pegs, hasLength(7));
    await shot('gym7');
    await pick('none');
    expect(preview().pegs, isEmpty);
  });

  test('turned over, the weights stay in the hands', () {
    TogetherPeg at(double r) => TogetherGym.build(
      [
        TogetherPlaced(
          uid: 'a',
          characterId: 'basic',
          x: 100,
          y: 20,
          scale: 1,
          rotation: r,
        ),
      ],
      scaleOf: (p) => p.scale,
      box: _box,
      sprite: const Size(72, 96),
    ).single;
    final middle = Offset(4 + 100 + 36, _box.height - 20 - 48);
    final up = at(0).center - middle;
    final down = at(180).center - middle;
    expect(up.dy, greaterThan(5));
    expect(down.dx, closeTo(-up.dx, .01));
    expect(down.dy, closeTo(-up.dy, .01));
  });
}
