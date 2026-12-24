import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_bubble.dart';
import 'package:quotation/data/together_duty.dart';
import 'package:quotation/data/together_king.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/widget_fonts.dart';

/// Names typed on a background's two name lines. An empty
/// side follows the person's nickname (see TogetherSignNames).
@immutable
class TogetherSigns {
  const TogetherSigns({
    this.left = '',
    this.right = '',
    this.leftBy = '',
    this.rightBy = '',
  });

  static const none = TogetherSigns();
  static const maxLength = 8;

  final String left;
  final String right;

  /// Who typed each name, so blocking someone hides what they wrote.
  final String leftBy;
  final String rightBy;

  /// One line, capped in letters (an emoji is one).
  static String clean(String raw) {
    final line = TogetherBubble.wellFormed(
      raw,
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.characters.take(maxLength).toString();
  }

  /// [name] on one side; empty goes back to the nickname.
  TogetherSigns withName({
    required bool onLeft,
    required String name,
    required String by,
  }) {
    final text = clean(name);
    final author = text.isEmpty ? '' : by;
    return TogetherSigns(
      left: onLeft ? text : left,
      right: onLeft ? right : text,
      leftBy: onLeft ? author : leftBy,
      rightBy: onLeft ? rightBy : author,
    );
  }

  bool get isEmpty => left.isEmpty && right.isEmpty;

  /// Every key is always written: the room document is merged, so a missing
  /// key would leave a friend's phone with the old name.
  Map<String, dynamic> toJson() => {
    'l': left,
    'r': right,
    'lb': leftBy,
    'rb': rightBy,
  };

  static TogetherSigns fromJson(Object? raw) {
    if (raw is! Map) return none;
    String text(String key) => raw[key]?.toString() ?? '';
    return TogetherSigns(
      left: clean(text('l')),
      right: clean(text('r')),
      leftBy: text('lb'),
      rightBy: text('rb'),
    );
  }

  /// Saved names without the ones [uid] typed (they left the room).
  static Map<String, dynamic> withoutAuthor(Object? raw, String uid) {
    final signs = fromJson(raw);
    return TogetherSigns(
      left: signs.leftBy == uid ? '' : signs.left,
      right: signs.rightBy == uid ? '' : signs.right,
      leftBy: signs.leftBy == uid ? '' : signs.leftBy,
      rightBy: signs.rightBy == uid ? '' : signs.rightBy,
    ).toJson();
  }

  /// Saved names kept, but no longer tied to [uid] (account deleted).
  static Map<String, dynamic> forgetAuthor(Object? raw, String uid) {
    final signs = fromJson(raw);
    return TogetherSigns(
      left: signs.left,
      right: signs.right,
      leftBy: signs.leftBy == uid ? '' : signs.leftBy,
      rightBy: signs.rightBy == uid ? '' : signs.rightBy,
    ).toJson();
  }

  @override
  bool operator ==(Object other) =>
      other is TogetherSigns &&
      other.left == left &&
      other.right == right &&
      other.leftBy == leftBy &&
      other.rightBy == rightBy;

  @override
  int get hashCode => Object.hash(left, right, leftBy, rightBy);
}

/// One name as every renderer draws it: centered on [center], [fontSize]
/// already shrunk to the line.
class TogetherSignText {
  const TogetherSignText({
    required this.onLeft,
    required this.text,
    required this.center,
    required this.size,
    required this.fontSize,
    required this.color,
    required this.hitBox,
    this.isHint = false,
    this.isDate = false,
    this.daily = const [],
    this.days = const [],
  });

  final bool onLeft;
  final String text;

  /// dp from the card's top left.
  final Offset center;
  final Size size;
  final double fontSize;
  final Color color;

  /// Where a tap in the decorator edits this name.
  final Rect hitBox;

  /// The decorator's "write a name" for an empty line. Never on the widget.
  final bool isHint;

  /// The film background's burned-in date, not a name: always the pixel font
  /// and never tappable. The home widgets write their own today over [text]
  /// when they redraw at midnight (every date has the same width).
  final bool isDate;

  /// The name on the classroom's board or the king's banner: one per person, and whose it is on
  /// each day of the cycle. The home widgets count the days like
  /// TogetherPeg.today and change the name at midnight on their own.
  final List<TogetherSignText> daily;
  final List<int> days;

  /// Whether a tap in the decorator changes it.
  bool get isEditable => !isDate && days.isEmpty;

  /// The font file, for the home widgets.
  String fontAsset(WidgetFont font) =>
      isDate ? TogetherSignLayout.dateFontAsset : font.asset ?? _galmuri;

