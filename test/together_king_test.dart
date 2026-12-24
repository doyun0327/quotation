import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_king.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_duty.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_props.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_bg_picker.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _king = TogetherBgTheme.kingId;
const _box = Size(301, 140.6);
const _sprite = Size(72, 96);

/// Set KING_SHOTS to a folder to look at the screens.
final _shots = Platform.environment['KING_SHOTS'];

List<TogetherSignText> _board(Map<String, String> everyone) =>
    TogetherSignLayout.build(
      themeId: _king,
      names: (left: '', right: ''),
      everyone: everyone,
      width: 301,
      height: 140.6,
      font: WidgetFont.basic,
    );

List<TogetherPlaced> _settle(
  List<TogetherPlaced> people, {
  Iterable<String>? everyone,
  String theme = _king,
}) => TogetherProps.settle(
  people,
  themeId: theme,
  scaleOf: (p) => p.scale,
  box: _box,
  sprite: _sprite,
  everyone: everyone,
);

List<TogetherPeg> _pegs(
  List<TogetherPlaced> people, {
  Iterable<String>? everyone,
  String theme = _king,
}) => TogetherProps.build(
  people,
  themeId: theme,
  scaleOf: (p) => p.scale,
  box: _box,
  sprite: _sprite,
  everyone: everyone,
);

