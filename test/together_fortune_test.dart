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
import 'package:quotation/data/together_fortune.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_props.dart';
import 'package:quotation/l10n/locale_controller.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_bg_picker.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _box = Size(301, 140.6);
const _fortune = TogetherBgTheme.fortuneId;

/// Set FORTUNE_SHOTS to a folder to look at the screens.
final _shots = Platform.environment['FORTUNE_SHOTS'];

List<TogetherPeg> _slips(List<String> uids) => TogetherProps.build(
  TogetherCrowdLayout.resolve(
    people: [
      for (final uid in uids)
        TogetherCrowdPerson(uid: uid, characterId: 'basic'),
    ],
    canvasW: _box.width,
    canvasH: _box.height,
    saved: const [],
    themeId: _fortune,
  ),
  themeId: _fortune,
  scaleOf: (p) => p.scale,
  box: _box,
  sprite: const Size(72, 96),
);

String _luck(TogetherPeg slip) =>
    RegExp(r'(\d)\.webp$').firstMatch(slip.asset)!.group(1)!;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => TogetherPeg.clock = DateTime.now);

  test('everyone draws for themselves, at the promised odds', () {
    for (final uid in ['a', 'b', 'kX92hQpTzLbW', '친구']) {
      final luck = TogetherFortune.luckOf(uid);
      expect([
        for (var i = 0; i < 4; i++) luck.where((l) => l == i).length,
      ], TogetherFortune.odds);
    }
    // Two people agree on some days and not on others, about as chance has it.
    final a = TogetherFortune.luckOf('a'), b = TogetherFortune.luckOf('b');
    final same = [
      for (var d = 0; d < a.length; d++)
        if (a[d] == b[d]) d,
    ];
    expect(same.length, inInclusiveRange(12, 48));
    // On any day a crowd gets about the odds too.
    final great = [
      for (var i = 0; i < 2000; i++)
        if (TogetherFortune.luckOf('user$i')[11] == 0) i,
    ];
    expect(great.length, inInclusiveRange(240, 360));
  });

  test('the draw never changes: friends may run another version', () {
    expect(TogetherFortune.luckOf('u1').take(20).join(), '22012202121101201221');
  });

  test('same luck on every phone and in every room, in its language', () {
    TogetherPeg.clock = () => DateTime(2026, 12, 24, 0, 0, 1);
    final here = _slips(['u1', 'u2', 'u3']);
    final there = _slips(['u9', 'u3', 'u1']);
    expect(_luck(there[2]), _luck(here[0]));
    expect(_luck(there[1]), _luck(here[2]));
    TogetherPeg.clock = () => DateTime(2026, 12, 24, 23, 59);
    final before = localeController.language;
    addTearDown(() => localeController.setLanguage(before));
    for (final lang in AppLanguage.values) {
      localeController.setLanguage(lang);
      final slip = _slips(['u1']).single;
      expect(slip.asset, contains('fortune_${lang.id}'));
      expect(_luck(slip), _luck(here[0]));
    }
  });

  test('the widgets can tell the day by themselves', () {
    TogetherPeg.clock = () => DateTime(2026, 12, 24);
    final slips = _slips([for (var i = 0; i < 10; i++) 'u$i']);
    final json = TogetherPegs.widgetJson(slips, _box);
    // 2026-12-24 is day 20811 since 1970.
    for (final (i, j) in json.indexed) {
      final of = j['of']! as List;
      final days = j['days']! as List;
      expect(of[days[20811 % days.length] as int], slips[i].asset);
    }
    expect(jsonEncode(json).length, lessThan(8000));
  });

  testWidgets('slips in the editor', (tester) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TogetherPeg.clock = () => DateTime(2026, 12, 24);
    SharedPreferences.setMockInitialValues({
      'decorate_coach_done_v1': true,
      'dday_items_v1': jsonEncode([
        for (final (id, n) in [('r', 3), ('s', 1)])
          {
            'id': id,
            'title': 'Room',
            'targetDate': '2026-12-01',
            'latestCheer': 'Lucky!',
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

    TogetherWidgetPreview preview() =>
        tester.widget(find.byType(TogetherWidgetPreview));

    for (final (room, people) in [('r', 4), ('s', 2)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            child: DdayWidgetDecorateScreen(
              key: ValueKey(room),
              roomId: room,
            ),
          ),
        ),
      );
      await settle();
      final tabs = find.descendant(
        of: find.byType(TogetherBgTabs),
        matching: find.byType(GestureDetector),
      );
      await tester.ensureVisible(tabs.last);
      await tester.tap(tabs.last);
      await settle();
      final tile = find.byKey(const ValueKey('bg-$_fortune'));
      final row = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> && key.value.startsWith('bg-');
      });
      final rowAt = Offset(195, tester.getCenter(row.first).dy);
      for (var i = 0; i < 30 && tile.evaluate().isEmpty; i++) {
        await tester.dragFrom(rowAt, const Offset(-150, 0));
        await settle();
      }
      await tester.ensureVisible(tile);
      await settle();
      await tester.tap(tile);
      await settle();
      expect(ddayController.bgThemeForRoom(room), _fortune);
      expect(preview().pegs, hasLength(people));
      if (_shots == null) continue;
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
        File(
          '$_shots/fortune$people.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}
