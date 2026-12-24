import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/ios_fake_wallpaper.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_duty.dart';
import 'package:quotation/data/together_fortune.dart';
import 'package:quotation/data/together_gym.dart';
import 'package:quotation/data/together_king.dart';
import 'package:quotation/data/together_lunch.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/theme/quote_backgrounds.dart';
import 'package:quotation/widgets/film_look.dart';
import 'package:quotation/widgets/polaroid_frame.dart';

void main() {
  testWidgets('every background the app names is bundled and opens', (
    tester,
  ) async {
    final paths = {
      for (final t in TogetherBgTheme.all)
        if (!t.isNone) t.assetPath,
      for (final name in ['chat', 'marriage', 'friends', 'duty', 'king'])
        for (final lang in ['ko', 'en', 'ja'])
          'assets/images/widgetbackground/widget_${name}_$lang.webp',
      ...QuoteBackgrounds.clean,
      for (final p in ['black', 'green', 'pink', 'yellow', 'ivory'])
        QuoteBackgrounds.displayAsset(QuoteBackgrounds.defaultAsset, p),
      IosFakeWallpaper.blankHomeAsset,
      FilmLook.overlay,
      TogetherLunch.table,
    };
    await tester.runAsync(() async {
      for (final color in TogetherPegs.colors) {
        await rootBundle.load(TogetherPegs.assetFor(color));
      }
      for (var i = 0; i < TogetherGym.gear; i++) {
        await rootBundle.load(TogetherGym.gearAsset(i));
      }
      for (var i = 0; i < TogetherFortune.odds.length; i++) {
        for (final lang in ['ko', 'en', 'ja']) {
          await rootBundle.load(TogetherFortune.slipAsset(i, lang));
        }
      }
      await rootBundle.load(TogetherKing.crown);
      await rootBundle.load(TogetherKing.noCrown);
      await rootBundle.load(TogetherDuty.broom);
      for (var i = 0; i < TogetherDuty.snacks; i++) {
        await rootBundle.load(TogetherDuty.snackAsset(i));
      }
      for (var i = 0; i < TogetherLunch.trays; i++) {
        await rootBundle.load(TogetherLunch.trayAsset(i));
      }
      for (final path in paths) {
        final data = await rootBundle.load(path);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        expect(image.width, greaterThan(500), reason: path);
        // What the iPhone widget is handed.
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        expect(png!.getUint32(0), 0x89504E47, reason: path);
        image.dispose();
      }
    });
    final heavy = Directory(
      'assets/images/widgetbackground',
    ).listSync().where((f) => f.path.endsWith('.png'));
    expect(heavy, isEmpty, reason: 'pack it with tool/widget_bg/to_webp.py');
    expect(
      PolaroidFrame.isFramed(TogetherBgTheme.byId('pastel_11').assetPath),
      isTrue,
    );
  });
}
