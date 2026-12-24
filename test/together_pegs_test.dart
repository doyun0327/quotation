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
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _box = Size(301, 140.6);
const _sprite = Size(72, 96);
const _line = TogetherBgTheme.clotheslineId;

/// Set PEG_SHOTS to a folder to look at the screens.
final _shots = Platform.environment['PEG_SHOTS'];

List<TogetherPlaced> _people(int n) => TogetherCrowdLayout.place(
  people: [
    for (var i = 0; i < n; i++)
      TogetherCrowdPerson(uid: 'u$i', characterId: 'basic'),
  ],
  canvasW: _box.width,
  canvasH: _box.height,
);

List<TogetherPeg> _pegs(List<TogetherPlaced> people, {String on = _line}) =>
    TogetherPegs.build(
      people,
      themeId: on,
      scaleOf: (p) => p.scale,
      box: _box,
      sprite: _sprite,
    );

void main() {
  test('one to ten people hang in one row, between the laundry', () {
    for (var n = 1; n <= 10; n++) {
      final hung = TogetherPegs.hangAll(
        _people(n),
        scaleOf: (p) => p.scale,
        box: _box,
        sprite: _sprite,
      );
      final pegs = _pegs(hung);
      expect(pegs, hasLength(n));
      for (final peg in pegs) {
        expect(peg.center.dx, inInclusiveRange(79, 262), reason: '$n people');
        expect(
          peg.center.dy,
          TogetherPegs.lineY(peg.center.dx, _box.width, _box.height),
        );
      }
      // Neighbours never cover each other's pegs.
      for (var i = 1; i < n; i++) {
        expect(
          pegs[i].center.dx - pegs[i - 1].center.dx,
          greaterThan(pegs[i].size.width),
          reason: '$n people',
        );
      }
    }
  });

  test('pegs only upside down, at the line, on this background', () {
    final hung = TogetherPegs.hangAll(
      _people(2),
      scaleOf: (p) => p.scale,
      box: _box,
      sprite: _sprite,
    );
    expect(_pegs(hung, on: 'scene_picnic'), isEmpty);
    expect(_pegs(_people(2)), isEmpty);
    final one = hung.first;
    expect(_pegs([one.copyWith(rotation: 90)]), isEmpty);
    expect(_pegs([one.copyWith(y: one.y - 30)]), isEmpty);
    // Saved in whole dp, or a character with other margins: caught again.
    final near = TogetherPegs.settle(
      [one.copyWith(y: one.y - 6)],
      themeId: _line,
      scaleOf: (p) => p.scale,
      box: _box,
      sprite: _sprite,
    );
    expect(near.single.y, closeTo(one.y, .01));
    // A person's color does not depend on who is drawn first.
    String color(List<TogetherPeg> pegs) =>
        pegs.firstWhere((p) => p.uid == 'u0').asset;
    expect(color(_pegs(hung)), color(_pegs(hung.reversed.toList())));
  });

  test('Android gets each pair as a sticker measured from the center', () {
    const peg = TogetherPeg(
      uid: 'a',
      asset: 'x.webp',
      center: Offset(100, 30),
      size: Size(10, 7),
    );
    expect(TogetherPegs.widgetJson([peg], const Size(300, 140)), [
      {
        'k': 'x.webp',
        'kw': 10.0,
        'kh': 7.0,
        'x': -50.0,
        'y': 40.0,
        'r': 0,
        's': 100,
      },
    ]);
  });

  testWidgets('hang, pull down, turn over again, change background', (
    tester,
  ) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    SharedPreferences.setMockInitialValues({
      'decorate_coach_done_v1': true,
      'dday_items_v1': jsonEncode([
        {
          'id': 'r',
          'title': 'Room',
          'targetDate': '2026-12-01',
          'friends': [
            for (final uid in ['a', 'b', 'c'])
              {'uid': uid, 'characterId': 'basic'},
          ],
        },
      ]),
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await ddayController.load();
    await tester.pumpWidget(
      const MaterialApp(
        home: RepaintBoundary(child: DdayWidgetDecorateScreen(roomId: 'r')),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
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
    Set<String> pegged() => {for (final p in preview().pegs) p.uid};
    // The middle of the drawn character, on the screen.
    Offset at(String uid) {
      final p = preview();
      final s = sprite(uid);
      return tester.getTopLeft(find.byType(TogetherWidgetPreview)) +
          Offset(
            4 + s.x + p.charW * s.scale / 2,
            p.height - s.y - p.charH * s.scale / 2,
          );
    }

    late final Offset rowAt;
    Future<void> pick(String id) async {
      final tile = find.byKey(ValueKey('bg-$id'));
      for (var i = 0; i < 20 && tile.evaluate().isEmpty; i++) {
        await tester.dragFrom(rowAt, const Offset(-150, 0));
        await settle();
      }
      await tester.ensureVisible(tile);
      await settle();
      await tester.tap(tile);
      await settle();
    }

    await settle();
    rowAt = tester.getCenter(find.byKey(const ValueKey('bg-none')));
    final before = {for (final s in preview().crowd!) s.keyId: (s.x, s.y)};
    expect(pegged(), isEmpty);

    await pick(_line);
    expect(pegged(), {'local', 'a', 'b', 'c'});
    expect(ddayController.bgThemeForRoom('r'), _line);
    expect(
      ddayController.crowdForRoom('r').map((s) => s.rotation),
      everyElement(180),
    );
    await shot('hung');

    // Pinched bigger, they grow downward from the line.
    await tester.tapAt(at('b'));
    await settle();
    sprite('b').onPinchStart!();
    sprite('b').onPinch!(1.4);
    await settle();
    expect(sprite('b').scale, greaterThan(1));
    expect(pegged(), contains('b'));
    await shot('bigger');
    sprite('b').onPinchStart!();
    sprite('b').onPinch!(1 / 1.4);
    await settle();
    expect(pegged(), contains('b'));

    // A little pull does not tear them off; a real one does, onto their feet.
    await tester.tapAt(at('a'));
    await settle();
    final hungY = sprite('a').y;
    await tester.dragFrom(at('a'), const Offset(0, 26));
    await settle();
    expect(pegged(), contains('a'));
    expect(sprite('a').y, closeTo(hungY, .01));
    await tester.dragFrom(at('a'), const Offset(0, 80));
    await settle();
    expect(pegged(), {'local', 'b', 'c'});
    expect(sprite('a').rotation, 0);
    await shot('pulled');

    // Four taps turn them over: back up on the line.
    for (var i = 0; i < 4; i++) {
      expect(pegged(), isNot(contains('a')));
      await tester.tapAt(at('a'));
      await settle();
    }
    expect(pegged(), contains('a'));
    expect(sprite('a').y, closeTo(hungY, 6));

    // Pulled down again, then just lifted to the line: it catches them.
    await tester.dragFrom(at('a'), const Offset(0, 80));
    await settle();
    expect(sprite('a').rotation, 0);
    await tester.dragFrom(at('a'), const Offset(30, 0));
    await settle();
    expect(sprite('a').rotation, 0, reason: 'sideways on the floor');
    await tester.dragFrom(at('a'), const Offset(0, -110));
    await settle();
    expect(pegged(), contains('a'));
    expect(sprite('a').rotation, 180);
    expect(sprite('a').y, closeTo(hungY, 6));

    // Over the blanket and over the towel too.
    for (final (name, dx) in [('blanket', -400.0), ('towel', 400.0)]) {
      await tester.dragFrom(at('a'), Offset(dx, 0));
      await settle();
      expect(pegged(), contains('a'), reason: name);
      await shot(name);
      await tester.dragFrom(at('a'), const Offset(0, 80));
      await settle();
      expect(sprite('a').rotation, 0, reason: name);
      await tester.dragFrom(at('a'), const Offset(0, -110));
      await settle();
      expect(pegged(), contains('a'), reason: name);
    }

    // Big enough to reach the line from the floor: sideways does not flip.
    await tester.dragFrom(at('a'), const Offset(-120, 80));
    await settle();
    expect(sprite('a').rotation, 0);
    sprite('a').onPinchStart!();
    sprite('a').onPinch!(1.6);
    await settle();
    await tester.dragFrom(at('a'), const Offset(-20, 0));
    await settle();
    expect(sprite('a').rotation, 0);
    sprite('a').onPinchStart!();
    sprite('a').onPinch!(1 / 1.6);
    await settle();
    await tester.dragFrom(at('a'), const Offset(0, -110));
    await settle();
    expect(pegged(), contains('a'));

    // Everyone back where they stood.
    await tester.drag(
      find.byKey(const ValueKey('bg-$_line')),
      const Offset(3000, 0),
    );
    await settle();
    await pick('none');
    expect(pegged(), isEmpty);
    for (final s in preview().crowd!) {
      expect(s.rotation, 0);
      expect(s.x, closeTo(before[s.keyId]!.$1, 1));
      expect(s.y, closeTo(before[s.keyId]!.$2, 1));
    }
  });
}
