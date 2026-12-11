import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quotation/data/archive_controller.dart';
import 'package:quotation/data/auth_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:quotation/data/quote_models.dart';
import 'package:quotation/data/quote_repository.dart';
import 'package:quotation/data/selection_controller.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/l10n/locale_controller.dart';
import 'package:quotation/screens/shop_screen.dart';
import 'package:quotation/screens/quote_list_screen.dart';
import 'package:quotation/screens/to_myself_screen.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/theme/theme_controller.dart';
import 'package:quotation/theme/visual_style_controller.dart';
import 'package:quotation/widgets/hamfoot_icon.dart';
import 'package:quotation/widgets/nickname_dialog.dart';
import 'package:quotation/widgets/category_browse_section.dart';
import 'package:quotation/widgets/category_pixel_icon.dart';
import 'package:quotation/widgets/character_art.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static final DateTime _today = DateTime.now();

  void _showSnack(BuildContext context, String message, {Duration? duration}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppTheme.body.copyWith(color: Colors.white),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        duration: duration ?? const Duration(seconds: 4),
      ),
    );
  }

  void _openSubcategory(
    BuildContext context,
    MainCategory category,
    SubCategory sub,
  ) {
    selectionController.selectSubCategory(category.id, sub.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            QuoteListScreen(mainCategory: category, subCategory: sub),
      ),
    );
  }

  void _toggleQuote(BuildContext context, Quote quote) {
    final located = QuoteRepository.locateQuote(quote.id);
    final category = located?.main ?? selectionController.mainCategory;
    final subId = located?.sub.id ?? selectionController.subCategoryId;
    final t = AppStrings.current;
    final subTitle = subId == null ? null : t.subCategoryTitle(subId);

    final saved = archiveController.toggle(
      id: quote.id,
      text: quote.text,
      categoryId: category.id,
      categoryTitle: t.mainCategoryTitle(category.id),
      subCategoryId: subId,
      subCategoryTitle: subTitle,
      author: quote.author,
    );
    _showSnack(
      context,
      saved ? t.savedToArchive : t.removedFromArchive,
      duration: saved ? const Duration(seconds: 2) : null,
    );
  }

  void _openBubbleDetail(BuildContext context, Quote quote) {
    final located = QuoteRepository.locateQuote(quote.id);
    final main = located?.main ?? selectionController.mainCategory;
    final sub =
        located?.sub ??
        (selectionController.subCategoryId == null
            ? null
            : QuoteRepository.subById(
                main.id,
                selectionController.subCategoryId!,
              ));
    if (sub == null || sub.quotes.isEmpty) return;

    final quotes = QuoteRepository.quotesFor(main.id, sub.id);
    final index = located?.index ?? quotes.indexWhere((q) => q.id == quote.id);

    selectionController.selectSubCategory(main.id, sub.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuoteListScreen(
          mainCategory: main,
          subCategory: sub,
          initialIndex: index < 0 ? 0 : index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            archiveController,
            selectionController,
            localeController,
            membershipController,
            characterController,
            themeController,
          ]),
          builder: (context, _) {
            final bubble = selectionController.bubbleQuote;
            final bubbleText = bubble?.text ?? AppStrings.current.homeGreeting;
            final bubbleId = bubble?.id ?? 'greeting_today';

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _BrandHeader(),
                      const SizedBox(height: 22),
                      _HomeQuoteCard(
                        date: _today,
                        message: bubbleText,
                        isSaved: archiveController.contains(bubbleId),
                        onDateTap: selectionController.reshuffle,
                        onCharacterTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const ShopScreen(asSettings: true),
                            ),
                          );
                        },
                        onHeartTap: () {
                          if (bubble != null) {
                            _toggleQuote(context, bubble);
                          }
                        },
                        onMessageTap: () {
                          if (bubble != null) {
                            _openBubbleDetail(context, bubble);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: CategoryBrowseSection(
                        // Fill the space down to the tab bar.
                        gridHeight: box.maxHeight - 16,
                        onSubcategoryTap: (category, sub) =>
                            _openSubcategory(context, category, sub),
                        onToMyselfTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ToMyselfScreen(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  /// Brand lockup stays pixel and at a fixed size.
  static const _title = TextStyle(
    fontFamily: 'PressStart2P',
    fontSize: 18,
    // A little softer than ink (#2C3340): the slate of the quote text.
    color: Color(0xFF3C4C60),
    height: 1.4,
  );

  static const _subtitle = TextStyle(
    fontFamily: 'PressStart2P',
    fontSize: 8,
    color: AppColors.muted,
    height: 1.4,
  );

  /// The in-app logo is the English name in every language; the home-screen
  /// icon and widget gallery use the localized name (디어달링 / ディアダーリン).
  static const _logo = 'Dear Darling';

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    // Name and tagline sit together at the right edge.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(_logo, textScaler: TextScaler.noScaling, style: _title),
        const SizedBox(height: 8),
        Text(
          t.brandSubtitle,
          textScaler: TextScaler.noScaling,
          style: _subtitle,
        ),
      ],
    );
  }
}

