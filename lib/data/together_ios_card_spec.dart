import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/together_bubble.dart';
import 'package:quotation/data/together_cheer_layout.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/together_sticker.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/widgets/film_look.dart';

/// Layout of one iPhone Together card as plain draw commands, drawn natively
/// by the widget extension (TogetherCardRenderer.swift).
///
/// Why: iOS turns the GPU off for apps in the background, and Flutter then
/// postpones every picture until the app is opened again. A friend's edit
/// arrives as a background push, so a Flutter-drawn card only updated after
/// the notification was tapped. Measuring text needs no GPU, so everything
/// is laid out here and the widget only draws it.
///
/// Mirrors [TogetherIosSnapshot]; keep the two in step.
abstract final class TogetherIosCardSpec {
  static const _galmuriAsset = 'assets/fonts/Galmuri11.ttf';

  /// Builds the spec and copies the images and fonts it needs into the app
  /// group. Returns the JSON, or null when a required file could not be
  /// copied (the caller then keeps the previous card).
  static Future<String?> build({
    required Size box,
    required double corner,
    required String label,
    required bool isPixel,
    required int textColor,
    required int textScale,
    required double textX,
    required double textY,
    required double textRotation,
    required WidgetFont textFont,
    required String bgAsset,
    required List<TogetherPlaced> placed,
    required double charW,
    required double charH,
    List<TogetherBubble> bubbles = const [],
    List<TogetherSignText> signs = const [],
    List<TogetherPeg> pegs = const [],
  }) async {
    final width = box.width;
    final height = box.height;
    final out = <String, Object?>{
      'v': 1,
      'w': width,
      'h': height,
      'pixel': isPixel,
    };

    // Background.
    final bgPath = bgAsset.trim();
    final film = FilmLook.isOn(bgPath);
    if (bgPath.isNotEmpty) {
      final isFile = !bgPath.startsWith('assets/');
      final file = await _sharedImage(bgPath);
      if (file == null) return null;
      out['bg'] = {'file': file, 'fit': isFile ? 'cover' : 'fill'};
    }

    // Cheer text: pre-wrapped lines, shrunk into the inner box (FittedBox).
    final radius = corner.clamp(0.0, 40.0);
    final inner = TogetherCheerLayout.innerSize(width, height, radius);
    final labelStyle = TogetherCheerLayout.style(
      isPixel: isPixel,
      textScale: textScale.toDouble(),
      font: textFont,
    );
    final text = label.trim().isEmpty ? ' ' : label;
    final measured = _measure(text, labelStyle, center: true);
    final fit = math.min(
      1.0,
      math.min(inner.width / measured.width, inner.height / measured.height),
    );
    final labelFamily = await _fontFor(
      textFont.asset ?? (isPixel ? _galmuriAsset : null),
    );
    out['label'] = {
      'text': text,
      'cx': (width - inner.width) / 2 + textX + inner.width / 2,
      'cy': (height - inner.height) / 2 - textY + inner.height / 2,
      'w': measured.width * fit,
      'h': measured.height * fit,
      'size': (labelStyle.fontSize ?? 22) * fit,
      'lineHeight': labelStyle.height ?? 1.2,
      'kern': (labelStyle.letterSpacing ?? 0) * fit,
      // Flutter fakes bold for w900 on a one-weight file; the system font
      // has a real Black weight.
      'weight': (labelStyle.fontWeight ?? FontWeight.w400).value,
      'font': labelFamily,
      'color': textColor,
      'rot': textRotation,
    };

    // Characters: left = 4 + x, bottom = y, contained and rotated.
    final chars = <Map<String, Object?>>[];
    for (final slot in placed) {
      final file = await _sharedImage(
        AppCharacter.byId(slot.characterId).assetPath,
        film: film,
      );
      if (file == null) continue;
      Map<String, Object?> at(TogetherPlaced place) => {
        'x': 4 + place.x,
        'y': height - place.y - charH * place.scale,
        'w': charW * place.scale,
        'h': charH * place.scale,
        'rot': place.rotation,
        'sharp': isPixel && place.rotation % 90 == 0,
      };
      chars.add({
        'file': file,
        ...at(slot),
        // The widget picks today's place itself.
        if (slot.days.isNotEmpty) ...{
          'of': [for (final place in slot.places) at(place)],
          'days': slot.days,
        },
      });
    }
    out['chars'] = chars;

    // Names on a contract's signature lines, same fields as the label.
    if (signs.isNotEmpty) {
      out['signs'] = [
        for (final sign in signs)
          {
            'text': sign.text,
            'cx': sign.center.dx,
            'cy': sign.center.dy,
            'w': sign.size.width,
            'h': sign.size.height,
            'size': sign.fontSize,
            'lineHeight': TogetherSignLayout.lineHeight,
            'weight': 400,
            'font': await _fontFor(sign.fontAsset(textFont)),
            if (sign.isDate) 'date': true,
            if (sign.days.isNotEmpty) ...{
              'of': [
                for (final name in sign.daily)
                  {
                    'text': name.text,
                    'w': name.size.width,
                    'h': name.size.height,
                    'size': name.fontSize,
                  },
              ],
              'days': sign.days,
            },
            'color': sign.color.toARGB32(),
          },
      ];
    }

    // Stickers: pictures drawn as is in their box, turned around the center.
    final stickers = <Map<String, Object?>>[];
    // The film photo's light leak and grain lie over the characters. Sent as
    // the lowest sticker: that layer lets taps through to the characters.
    if (film) {
      final file = await _sharedImage(FilmLook.overlay);
      if (file != null) {
        stickers.add({
          'file': file,
          'x': 0,
          'y': 0,
          'w': width,
          'h': height,
          'rot': 0,
        });
      }
    }
    // Clothes pegs, under anything the user placed.
    for (final peg in pegs) {
      final file = await _sharedImage(peg.asset);
      if (file == null) continue;
      // The widget changes these by itself at midnight.
      final files = {
        for (final asset in peg.daily.toSet())
          asset: await _sharedImage(asset) ?? file,
      };
      stickers.add({
        'file': file,
        'x': peg.center.dx - peg.size.width / 2,
        'y': peg.center.dy - peg.size.height / 2,
        'w': peg.size.width,
        'h': peg.size.height,
        'rot': peg.rotation,
        if (files.isNotEmpty) ...peg.dailyJson(files),
      });
    }
    for (final bubble in bubbles) {
      final style = TogetherSticker.styleFor(bubble.sticker);
      if (style == null) continue;
      final file = await _sharedImage(style.asset);
      if (file == null) continue;
      final box = TogetherSticker.size(style, scale: bubble.scale);
      final topLeft = TogetherBubbleLayout.topLeft(bubble, box, width, height);
      stickers.add({
        'file': file,
        'x': topLeft.dx,
        'y': topLeft.dy,
        'w': box.width,
        'h': box.height,
        'rot': bubble.rotation,
      });
    }
    if (stickers.isNotEmpty) out['stickers'] = stickers;
    final words = [for (final b in bubbles) if (!b.isSticker) b];

    // Speech bubbles: drawn at their natural size, then stretched to [w]x[h].
    if (words.isNotEmpty) {
      final bubbleFamily = await _fontFor(textFont.asset ?? _galmuriAsset);
      final list = <Map<String, Object?>>[];
      for (final bubble in words) {
        final natural = TogetherBubbleLayout.size(
          bubble.text,
          isPixel: isPixel,
          font: textFont,
        );
        final target = TogetherBubbleLayout.size(
          bubble.text,
          isPixel: isPixel,
          font: textFont,
          scale: bubble.scale,
        );
        final topLeft =
            TogetherBubbleLayout.topLeft(bubble, target, width, height);
        list.add({
          'text': bubble.text.isEmpty ? ' ' : bubble.text,
          'x': topLeft.dx,
          'y': topLeft.dy,
          'w': target.width,
          'h': target.height,
          'nw': natural.width,
          'nh': natural.height,
          'rot': bubble.rotation,
          'tail': bubble.tail == TogetherBubbleTail.left ? 'left' : 'right',
          'color': bubble.textColorOn(textColor).toARGB32(),
        });
      }
      out['bubbles'] = {
        'font': bubbleFamily,
        'size': TogetherBubbleLayout.fontSize,
        'lineHeight': TogetherBubbleLayout.lineHeight,
        'padX': TogetherBubbleLayout.padX,
        'padY': TogetherBubbleLayout.padY,
        'tailW': TogetherBubbleLayout.tailW,
        'tailH': TogetherBubbleLayout.tailH,
        'tailInset': TogetherBubbleLayout.tailInset,
        'border': TogetherBubbleLayout.border,
        'fill': TogetherBubbleLayout.fill.toARGB32(),
        'ink': TogetherBubbleLayout.ink.toARGB32(),
        'items': list,
      };
    }
    return jsonEncode(out);
  }