List<TogetherPlaced> _room(
  int n, {
  List<TogetherCrowdSaved> saved = const [],
}) => TogetherCrowdLayout.resolve(
  people: [
    for (var i = 0; i < n; i++)
      TogetherCrowdPerson(uid: 'u$i', characterId: 'basic'),
  ],
  canvasW: _box.width,
  canvasH: _box.height,
  saved: saved,
  themeId: _king,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => TogetherPeg.clock = DateTime.now);

  test('one king a day, on the throne, crowned and named', () {
    for (var n = 1; n <= 10; n++) {
      final uids = [for (var i = 0; i < n; i++) 'u$i'];
      final home = _room(n);
      expect(home, hasLength(n));
      // All on the floor left of the steps.
      for (final p in home) {
        final middle = 4 + p.x + _sprite.width * p.scale / 2;
        expect(middle, inInclusiveRange(0, 215 * 3 / 1100 * 301));
        expect(p.scale, greaterThan(.6), reason: '$n people');
      }
      for (var d = 1; d <= 31; d++) {
        TogetherPeg.clock = () => DateTime(2026, 12, d, 9);
        final shown = _settle(home);
        final kings = shown.where((p) => TogetherPeg.today(p.days) == 1);
        final king = kings.single;
        expect(king.uid, TogetherPeg.today(TogetherKing.turns(uids)));
        expect(4 + king.x + 36, closeTo(294.5 * 3 / 1100 * 301, 1));
        for (final p in shown) {
          if (p.uid == king.uid) continue;
          final before = home.singleWhere((h) => h.uid == p.uid);
          expect((p.x, p.y, p.scale), (before.x, before.y, before.scale));
        }
        final crowned = _pegs(
          shown,
        ).where((p) => p.asset == TogetherKing.crown);
        expect(crowned.single.uid, king.uid);
        expect(
          _board({for (final u in uids) u: 'n$u'}).single.text,
          'n${king.uid}',
        );

        // What Android gets says the same for this day.
        final day = TogetherPeg.dayNumber();
        for (final (i, c) in TogetherCrowdLayout.widgetChars(shown).indexed) {
          final days = c['days']! as List;
          final place = (c['of']! as List)[days[day % days.length] as int];
          expect((place as Map)['x'], c['x']);
          expect(place['y'], c['y']);
          expect(place['s'], c['s']);
          expect(days[day % days.length], shown[i].uid == king.uid ? 1 : 0);
        }
      }
    }
  });

  test('friends agree on the king; other games draw other orders', () {
    expect(TogetherKing.turns(['c', 'a', 'b']).take(12).join(), 'cabcbacbabac');
    expect(
      TogetherKing.turns(['a', 'b', 'c']),
      isNot(TogetherDuty.turns(['a', 'b', 'c'])),
    );
  });

  test('blocking someone does not change whose day it is', () {
    const uids = ['u0', 'u1', 'u2'];
    final home = _room(3);
    for (var d = 1; d <= 31; d++) {
      TogetherPeg.clock = () => DateTime(2026, 12, d);
      final seen = [
        for (final p in home)
          if (p.uid != 'u1') p,
      ];
      final king = TogetherPeg.today(TogetherKing.turns(uids));
      final crowns = _pegs(
        _settle(seen, everyone: uids),
        everyone: uids,
      ).where((p) => p.asset == TogetherKing.crown);
      expect([for (final c in crowns) c.uid], [if (king != 'u1') king]);
      final duty = TogetherPeg.today(TogetherDuty.turns(uids));
      final brooms = _pegs(
        seen,
        everyone: uids,
        theme: TogetherBgTheme.dutyId,
      ).where((p) => p.asset == TogetherDuty.broom);
      expect([for (final b in brooms) b.uid], [if (duty != 'u1') duty]);
    }
  });

  test('someone new: everyone lines up again; else places are kept', () {
    final all = [
      for (final (i, p) in _room(3).indexed)
        (uid: p.uid, x: 10 + i, y: 5, rotation: 0, scale: 100),
    ];
    expect([for (final p in _room(3, saved: all)) p.x], [10, 11, 12]);
    final joined = _room(4, saved: all);
    expect([for (final p in joined) p.x], [for (final p in _room(4)) p.x]);
  });

  testWidgets('the king sits down in the editor', (tester) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TogetherPeg.clock = () => DateTime(2026, 12, 24);
    await tester.runAsync(() async {
      final loader = FontLoader('Galmuri')
        ..addFont(rootBundle.load('assets/fonts/Galmuri11.ttf'));
      await loader.load();
    });
    const names = ['토끼', '곰돌이', '꼬질꼬질한강아지'];
    SharedPreferences.setMockInitialValues({
      'decorate_coach_done_v1': true,
      'dday_items_v1': jsonEncode([
        {
          'id': 'r',
          'title': 'Room',
          'targetDate': '2026-12-01',
          'latestCheer': '오늘 커피 사기!',
          'friends': [
            for (final (i, name) in names.indexed)
              {'uid': 'f$i', 'characterId': 'basic', 'displayName': name},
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

    TogetherWidgetPreview preview() =>
        tester.widget(find.byType(TogetherWidgetPreview));

    Future<void> open() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        const MaterialApp(
          home: RepaintBoundary(child: DdayWidgetDecorateScreen(roomId: 'r')),
        ),
      );
      await settle();
    }

    await open();
    final tabs = find.descendant(
      of: find.byType(TogetherBgTabs),
      matching: find.byType(GestureDetector),
    );
    await tester.ensureVisible(tabs.last);
    await tester.tap(tabs.last);
    await settle();
    final tile = find.byKey(const ValueKey('bg-$_king'));
    final row = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('bg-');
    });
    final rowAt = Offset(195, tester.getCenter(row.first).dy);
    Future<void> showTile(double dx) async {
      for (var i = 0; i < 30 && tile.evaluate().isEmpty; i++) {
        await tester.dragFrom(rowAt, Offset(dx, 0));
        await settle();
      }
      await tester.ensureVisible(tile);
      await settle();
    }

    await showTile(-150);
    final textY = preview().textY;
    final textX = preview().textX;
    final spots = [for (final s in preview().crowd!) (s.x, s.scale)];
    await tester.tap(tile);
    await settle();
    expect(ddayController.bgThemeForRoom('r'), _king);
    expect(preview().textY, isNot(textY));
    // Another theme near it in the row; these two place the text themselves.
    final other = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> &&
          key.value.startsWith('bg-') &&
          key.value != 'bg-${TogetherBgTheme.dutyId}' &&
          key.value != 'bg-${TogetherBgTheme.kingId}';
    });
    await tester.ensureVisible(other.first);
    await settle();
    await tester.tap(other.first);
    await settle();
    expect(preview().textY, textY);
    expect(preview().textX, textX);
    expect([for (final s in preview().crowd!) (s.x, s.scale)], spots);
    expect(ddayController.bgThemeForRoom('r'), isNot(_king));
    expect(preview().signs.where((s) => s.days.isNotEmpty), isEmpty);
    await showTile(150);
    await tester.tap(tile);
    await settle();
    expect(ddayController.bgThemeForRoom('r'), _king);

    // Another day each time: one broom, and that person's name on the board.
    final seen = <String>{};
    for (var d = 20; d <= 27; d++) {
      TogetherPeg.clock = () => DateTime(2026, 12, d);
      await open();
      final crowns = preview().pegs.where((p) => p.asset == TogetherKing.crown);
      expect(preview().pegs, hasLength(4));
      expect(crowns, hasLength(1));
      final sitting = preview().crowd!.where(
        (s) => s.onPan == null && s.onPinch == null,
      );
      expect(sitting.single.keyId, crowns.single.uid);
      final uid = crowns.single.uid;
      final i = ['f0', 'f1', 'f2'].indexOf(uid);
      final board = preview().signs.single.text;
      if (i >= 0) expect(board, names[i]);
      if (i < 0) expect(names, isNot(contains(board)));
      seen.add(uid);
      if (_shots == null || seen.length > 4) continue;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await settle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/king$d.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    expect(seen, hasLength(4));
  });
}
