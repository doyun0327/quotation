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
import 'package:quotation/data/together_duty.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_bg_picker.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _duty = TogetherBgTheme.dutyId;

/// Set DUTY_SHOTS to a folder to look at the screens.
final _shots = Platform.environment['DUTY_SHOTS'];

List<TogetherSignText> _board(Map<String, String> everyone) =>
    TogetherSignLayout.build(
      themeId: _duty,
      names: (left: '', right: ''),
      everyone: everyone,
      width: 301,
      height: 140.6,
      font: WidgetFont.basic,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => TogetherPeg.clock = DateTime.now);

  test('fair turns, the same on every phone', () {
    for (var n = 1; n <= 10; n++) {
      for (var room = 0; room < 40; room++) {
        final uids = [for (var i = 0; i < n; i++) 'r$room-$i'];
        final turns = TogetherDuty.turns(uids);
        expect(TogetherDuty.turns(uids.reversed), turns);
        expect(
          {for (final uid in uids) turns.where((t) => t == uid).length},
          {turns.length ~/ n},
          reason: '$n people',
        );
        if (n < 3) continue;
        for (var d = 0; d < turns.length; d++) {
          expect(
            turns[d],
            isNot(turns[(d + 1) % turns.length]),
            reason: '$n people, room $room, day $d',
          );
        }
      }
    }
    expect(TogetherDuty.turns(const []), isEmpty);
    expect(
      TogetherDuty.turns(['a', 'b', 'c']).take(12).join(),
      'abcbacabcabc',
      reason: 'friends may run another version',
    );
  });

  test('the board names today\'s person; the widgets can count on', () {
    final people = {'a': 'Ann', 'b': 'Bo', 'c': '아주아주아주긴닉네임을가진친구'};
    final turns = TogetherDuty.turns(people.keys);
    for (var d = 1; d <= 31; d++) {
      TogetherPeg.clock = () => DateTime(2026, 12, d, 9);
      final sign = _board(people).single;
      final day = DateTime.utc(2026, 12, d).difference(DateTime.utc(1970));
      final uid = turns[day.inDays % turns.length];
      expect(sign.text, people[uid]);
      expect(sign.isEditable, isFalse);
      expect(sign.size.width, lessThan(640 / 1100 * 301));
      final json = TogetherSignLayout.widgetJson([sign], 301, 140.6).single;
      final days = json['days']! as List;
      final name = (json['of']! as List)[days[day.inDays % days.length] as int];
      expect((name as Map)['t'], people[uid]);
      expect(name['s'], json['s']);
    }
    expect(_board(const {}), isEmpty);
    expect(_board({'a': ''}).single.text, '');
  });

  testWidgets('broom and name go together in the editor', (tester) async {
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
    final tile = find.byKey(const ValueKey('bg-$_duty'));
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
    await tester.tap(tile);
    await settle();
    expect(ddayController.bgThemeForRoom('r'), _duty);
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
    expect(ddayController.bgThemeForRoom('r'), isNot(_duty));
    expect(preview().signs.where((s) => s.days.isNotEmpty), isEmpty);
    await showTile(150);
    await tester.tap(tile);
    await settle();
    expect(ddayController.bgThemeForRoom('r'), _duty);

    // Another day each time: one broom, and that person's name on the board.
    final seen = <String>{};
    for (var d = 20; d <= 27; d++) {
      TogetherPeg.clock = () => DateTime(2026, 12, d);
      await open();
      final brooms = preview().pegs.where((p) => p.asset == TogetherDuty.broom);
      expect(preview().pegs, hasLength(4));
      expect(brooms, hasLength(1));
      final uid = brooms.single.uid;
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
        File('$_shots/duty$d.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    expect(seen, hasLength(4));
  });
}