class _HomeQuoteCard extends StatefulWidget {
  const _HomeQuoteCard({
    required this.date,
    required this.message,
    required this.isSaved,
    this.onDateTap,
    this.onCharacterTap,
    this.onHeartTap,
    this.onMessageTap,
  });

  final DateTime date;
  final String message;
  final bool isSaved;
  final VoidCallback? onDateTap;
  final VoidCallback? onCharacterTap;
  final VoidCallback? onHeartTap;
  final VoidCallback? onMessageTap;

  @override
  State<_HomeQuoteCard> createState() => _HomeQuoteCardState();
}

/// Opaque bounds of a character image, as fractions of its size.
typedef _ArtInk = ({
  double aspect,
  double left,
  double top,
  double right,
  double bottom,
});

class _HomeQuoteCardState extends State<_HomeQuoteCard> {
  // v2: Android backup restores prefs on reinstall, so the old key kept the
  // hint hidden even on a fresh install. A new key shows it once more.
  static const _tapHintKey = 'character_tap_hint_v2_dismissed';
  static const _dateHintKey = 'date_tap_hint_dismissed';

  /// Character plus name tag height as a share of the quote box height.
  static const _groupShare = 0.75;

  /// Bounds of the default character, used until an image is measured.
  static const _fallbackInk = (
    aspect: 1.0,
    left: 0.24,
    top: 0.2,
    right: 0.745,
    bottom: 0.875,
  );

  static final _inkCache = <String, _ArtInk>{};

  bool _showTapHint = false;
  bool _showDateHint = false;
  String? _measuring;

  @override
  void initState() {
    super.initState();
    _loadTapHints();
  }

