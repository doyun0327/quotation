import 'dart:convert';

// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/screens/dday_widget_decorate_screen.dart';
import 'package:quotation/widgets/together_bg_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('every background is in exactly one tab, free ones first', () {
    final pastel = TogetherBgTheme.inTab(TogetherBgTab.pastel);
    final theme = TogetherBgTheme.inTab(TogetherBgTab.theme);
    expect(pastel.first.isNone && theme.first.isNone, isTrue);
    expect({
      ...pastel.map((t) => t.id),
      ...theme.map((t) => t.id),
    }, TogetherBgTheme.all.map((t) => t.id).toSet());
    expect(pastel.length + theme.length, TogetherBgTheme.all.length + 1);
    expect(theme.any(TogetherBgTheme.requiresPremium), isFalse);
    final paidFrom = pastel.indexWhere(TogetherBgTheme.requiresPremium);
    expect(
      pastel.skip(paidFrom).every(TogetherBgTheme.requiresPremium),
      isTrue,
    );
  });

  testWidgets('the tabs switch the row and a tap changes the background', (
    tester,
  ) async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    SharedPreferences.setMockInitialValues({
      'decorate_coach_done_v1': true,
      'dday_items_v1': jsonEncode([
        {'id': 'r', 'title': 'Room', 'targetDate': '2026-12-01'},
      ]),
    });
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await ddayController.load();
    await tester.pumpWidget(
      const MaterialApp(home: DdayWidgetDecorateScreen(roomId: 'r')),
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    String picked() => ddayController.bgThemeForRoom('r');

    final tabs = find.descendant(
      of: find.byType(TogetherBgTabs),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(tabs.last);
    await settle();
    await tester.tap(find.byKey(const ValueKey('bg-scene_fishbowl')));
    await settle();
    expect(picked(), 'scene_fishbowl');

    await tester.tap(tabs.first);
    await settle();
    expect(find.byKey(const ValueKey('bg-scene_fishbowl')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('bg-pastel_11')));
    await settle();
    expect(picked(), 'pastel_11');
  });
}
