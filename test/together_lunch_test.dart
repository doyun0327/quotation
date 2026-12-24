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
import 'package:quotation/data/together_lunch.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_props.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _box = Size(301, 140.6);
const _sprite = Size(72, 96);
const _lunch = TogetherBgTheme.lunchId;

/// Set LUNCH_SHOTS to a folder to look at the screens.
final _shots = Platform.environment['LUNCH_SHOTS'];

List<TogetherPlaced> _room(int n, {List<TogetherCrowdSaved> saved = const []}) =>
    TogetherCrowdLayout.resolve(
      people: [
        for (var i = 0; i < n; i++)
          TogetherCrowdPerson(uid: 'u$i', characterId: 'basic'),
      ],
      canvasW: _box.width,
      canvasH: _box.height,
      saved: saved,
      themeId: _lunch,
    );

List<TogetherPeg> _props(List<TogetherPlaced> people) => TogetherProps.build(
  TogetherProps.settle(
    people,
    themeId: _lunch,
    scaleOf: (p) => p.scale,
    box: _box,
    sprite: _sprite,
  ),
  themeId: _lunch,
  scaleOf: (p) => p.scale,
  box: _box,
  sprite: _sprite,
);

void main() {
  test('one to ten people sit in one row, each with a tray of their own', () {
    for (var n = 1; n <= 10; n++) {
      final props = _props(_room(n));
      expect(props, hasLength(n + 1));
      expect(props.first.asset, TogetherLunch.table);
      expect(props.first.size, _box);
      final trays = [
        for (final p in props.skip(1))
          Rect.fromCenter(
            center: p.center,
            width: p.size.width,
            height: p.size.height,
          ),
      ];
      for (final (i, tray) in trays.indexed) {
        expect(tray.left, greaterThanOrEqualTo(0), reason: '$n people');
        expect(tray.right, lessThanOrEqualTo(_box.width), reason: '$n people');
        expect(tray.bottom, lessThan(_box.height), reason: '$n people');
        if (i > 0) {
          expect(tray.left, greaterThan(trays[i - 1].right - .5));
        }
      }
      expect(
        {for (final p in props.skip(1)) p.asset},
        hasLength(n < 4 ? n : 4),
      );
    }
    expect(_room(5).first.scale, 1);
    expect(_room(7).first.scale, closeTo(.84, .02));
  });

  test('a friend who joins gets a seat; saved places stay otherwise', () {
    TogetherCrowdSaved at(String uid, int x) =>
        (uid: uid, x: x, y: 3, rotation: 0, scale: 100);
    final saved = [at('u0', 200), at('u1', 20)];
    expect([for (final p in _room(2, saved: saved)) p.x], [200, 20]);
    final joined = _room(3, saved: saved);
    expect(joined[1].x, lessThan(joined[0].x));
    expect(joined[0].x, lessThan(joined[2].x));
    expect(_props(joined), hasLength(4));
  });

  test('Android stretches the table over the card', () {
    final json = TogetherPegs.widgetJson(_props(_room(2)), _box);
    expect([for (final j in json) j['full']], [true, null, null]);
  });

  testWidgets('sit down, move, grow, turn, leave the table', (tester) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    SharedPreferences.setMockInitialValues({
      'decorate_coach_done_v1': true,
      'dday_items_v1': jsonEncode([
        for (final (id, n) in [('r', 3), ('s', 6)])
          {
            'id': id,
            'title': 'Room',
            'targetDate': '2026-12-01',
            'latestCheer': 'Lunch!',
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
        final image = await boundary.toImage(pixelRatio: 3);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    TogetherWidgetPreview preview() =>
        tester.widget(find.byType(TogetherWidgetPreview));
    TogetherPreviewSprite sprite(String uid) =>
        preview().crowd!.firstWhere((s) => s.keyId == uid);
    TogetherPeg tray(String uid) =>
        preview().pegs.firstWhere((p) => p.uid == uid);
    // The face, above the table.
    Offset at(String uid) {
      final p = preview();
      final s = sprite(uid);
      return tester.getTopLeft(find.byType(TogetherWidgetPreview)) +
          Offset(
            4 + s.x + p.charW * s.scale / 2,
            p.height - s.y - p.charH * s.scale * .58,
          );
    }

    Future<void> pick(String id) async {
      final tile = find.byKey(ValueKey('bg-$id'));
      final row = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> && key.value.startsWith('bg-');
      });
      final rowAt = Offset(195, tester.getCenter(row.first).dy);
      // Back to the start of the row, then along it.
      await tester.dragFrom(rowAt, const Offset(3000, 0));
      await settle();
      for (var i = 0; i < 20 && tile.evaluate().isEmpty; i++) {
        await tester.dragFrom(rowAt, const Offset(-150, 0));
        await settle();
      }
      await tester.ensureVisible(tile);
      await settle();
      await tester.tap(tile);
      await settle();
    }

    await open('r');
    final before = {
      for (final s in preview().crowd!) s.keyId: (s.x, s.y, s.scale),
    };
    final textBefore = preview().textY;
    await pick(_lunch);
    expect(preview().pegs, hasLength(5));
    expect(preview().textY, greaterThan(textBefore));
    expect(ddayController.bgThemeForRoom('r'), _lunch);
    final seat = sprite('f1').y;
    await shot('lunch4');

    // Sideways the tray comes along; up and down there is only the seat.
    await tester.tapAt(at('f1'));
    await settle();
    final gap = tray('f1').center.dx - sprite('f1').x;
    final x = sprite('f1').x;
    await tester.dragFrom(at('f1'), const Offset(25, -60));
    await settle();
    expect(sprite('f1').x, greaterThan(x));
    expect(sprite('f1').y, closeTo(seat, .01));
    expect(tray('f1').center.dx - sprite('f1').x, closeTo(gap, .01));
    final saved = ddayController
        .crowdForRoom('r')
        .firstWhere((s) => s.uid == 'f1');
    expect(saved.y, seat.round());

    // A bigger person, a bigger tray, still on the table.
    final small = tray('f1').size.width;
    sprite('f1').onPinchStart!();
    sprite('f1').onPinch!(1.4);
    await settle();
    expect(tray('f1').size.width, greaterThan(small));
    expect(
      tray('f1').center.dy + tray('f1').size.height / 2,
      lessThan(preview().height),
    );
    await shot('lunch_big');
    sprite('f1').onPinchStart!();
    sprite('f1').onPinch!(1 / 1.4);
    await settle();

    await open('s');
    await pick(_lunch);
    expect(preview().pegs, hasLength(8));
    await shot('lunch7');

    // Opened again: the same seats.
    final sat = {for (final s in preview().crowd!) s.keyId: s.x.round()};
    await tester.pumpWidget(const SizedBox());
    await settle();
    await open('s');
    expect({for (final s in preview().crowd!) s.keyId: s.x.round()}, sat);

    // Seated in an earlier visit, then another background: the usual rows,
    // at their usual size.
    await pick('none');
    expect(preview().pegs, isEmpty);
    expect(preview().crowd!.first.scale, lessThan(.6));
    expect({for (final s in preview().crowd!) s.y.round()}, hasLength(2));

    // Same visit: exactly where they stood.
    await open('r');
    await pick('none');
    await pick('scene_picnic');
    final stood = {for (final s in preview().crowd!) s.keyId: (s.x, s.y)};
    final text = preview().textY;
    await pick(_lunch);
    expect(preview().pegs, hasLength(5));
    await pick('none');
    expect(preview().pegs, isEmpty);
    expect(preview().textY, text);
    for (final s in preview().crowd!) {
      expect(s.x, closeTo(stood[s.keyId]!.$1, 1));
      expect(s.y, closeTo(stood[s.keyId]!.$2, 1));
      expect(s.scale, closeTo(before[s.keyId]!.$3, .01));
    }

    // To the washing line and back.
    await pick(_lunch);
    await pick(TogetherBgTheme.clotheslineId);
    expect(preview().pegs, hasLength(4));
    expect({for (final s in preview().crowd!) s.rotation}, {180});
    await pick(_lunch);
    expect(preview().pegs, hasLength(5));
    expect({for (final s in preview().crowd!) s.rotation}, {0});
  });
}
