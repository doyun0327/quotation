import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/l10n/locale_controller.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<TogetherSignText> signsFor(
  String theme, {
  String left = '지은',
  String right = '민준',
  double width = 301,
}) => TogetherSignLayout.build(
  themeId: theme,
  names: (left: left, right: right),
  width: width,
  height: width * 514 / 1100,
  font: WidgetFont.basic,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the new backgrounds are free and their pictures exist', () {
    final added = TogetherBgTheme.all.where(
      (t) => t.id.startsWith('scene_') || t.id.startsWith('contract_'),
    );
    expect(added.length, 21);
    for (final theme in added) {
      expect(TogetherBgTheme.requiresPremium(theme), isFalse, reason: theme.id);
      for (final language in AppLanguage.values) {
        localeController.setLanguage(language);
        expect(File(theme.assetPath).existsSync(), isTrue,
            reason: theme.assetPath);
      }
    }
    expect(
      TogetherBgTheme.byId(TogetherBgTheme.marriageId).assetPath,
      endsWith('widget_marriage_ja.webp'),
    );
    localeController.setLanguage(AppLanguage.korean);
  });

  test('one side changes alone, and emptying it clears it', () {
    var signs = TogetherSigns.none
        .withName(onLeft: true, name: ' 신랑  곰돌이 ', by: 'a')
        .withName(onLeft: false, name: '신부', by: 'b');
    expect((signs.left, signs.right), ('신랑 곰돌이', '신부'));
    signs = signs.withName(onLeft: true, name: '  ', by: 'a');
    expect((signs.left, signs.leftBy, signs.right), ('', '', '신부'));
    // Cleared sides are still written, or a merge keeps the old name.
    expect(signs.toJson()['l'], '');
    expect(TogetherSigns.fromJson(signs.toJson()), signs);
    expect(TogetherSigns.clean('가나다라마바사아자차').length, 8);
    expect(TogetherSigns.fromJson(TogetherSigns.withoutAuthor(signs.toJson(), 'b')).isEmpty, isTrue);
  });

  test('names are saved per room and survive other edits', () async {
    final controller = DdayController();
    await controller.load();
    final signs = TogetherSigns.none.withName(onLeft: true, name: '곰', by: 'a');
    await controller.setDuoOffsets(roomId: 'r', signs: signs);
    await controller.setDuoOffsets(roomId: 'r', textX: 5);
    expect(controller.signsForRoom('r'), signs);
    final again = DdayController();
    await again.load();
    expect(again.signsForRoom('r'), signs);
  });

  test('the film background shows the given day, inside the photo', () {
    final date = TogetherSignLayout.build(
      themeId: TogetherBgTheme.filmId,
      names: (left: '지은', right: '민준'),
      width: 301,
      height: 140.6,
      font: WidgetFont.basic,
      today: DateTime(2027, 1, 5),
    );
    expect(date.map((s) => s.text).toSet(), {"'27 01 05"});
    expect(date.every((s) => s.isDate), isTrue);
    expect(date.last.center.dx + date.last.size.width / 2, lessThan(290));
    expect(TogetherSignLayout.widgetJson(date, 301, 140.6).first['date'], true);
  });

  test('only backgrounds with something at the bottom lift characters', () {
    double clear(String id) => TogetherSignLayout.clearHeight(id, 140);
    expect(clear('scene_wanted'), 0);
    expect(clear(TogetherBgTheme.filmId), greaterThan(0));
    expect(
      clear(TogetherBgTheme.ticketId),
      greaterThan(clear(TogetherBgTheme.filmId)),
    );
  });

  test('names fit their lines; other backgrounds have none', () {
    expect(signsFor('scene_wanted'), isEmpty);
    for (final id in [
      TogetherBgTheme.marriageId,
      TogetherBgTheme.friendsId,
      TogetherBgTheme.ticketId,
    ]) {
      for (final width in [301.0, 380.0]) {
        final signs = signsFor(id, left: '가나다라마바사아자차카타파하', width: width);
        expect(signs.length, 2);
        for (final s in signs) {
          expect(s.center.dx - s.size.width / 2, greaterThan(s.hitBox.left));
          expect(s.center.dx + s.size.width / 2, lessThan(s.hitBox.right));
        }
        expect(signs[0].hitBox.overlaps(signs[1].hitBox), isFalse);
      }
      expect(signsFor(id, right: '').length, 1);
    }
  });

  testWidgets('a tap edits its own side, a drag still moves the character', (
    tester,
  ) async {
    final taps = <bool>[];
    var moved = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: TogetherWidgetPreview(
            width: 301,
            height: 141,
            charW: 72,
            charH: 96,
            label: '',
            me: AppCharacter.byId('basic'),
            friend: null,
            meX: 0,
            meY: 0,
            friendX: 0,
            friendY: 0,
            isPixel: true,
            crowd: [
              TogetherPreviewSprite(
                keyId: 'a',
                assetPath: AppCharacter.byId('basic').assetPath,
                x: 50,
                y: 0,
                scale: 1,
                onSelect: () {},
                onPan: (dx, dy) => moved += dx,
              ),
            ],
            signs: signsFor(TogetherBgTheme.marriageId),
            onSignTap: taps.add,
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(85, 125));
    await tester.tapAt(const Offset(225, 125));
    expect(taps, [true, false]);
    await tester.dragFrom(const Offset(85, 125), const Offset(40, 0));
    expect(moved, greaterThan(0));
    expect(taps.length, 2);
  });
}