  static const _galmuri = 'assets/fonts/Galmuri11.ttf';
}

typedef _SignLines = ({
  double leftX0,
  double leftX1,
  double rightX0,
  double rightX1,
  double lineY,
  Color ink,
});

/// Where the names go on the pictures with name lines.
abstract final class TogetherSignLayout {
  /// On the 301 dp design card; grows with the card like the picture.
  static const _designFontSize = 12.0;
  static const _designWidth = 301.0;
  static const lineHeight = 1.2;

  /// The pictures are 1100x514; the numbers below are their pixels.
  static const _artW = 1100.0;
  static const _artH = 514.0;

  static const _lines = <String, _SignLines>{
    TogetherBgTheme.marriageId: (
      leftX0: 138,
      leftX1: 476,
      rightX0: 660,
      rightX1: 998,
      lineY: 467,
      ink: Color(0xFF6B3A4A),
    ),
    TogetherBgTheme.friendsId: (
      leftX0: 171,
      leftX1: 424,
      rightX0: 555,
      rightX1: 808,
      lineY: 473,
      ink: Color(0xFF2F4A80),
    ),
    TogetherBgTheme.ticketId: (
      leftX0: 129,
      leftX1: 422,
      rightX0: 501,
      rightX1: 794,
      lineY: 473,
      ink: Color(0xFF26456F),
    ),
  };

  static const dateFontAsset = 'assets/fonts/PressStart2P-Regular.ttf';

  /// Like a compact camera prints it: '26 12 23.
  static String dateText(DateTime day) {
    String two(int n) => (n % 100).toString().padLeft(2, '0');
    return "'${two(day.year)} ${two(day.month)} ${two(day.day)}";
  }

  /// The date on the film background, with its one-dot shadow behind.
  static List<TogetherSignText> _date(
    double width,
    double height,
    DateTime day,
  ) {
    final fontSize = 24 / _artW * width;
    // Press Start 2P: every letter is one em wide, no descent.
    final text = dateText(day);
    final size = Size(text.length * fontSize, fontSize * lineHeight);
    TogetherSignText at(double x, double y, int color) => TogetherSignText(
      onLeft: false,
      text: text,
      center: Offset(x / _artW * width, y / _artH * height),
      size: size,
      fontSize: fontSize,
      color: Color(color),
      hitBox: Rect.zero,
      isDate: true,
    );
    return [at(885, 416.6, 0xFFC4552A), at(882, 413.6, 0xFFFF6A2B)];
  }

  static bool has(String themeId) => _lines.containsKey(themeId);

  /// Picking [themeId] lifts characters to at least this (dp from the
  /// bottom): off the names or the chat's message bar, or onto the
  /// film's sand. 0 leaves them where they are.
  static double clearHeight(String themeId, double cardHeight) {
    if (themeId == TogetherBgTheme.filmId) return cardHeight * 0.1;
    return has(themeId) || themeId == TogetherBgTheme.chatId
        ? cardHeight * 0.2
        : 0;
  }

  static TextStyle style({
    required WidgetFont font,
    required double fontSize,
    required Color color,
  }) => TextStyle(
    // Like the speech bubbles: "basic" is always Galmuri, one real weight.
    fontFamily: font.family ?? 'Galmuri',
    fontSize: fontSize,
    fontWeight: FontWeight.w400,
    height: lineHeight,
    letterSpacing: 0,
    color: color,
  );

