import 'package:flutter/material.dart';
import 'package:quotation/data/together_sticker.dart';
import 'package:quotation/data/widget_fonts.dart';

/// Which bottom corner the speech-bubble tail points out of.
enum TogetherBubbleTail {
  left,
  right;

  static TogetherBubbleTail byId(Object? id) =>
      id == 'right' || id == 'r' ? right : left;
}

/// One speech bubble placed on the Together widget.
///
/// [x]/[y] are the bubble's center offset from the card center in dp, with
/// y pointing up — the same convention as the cheer text.
@immutable
class TogetherBubble {
  const TogetherBubble({
    required this.id,
    required this.text,
    this.x = 0,
    this.y = 0,
    this.tail = TogetherBubbleTail.left,
    this.rotation = 0,
    this.scale = 100,
    this.authorUid = '',
    this.color = 0,
    this.sticker = '',
  });

  /// Speech bubbles with words; stickers have their own limit.
  static const maxCount = 5;
  static const maxStickers = 10;
  static const maxLength = 16;
  static const scaleMin = 50;
  static const scaleMax = 200;
  static const scaleStep = 10;

  final String id;
  final String text;
  final double x;
  final double y;
  final TogetherBubbleTail tail;

  /// Clockwise degrees around the bubble center, 0–359.
  final int rotation;

  /// Percent of the normal bubble, [scaleMin]–[scaleMax].
  final int scale;

  /// Who wrote the words, so reports and blocks reach the right person.
  final String authorUid;

  /// This bubble's text color (ARGB). 0 = follow the room text color.
  final int color;

  /// [TogetherSticker] id: a picture instead of words. Empty = speech bubble.
  final String sticker;

  bool get isSticker => sticker.isNotEmpty;

  /// Text color to draw with. A bubble without its own color follows the
  /// room text color, unless that would vanish on the white bubble.
  Color textColorOn(int roomTextColor) {
    if (color != 0) return Color(color);
    final room = Color(roomTextColor);
    if (roomTextColor == 0 || room.a < 0.5 || room.computeLuminance() > 0.75) {
      return TogetherBubbleLayout.ink;
    }
    return room;
  }

  TogetherBubble copyWith({
    String? text,
    double? x,
    double? y,
    TogetherBubbleTail? tail,
    int? rotation,
    int? scale,
    String? authorUid,
    int? color,
  }) {
    return TogetherBubble(
      sticker: sticker,
      id: id,
      text: text ?? this.text,
      x: x ?? this.x,
      y: y ?? this.y,
      tail: tail ?? this.tail,
      rotation: rotation == null ? this.rotation : normDegrees(rotation),
      scale: scale == null ? this.scale : clampScale(scale),
      authorUid: authorUid ?? this.authorUid,
      color: color ?? this.color,
    );
  }

  static int clampScale(int value) => value.clamp(scaleMin, scaleMax);

  static int normDegrees(int value) {
    final n = value % 360;
    return n < 0 ? n + 360 : n;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'x': x.round(),
        'y': y.round(),
        'tail': tail.name,
        if (rotation != 0) 'rotation': rotation,
        if (scale != 100) 'scale': scale,
        if (authorUid.isNotEmpty) 'by': authorUid,
        if (color != 0) 'color': color,
        if (sticker.isNotEmpty) 'sticker': sticker,
      };

  /// [raw] without broken UTF-16: half an emoji (a lone surrogate) from an
  /// older app that cut text by units, or from another device. Text layout
  /// throws on it ("string is not well-formed UTF-16"), which crashed the
  /// bubble measuring in [size].
  static String wellFormed(String raw) {
    bool high(int u) => u >= 0xD800 && u <= 0xDBFF;
    bool low(int u) => u >= 0xDC00 && u <= 0xDFFF;
    final units = raw.codeUnits;
    final out = <int>[];
    var broken = false;
    for (var i = 0; i < units.length; i++) {
      final u = units[i];
      if (high(u) && i + 1 < units.length && low(units[i + 1])) {
        out
          ..add(u)
          ..add(units[i + 1]);
        i++;
      } else if (high(u) || low(u)) {
        broken = true;
      } else {
        out.add(u);
      }
    }
    return broken ? String.fromCharCodes(out) : raw;
  }

  /// Single line, capped — the home widget draws it without wrapping.
  static String clean(String raw) {
    final line = wellFormed(raw).replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    // Counted in letters as the field counts them (an emoji is one), not
    // UTF-16 units: cutting by units split emoji in half (shown as �).
    final letters = line.characters;
    return letters.length <= maxLength ? line : letters.take(maxLength).toString();
  }