  /// Measures the opaque bounds once per image, so every character is drawn
  /// at the same body height and lines up with the box and the name tag,
  /// whatever transparent margin the image has.
  Future<void> _measureInk(String path) async {
    if (_inkCache.containsKey(path) || _measuring == path) return;
    _measuring = path;
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 128,
      );
      final image = (await codec.getNextFrame()).image;
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width;
      final h = image.height;
      image.dispose();
      codec.dispose();
      if (bytes == null || w == 0 || h == 0) return;
      var minX = w, minY = h, maxX = -1, maxY = -1;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (bytes.getUint8((y * w + x) * 4 + 3) > 10) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
      }
      if (maxX < 0) return;
      _inkCache[path] = (
        aspect: h / w,
        left: minX / w,
        top: minY / h,
        right: (maxX + 1) / w,
        bottom: (maxY + 1) / h,
      );
      if (mounted) setState(() {});
    } catch (_) {
      // Keep the fallback bounds.
    } finally {
      if (_measuring == path) _measuring = null;
    }
  }

  Future<void> _loadTapHints() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _showTapHint = prefs.getBool(_tapHintKey) != true;
      _showDateHint = prefs.getBool(_dateHintKey) != true;
    });
  }

  Future<void> _dismissDateHint() async {
    if (!_showDateHint) return;
    setState(() => _showDateHint = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dateHintKey, true);
  }

  Future<void> _onDateTap() async {
    await _dismissDateHint();
    widget.onDateTap?.call();
  }

  Future<void> _openCharacter() async {
    if (_showTapHint) {
      setState(() => _showTapHint = false);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_tapHintKey, true);
    }
    widget.onCharacterTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final frame = CategorySky.border(context.palette);

    return LayoutBuilder(
      builder: (context, constraints) =>
          _quoteCard(context, frame, constraints.maxWidth),
    );
  }

  /// Character stands on the left, beside a speech bubble whose tail points
  /// at it. The bubble is five quote lines tall and the body is three
  /// quarters of that for every character.
  Widget _quoteCard(BuildContext context, Color frame, double width) {
    final date = widget.date;
    final dateLabel = '${date.year}. ${date.month}. ${date.day}';
    final path = characterController.assetPath;
    final ink = _inkCache[path] ?? _fallbackInk;
    if (!_inkCache.containsKey(path)) _measureInk(path);

    const padTop = 8.0;
    const padBottom = 12.0;
    const dateRow = 30.0; // paw button: 22 icon + 4 padding on each side
    const dateGap = 6.0;
    final textHeight = _CappedQuoteText.heightFor(context);
    final boxHeight = padTop + dateRow + dateGap + textHeight + padBottom;

    const tagHeight = 26.0;
    const tagGap = 2.0;
    // Scale so body + name tag take exactly [_groupShare] of the box height.
    // 0.97: the character drawn 3% smaller than the space it is given.
    final bodyHeight = (boxHeight * _groupShare - tagGap - tagHeight) * 0.97;
    final drawnH = bodyHeight / (ink.bottom - ink.top);
    final drawnW = drawnH / ink.aspect;
    final bodyWidth = drawnW * (ink.right - ink.left);
    // The column is at least as wide as a short name tag.
    final groupWidth = bodyWidth < 56.0 ? 56.0 : bodyWidth;
    const groupLeft = 2.0;
    final bodyLeft = groupLeft + (groupWidth - bodyWidth) / 2;

    // Bubble body starts just past the character and its tail.
    final boxLeft = (groupLeft + groupWidth + 4 + _HomeFrame.tailWidth)
        .clamp(width * 0.2, width * 0.34)
        .toDouble();

    final groupHeight = bodyHeight + tagGap + tagHeight;
    // Character and name tag sit a little below the bubble's middle.
    final bodyTop = ((boxHeight - groupHeight) * 0.6).clamp(0.0, boxHeight);
    // Tail points at the character's face.
    final tailY = bodyTop + bodyHeight * 0.4;

    const textInset = 14.0;
    final textWidth = width - boxLeft - textInset - 8;

    final box = _HomeFrame(
      color: frame,
      tailY: tailY,
      child: SizedBox(
        height: boxHeight,
        child: Padding(
          padding: EdgeInsets.fromLTRB(textInset, padTop, 8, padBottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Date and favorite share the top line of the quote box.
              SizedBox(
                height: dateRow,
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _onDateTap,
                        behavior: HitTestBehavior.opaque,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            dateLabel,
                            style: AppTheme.body.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF8EA0B5),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: widget.onHeartTap,
                        customBorder: const CircleBorder(),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: HamfootIcon(
                            size: 22,
                            active: widget.isSaved,
                            color: context.palette.accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: dateGap),
              Expanded(
                child: GestureDetector(
                  onTap: widget.onMessageTap,
                  behavior: HitTestBehavior.opaque,
                  child: _CappedQuoteText(
                    message: widget.message,
                    textWidth: textWidth,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final accent = context.palette.accent;
    final tagCenter = bodyLeft + bodyWidth / 2;
    // Centered under the body; never reaches the bubble's tail.
    final tagMax = ((boxLeft - _HomeFrame.tailWidth - 2 - tagCenter) * 2).clamp(
      56.0,
      width,
    );

    return SizedBox(
      height: boxHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: boxLeft - _HomeFrame.tailWidth,
            right: 0,
            top: 0,
            bottom: 0,
            child: box,
          ),
          if (_showDateHint)
            Positioned(
              // From the left edge: the brand line is at the right now, and
              // a hint further right would cover "FOR A KINDER YOU".
              left: 0,
              top: -34,
              child: GestureDetector(
                onTap: _onDateTap,
                child: const _HomeTapHint(messageKey: _HomeTapHintKind.date),
              ),
            ),
          // Image placed so its opaque body lands on the computed bounds.
          Positioned(
            left: bodyLeft - drawnW * ink.left,
            top: bodyTop - drawnH * ink.top,
            width: drawnW,
            height: drawnH,
            child: GestureDetector(
              onTap: _openCharacter,
              behavior: HitTestBehavior.translucent,
              child: characterImage(
                path,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.none,
                isAntiAlias: false,
              ),
            ),
          ),
          if (_showTapHint)
            Positioned(
              left: tagCenter - 80,
              width: 160,
              top: bodyTop + bodyHeight - 28,
              child: const Center(
                child: _HomeTapHint(messageKey: _HomeTapHintKind.character),
              ),
            ),
          Positioned(
            left: tagCenter - tagMax / 2,
            width: tagMax,
            top: bodyTop + bodyHeight + tagGap,
            child: Center(
              child: ListenableBuilder(
                listenable: authController,
                builder: (context, _) {
                  final name = authController.nickname?.trim() ?? '';
                  if (name.isEmpty) return const SizedBox.shrink();
                  // Sticker-style tag in front of the box, like the character.
                  // Tapping the name edits it, same as Settings › account.
                  return GestureDetector(
                    onTap: () => showNicknameDialog(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.55),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.12),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTheme.body.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF3C4C60),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quote body on the home card. Always five lines tall; longer quotes
/// scroll inside the box.
class _CappedQuoteText extends StatefulWidget {
  const _CappedQuoteText({required this.message, required this.textWidth});

  final String message;
  final double textWidth;

  static const maxLines = 5;

  static const _style = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.45,
    color: Color(0xFF3C4C60),
  );

  static TextStyle style() => AppTheme.body.merge(_style);

  /// Height of [maxLines] lines with the user's text size.
  static double heightFor(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: style()),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final line = painter.preferredLineHeight;
    painter.dispose();
    return line * maxLines;
  }

  @override
  State<_CappedQuoteText> createState() => _CappedQuoteTextState();
}

class _CappedQuoteTextState extends State<_CappedQuoteText> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _CappedQuoteText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = _CappedQuoteText.style();
    final width = widget.textWidth;
    final painter = TextPainter(
      text: TextSpan(text: widget.message, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width > 0 ? width : 100);
    final textHeight = painter.height;
    painter.dispose();
    final scrolls = textHeight > _CappedQuoteText.heightFor(context) + 1;

    return Scrollbar(
      controller: _scroll,
      thumbVisibility: scrolls,
      thickness: 3,
      radius: const Radius.circular(2),
      child: SingleChildScrollView(
        controller: _scroll,
        physics: scrolls
            ? const ClampingScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        child: Text(widget.message, style: style),
      ),
    );
  }
}

/// Dashed speech bubble around the home quote. Its tail sticks out on the
/// left at [tailY], toward the character.
class _HomeFrame extends StatelessWidget {
  const _HomeFrame({
    required this.child,
    required this.color,
    required this.tailY,
  });

  /// How far the tail reaches left of the bubble body.
  static const tailWidth = 10.0;

  final Widget child;
  final Color color;
  final double tailY;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _HomeBubblePainter(
        color: color,
        fill: AppColors.card,
        tailY: tailY,
        radius: visualStyleController.isClean ? 22 : 18,
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: tailWidth),
        child: child,
      ),
    );
  }
}

class _HomeBubblePainter extends CustomPainter {
  const _HomeBubblePainter({
    required this.color,
    required this.fill,
    required this.tailY,
    required this.radius,
  });

  static const _stroke = 1.4;
  static const _dash = 5.0;
  static const _gap = 3.5;
  static const _tailHalf = 7.0;

  final Color color;
  final Color fill;
  final double tailY;
  final double radius;

  Path _outline(Size size) {
    const s = _stroke / 2;
    const left = _HomeFrame.tailWidth + s;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(left, s, size.width - s, size.height - s),
      Radius.circular(radius),
    );
    // Keep the tail on the straight part of the left edge.
    final y = tailY
        .clamp(radius + _tailHalf, size.height - radius - _tailHalf)
        .toDouble();
    final tail = Path()
      ..moveTo(left + 1, y - _tailHalf)
      ..lineTo(s, y + 3)
      ..lineTo(left + 1, y + _tailHalf)
      ..close();
    return Path.combine(PathOperation.union, Path()..addRRect(body), tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final path = _outline(size);
    canvas.drawPath(path, Paint()..color = fill);
    final line = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = false;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + _dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), line);
        distance += _dash + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HomeBubblePainter old) =>
      old.color != color ||
      old.fill != fill ||
      old.tailY != tailY ||
      old.radius != radius;
}

enum _HomeTapHintKind { character, date }

class _HomeTapHint extends StatefulWidget {
  const _HomeTapHint({required this.messageKey});

  final _HomeTapHintKind messageKey;

  @override
  State<_HomeTapHint> createState() => _HomeTapHintState();
}

class _HomeTapHintState extends State<_HomeTapHint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce;

  @override
  void initState() {
    super.initState();
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final t = AppStrings.current;
    final message = switch (widget.messageKey) {
      _HomeTapHintKind.character => t.characterTapHint,
      _HomeTapHintKind.date => t.dateTapHint,
    };
    return AnimatedBuilder(
      animation: Listenable.merge([_bounce, localeController]),
      builder: (context, _) {
        return Transform.translate(
          offset: Offset(0, -5 * _bounce.value),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: palette.accent, width: 1.4),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Text(
                message,
                style: AppTheme.body.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: palette.accent,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
