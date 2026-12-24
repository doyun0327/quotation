import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/widgets/film_look.dart';
import 'package:quotation/widgets/together_widget_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('only the film background develops the characters', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var moved = 0.0;
    Future<void> show(String themeId) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TogetherWidgetPreview(
            width: 301,
            height: 140.6,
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
            bgColor: 0,
            cornerRadius: 28,
            bgAssetPath: TogetherBgTheme.byId(themeId).assetPath,
            crowd: [
              TogetherPreviewSprite(
                keyId: 'a',
                assetPath: AppCharacter.byId('basic').assetPath,
                x: 100,
                y: 14,
                scale: 1,
                onPan: (dx, dy) => moved += dx,
              ),
            ],
          ),
        ),
      ),
    );
    final overlay = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == FilmLook.overlay,
    );

    await show(TogetherBgTheme.filmId);
    expect(overlay, findsOneWidget);
    expect(find.byType(ColorFiltered), findsOneWidget);
    // The film lies on top but must not catch the finger.
    final card = tester.getTopLeft(find.byType(TogetherWidgetPreview));
    await tester.dragFrom(card + const Offset(140, 85), const Offset(40, 0));
    expect(moved, greaterThan(0));

    await show('scene_picnic');
    expect(overlay, findsNothing);
    expect(find.byType(ColorFiltered), findsNothing);
  });
}