  /// [text] at [fontSize], shrunk to [maxWidth].
  static ({Size size, double fit}) _fit(
    String text,
    WidgetFont font,
    double fontSize,
    double maxWidth,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style(
          font: font,
          fontSize: fontSize,
          color: const Color(0xFF000000),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final natural = painter.size;
    painter.dispose();
    final fit = math.min(1.0, maxWidth / math.max(1.0, natural.width));
    return (size: natural * fit, fit: fit);
  }

  /// A name that is another person's every day: on the blackboard whoever is
  /// on duty, on the banner the king. Numbers in px of the art.
  static List<TogetherSignText> _whoseDay(
    Map<String, String> everyone,
    List<String> turns, {
    required Offset middle,
    required double size,
    required double maxWidth,
    required double width,
    required double height,
    required WidgetFont font,
  }) {
    if (turns.isEmpty) return const [];
    final uids = everyone.keys.toList();
    final names = [
      for (final uid in uids)
        () {
          final text = TogetherBubble.wellFormed(everyone[uid]!);
          final fontSize = size / _artW * width;
          final fitted = _fit(text, font, fontSize, maxWidth / _artW * width);
          return TogetherSignText(
            onLeft: false,
            text: text,
            center: Offset(
              middle.dx / _artW * width,
              middle.dy / _artH * height,
            ),
            size: fitted.size,
            fontSize: fontSize * fitted.fit,
            color: const Color(0xFFFFF6DF),
            hitBox: Rect.zero,
          );
        }(),
    ];
    final days = [for (final uid in turns) uids.indexOf(uid)];
    final today = names[TogetherPeg.today(days)];
    return [
      TogetherSignText(
        onLeft: false,
        text: today.text,
        center: today.center,
        size: today.size,
        fontSize: today.fontSize,
        color: today.color,
        hitBox: Rect.zero,
        daily: names,
        days: days,
      ),
    ];
  }

  /// Names to draw on [themeId] (on the film one, the date; in the classroom
  /// and the throne room, whose day it is of [everyone]); nothing for other backgrounds. [hint] fills
  /// an empty line, per side (the decorator only).
  static List<TogetherSignText> build({
    required String themeId,
    required ({String left, String right}) names,
    required double width,
    required double height,
    required WidgetFont font,
    ({String left, String right}) hint = (left: '', right: ''),
    DateTime? today,
    Map<String, String> everyone = const {},
  }) {
    if (themeId == TogetherBgTheme.dutyId) {
      return _whoseDay(
        everyone,
        TogetherDuty.turns(everyone.keys),
        middle: const Offset(528, 170),
        size: 62,
        maxWidth: 624,
        width: width,
        height: height,
        font: font,
      );
    }
    if (themeId == TogetherBgTheme.kingId) {
      return _whoseDay(
        everyone,
        TogetherKing.turns(everyone.keys),
        middle: const Offset(379, 128),
        size: 54,
        maxWidth: 480,
        width: width,
        height: height,
        font: font,
      );
    }
    if (themeId == TogetherBgTheme.filmId) {
      return _date(width, height, today ?? DateTime.now());
    }
    final lines = _lines[themeId];
    if (lines == null) return const [];
    final sx = width / _artW;
    final sy = height / _artH;
    final fontSize = _designFontSize * width / _designWidth;
    final out = <TogetherSignText>[];
    for (final onLeft in const [true, false]) {
      final name = (onLeft ? names.left : names.right).trim();
      final isHint = name.isEmpty;
      final text = TogetherBubble.wellFormed(
        isHint ? (onLeft ? hint.left : hint.right) : name,
      );
      if (text.isEmpty) continue;
      final x0 = (onLeft ? lines.leftX0 : lines.rightX0) * sx;
      final x1 = (onLeft ? lines.leftX1 : lines.rightX1) * sx;
      final lineY = lines.lineY * sy;
      final (:size, :fit) = _fit(text, font, fontSize, x1 - x0 - 2);
      out.add(
        TogetherSignText(
          onLeft: onLeft,
          text: text,
          center: Offset((x0 + x1) / 2, lineY - size.height / 2),
          size: size,
          fontSize: fontSize * fit,
          color: isHint ? lines.ink.withValues(alpha: 0.45) : lines.ink,
          hitBox: Rect.fromLTRB(x0 - 8, lineY - 20, x1 + 8, height),
          isHint: isHint,
        ),
      );
    }
    return out;
  }

  /// What the Android renderer reads (DdayWidgetVisuals.drawSigns): center
  /// as fractions of the card, font size as a fraction of its width.
  static List<Map<String, Object>> widgetJson(
    List<TogetherSignText> signs,
    double width,
    double height,
  ) => [
    for (final sign in signs)
      {
        't': sign.text,
        if (sign.isDate) 'date': true,
        if (sign.days.isNotEmpty) ...{
          'of': [
            for (final name in sign.daily)
              {'t': name.text, 's': name.fontSize / width},
          ],
          'days': sign.days,
        },
        'fx': sign.center.dx / width,
        'fy': sign.center.dy / height,
        's': sign.fontSize / width,
        'c': '#${sign.color.toARGB32().toRadixString(16).padLeft(8, '0')}',
      },
  ];
}

/// Draws the names; shared by the decorate preview and the iPhone picture.
class TogetherSignView extends StatelessWidget {
  const TogetherSignView({super.key, required this.sign, required this.font});

  final TogetherSignText sign;
  final WidgetFont font;

  @override
  Widget build(BuildContext context) => Text(
    sign.text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.visible,
    textAlign: TextAlign.center,
    textScaler: TextScaler.noScaling,
    style: TogetherSignLayout.style(
      font: font,
      fontSize: sign.fontSize,
      color: sign.color,
    ).copyWith(fontFamily: sign.isDate ? 'PressStart2P' : null),
  );
}