  static Size _measure(String text, TextStyle style, {bool center = false}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: center ? TextAlign.center : TextAlign.left,
      textScaler: TextScaler.noScaling,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return Size(math.max(size.width, 1), math.max(size.height, 1));
  }

  /// App-group file for a font asset, or null for the system font.
  static Future<String?> _fontFor(String? asset) async {
    if (asset == null) return null;
    return _shared(asset, 'ttf');
  }

  static Future<String?> _sharedImage(String path, {bool film = false}) =>
      _shared(path, 'png', film: film);

  static Future<Uint8List> _asPng(Uint8List bytes, {bool film = false}) async {
    final codec = await ui.instantiateImageCodec(bytes);
    var image = (await codec.getNextFrame()).image;
    if (film) {
      final plain = image;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawImage(
        plain,
        Offset.zero,
        ui.Paint()..colorFilter = FilmLook.filter,
      );
      final picture = recorder.endRecording();
      image = await picture.toImage(plain.width, plain.height);
      picture.dispose();
      plain.dispose();
    }
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
      codec.dispose();
    }
  }

  /// Copies [path] (a Flutter asset or a local file) into the app group once
  /// and returns the copy's absolute path. Files are keyed by their path and
  /// modification time, so a replaced album photo is copied again.
  /// [film]: a character faded for the film-camera background, kept as its
  /// own copy.
  static Future<String?> _shared(
    String path,
    String ext, {
    bool film = false,
  }) async {
    try {
      final isAsset = path.startsWith('assets/');
      var id = path;
      Uint8List? assetBytes;
      if (!isAsset) {
        final file = File(path);
        if (!file.existsSync()) return null;
        id = '$path|${file.lastModifiedSync().millisecondsSinceEpoch}';
      } else {
        // An app update can change a bundled picture under the same name:
        // key it by its contents too, or the widget keeps the old copy.
        assetBytes = (await rootBundle.load(path)).buffer.asUint8List();
        var sum = 0;
        for (var i = 0; i < assetBytes.length; i += 97) {
          sum = (sum * 31 + assetBytes[i]) & 0x3fffffff;
        }
        id = '$path|${assetBytes.length}|$sum';
      }
      if (film) id = '$id|film';
      final key =
          'tcs_${base64Url.encode(utf8.encode(id)).replaceAll('=', '')}';
      // Long keys are fine for files but not for the UserDefaults index.
      final shortKey = key.length > 120 ? key.substring(key.length - 120) : key;
      final existing = await HomeWidget.getWidgetData<String>(shortKey) ?? '';
      if (existing.isNotEmpty && File(existing).existsSync()) return existing;
      var bytes = assetBytes ?? await File(path).readAsBytes();
      // Backgrounds ship as WebP to keep the app small; the widget extension
      // is still handed the PNG it has always drawn.
      if (film || path.endsWith('.webp')) {
        bytes = await _asPng(bytes, film: film);
      }
      return await HomeWidget.saveFile(shortKey, bytes, extension: ext);
    } catch (_) {
      return null;
    }
  }
}