  /// [ax]/[ay] map another phone's canvas dp onto this one. [fallbackAuthor]
  /// covers bubbles saved before each one recorded its writer.
  static List<TogetherBubble> listFromJson(
    Object? raw, {
    int Function(int)? ax,
    int Function(int)? ay,
    String fallbackAuthor = '',
  }) {
    if (raw is! List) return const [];
    final out = <TogetherBubble>[];
    var words = 0;
    var stickers = 0;
    for (final entry in raw) {
      if (entry is! Map) continue;
      final id = entry['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final rawSticker = entry['sticker']?.toString() ?? '';
      // A sticker this app does not know is skipped, never drawn as words.
      if (rawSticker.isNotEmpty && TogetherSticker.styleFor(rawSticker) == null) {
        continue;
      }
      final isSticker = rawSticker.isNotEmpty;
      if (isSticker ? stickers >= maxStickers : words >= maxCount) continue;
      if (isSticker) {
        stickers++;
      } else {
        words++;
      }
      final x = (entry['x'] as num?)?.toInt() ?? 0;
      final y = (entry['y'] as num?)?.toInt() ?? 0;
      out.add(
        TogetherBubble(
          id: id,
          text: clean(entry['text']?.toString() ?? ''),
          x: (ax == null ? x : ax(x)).toDouble(),
          y: (ay == null ? y : ay(y)).toDouble(),
          tail: TogetherBubbleTail.byId(entry['tail']),
          rotation: normDegrees((entry['rotation'] as num?)?.toInt() ?? 0),
          scale: clampScale((entry['scale'] as num?)?.toInt() ?? 100),
          authorUid: entry['by']?.toString() ?? fallbackAuthor,
          color: (entry['color'] as num?)?.toInt() ?? 0,
          sticker: rawSticker,
        ),
      );
    }
    return out;
  }

  static bool sameList(List<TogetherBubble> a, List<TogetherBubble> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final l = a[i];
      final r = b[i];
      if (l.id != r.id ||
          l.text != r.text ||
          l.x.round() != r.x.round() ||
          l.y.round() != r.y.round() ||
          l.tail != r.tail ||
          l.rotation != r.rotation ||
          l.scale != r.scale ||
          l.color != r.color ||
          l.sticker != r.sticker) {
        return false;
      }
    }
    return true;
  }

  /// Same bubbles with the same words, tails and sizes; positions may differ.
  static bool sameContent(List<TogetherBubble> a, List<TogetherBubble> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].text != b[i].text ||
          a[i].tail != b[i].tail ||
          a[i].scale != b[i].scale ||
          a[i].color != b[i].color ||
          a[i].sticker != b[i].sticker) {
        return false;
      }
    }
    return true;
  }

  /// Compact form the Android widget renderer reads. 'c' is the resolved
  /// text color as #AARRGGBB, so Android need not know the fallback rule.
  static List<Map<String, Object>> widgetJson(
    List<TogetherBubble> bubbles, {
    required int roomTextColor,
  }) =>
      [
        for (final b in bubbles)
          {
            // Sticker: Android draws this picture in a kw x kh dp box.
            if (TogetherSticker.styleFor(b.sticker) case final style?) ...{
              'k': style.asset,
              'kw': TogetherSticker.size(style).width,
              'kh': TogetherSticker.size(style).height,
            },
            't': b.text,
            'x': b.x.round(),
            'y': b.y.round(),
            'd': b.tail == TogetherBubbleTail.right ? 'r' : 'l',
            'r': b.rotation,
            's': b.scale,
            'c': '#${b.textColorOn(roomTextColor).toARGB32().toRadixString(16).padLeft(8, '0')}',
          },
      ];
}

/// Bubble geometry shared by the decorate preview, the iPhone card and the
/// Android renderer (DdayWidgetVisuals.drawBubbles mirrors these numbers).
abstract final class TogetherBubbleLayout {
  static const fontSize = 12.0;
  static const lineHeight = 1.2;
  static const padX = 8.0;
  static const padY = 5.0;
  /// Outline stroke for the clean rounded bubble.
  static const pixel = 1.2;
  static const border = pixel;
  static const tailW = 8.0;
  static const tailH = 6.0;
  static const tailInset = 10.0;
  static const fill = Color(0xFFFFFFFF);
  static const ink = Color(0xFF2C3340);

  /// [font] is the room's decorate font, shared with the cheer text.
  /// [color] is the bubble's own color or the room's, see
  /// [TogetherBubble.textColorOn] (defaults to [ink]).
  static TextStyle style({
    required bool isPixel,
    WidgetFont font = WidgetFont.basic,
    Color color = ink,
  }) {
    // "Basic" is always Galmuri in bubbles, named explicitly. Leaving the
    // family empty let the decorator inherit Galmuri from its DefaultTextStyle
    // while the Galaxy widget drew the phone's system font, so the two
    // differed. Android's drawBubbles uses the same Galmuri file.
    // Bundled fonts and Galmuri ship one weight; a heavier one would fake
    // bold here while Android draws the plain face.
    return TextStyle(
      fontFamily: font.family ?? 'Galmuri',
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      height: lineHeight,
      color: color,
    );
  }

  /// Whole bubble including the tail.
  ///
  /// Measured with the same face on every renderer (see [style]), so
  /// decorate, iOS, and Android match.
  static Size size(
    String text, {
    required bool isPixel,
    WidgetFont font = WidgetFont.basic,
    int scale = 100,
    String sticker = '',
  }) {
    final stickerStyle = TogetherSticker.styleFor(sticker);
    if (stickerStyle != null) {
      return TogetherSticker.size(stickerStyle, scale: scale);
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text.isEmpty ? ' ' : TogetherBubble.wellFormed(text),
        style: style(isPixel: false, font: font),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final textSize = painter.size;
    painter.dispose();
    return Size(
      (textSize.width + padX * 2) * scale / 100,
      (textSize.height + padY * 2 + tailH) * scale / 100,
    );
  }

  /// Top-left of a bubble of [box] size inside a [width]×[height] card.
  static Offset topLeft(TogetherBubble bubble, Size box, double width, double height) {
    return Offset(
      width / 2 + bubble.x - box.width / 2,
      height / 2 - bubble.y - box.height / 2,
    );
  }
}
