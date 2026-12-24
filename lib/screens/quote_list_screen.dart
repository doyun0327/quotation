import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quotation/widgets/subscribe_flow.dart';
import 'package:quotation/data/archive_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:quotation/data/quote_models.dart';
import 'package:quotation/data/quote_repository.dart';
import 'package:quotation/data/selection_controller.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/l10n/locale_controller.dart';
import 'package:quotation/screens/archive_screen.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/theme/theme_controller.dart';
import 'package:quotation/theme/quote_backgrounds.dart';
import 'package:quotation/theme/visual_style_controller.dart';
import 'package:quotation/widgets/app_pixel_icon.dart';
import 'package:quotation/widgets/hamfoot_icon.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quotation/widgets/sign_in_flow.dart';
import 'package:quotation/widgets/subscription_terms.dart';

class QuoteListScreen extends StatefulWidget {
  const QuoteListScreen({
    super.key,
    required this.mainCategory,
    required this.subCategory,
    this.initialIndex = 0,
    this.multiLineOnly = false,
  });

  final MainCategory mainCategory;
  final SubCategory subCategory;
  final int initialIndex;

  /// Opened from "나에게 건네는 말": two-line quotes only.
  final bool multiLineOnly;

  @override
  State<QuoteListScreen> createState() => _QuoteListScreenState();
}

class _QuoteListScreenState extends State<QuoteListScreen> {
  static const _archiveHintKey = 'archive_paw_hint_dismissed';

  final GlobalKey _shareKey = GlobalKey();
  final Random _random = Random();
  late final PageController _pageController;
  bool _sharing = false;
  bool _showArchiveHint = false;
  List<Quote> _order = const [];
  String _orderKey = '';
  int _page = 0;

  List<Quote> _sourceQuotes() => widget.multiLineOnly
      ? QuoteRepository.multiLineQuotesFor(
          widget.mainCategory.id,
          widget.subCategory.id,
        )
      : QuoteRepository.quotesFor(
          widget.mainCategory.id,
          widget.subCategory.id,
        );

  @override
  void initState() {
    super.initState();
    final source = _sourceQuotes();
    _orderKey = _orderKeyFor(source);
    _order = _shuffled(source);
    _page = _startPage(source);
    _pageController = PageController(initialPage: _page);
    _loadArchiveHint();
  }

  Future<void> _loadArchiveHint() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _showArchiveHint = prefs.getBool(_archiveHintKey) != true);
  }

  Future<void> _dismissArchiveHint() async {
    if (!_showArchiveHint) return;
    setState(() => _showArchiveHint = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_archiveHintKey, true);
  }

  String _orderKeyFor(List<Quote> source) {
    final head = source.isEmpty ? '' : source.first.id;
    final tail = source.isEmpty ? '' : source.last.id;
    return '${localeController.language.id}:${source.length}:$head:$tail';
  }

  List<Quote> _shuffled(List<Quote> source) {
    final copy = List<Quote>.of(source);
    copy.shuffle(_random);
    return copy;
  }

  /// Keeps the quote the user opened (home bubble) after the deck is shuffled.
  int _startPage(List<Quote> source) {
    final index = widget.initialIndex;
    if (index <= 0 || index >= source.length || _order.isEmpty) return 0;
    final id = source[index].id;
    final found = _order.indexWhere((quote) => quote.id == id);
    return found < 0 ? 0 : found;
  }

  void _syncOrder(List<Quote> source) {
    final key = _orderKeyFor(source);
    if (key == _orderKey) return;
    _orderKey = key;
    _order = _shuffled(source);
    _page = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) return;
      _pageController.jumpToPage(0);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _shareImage() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary =
          _shareKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final dir = await getTemporaryDirectory();
      // Pictures of earlier shares are done with; do not let them pile up.
      for (final old in dir.listSync().whereType<File>()) {
        final name = old.uri.pathSegments.last;
        if (!name.startsWith('daily_word_') || !name.endsWith('.png')) continue;
        try {
          old.deleteSync();
        } catch (_) {}
      }
      final file = File(
        '${dir.path}/daily_word_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List());

      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'image/png')]),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.current.share,
            style: AppTheme.body.copyWith(color: Colors.white),
          ),
          backgroundColor: AppColors.ink,
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _openReaderMenu(
    BuildContext context,
    String currentAsset,
  ) async {
    final t = AppStrings.current;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        final maxHeight = media.size.height * 0.68;
        final palette = themeController.palette;
        return SafeArea(
          child: SizedBox(
            height: maxHeight,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t.readerTheme,
                  style: AppTheme.body.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: QuoteBackgrounds.current.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final asset = QuoteBackgrounds.current[index];
                      final selected = asset == currentAsset;
                      final shown = QuoteBackgrounds.displayAsset(
                        asset,
                        palette.id,
                      );
                      return GestureDetector(
                        onTap: () {
                          QuoteBackgrounds.selected.value = asset;
                          Navigator.of(sheetContext).pop();
                        },
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: selected ? palette.accent : palette.border,
                              width: selected ? 2.4 : 1,
                            ),
                          ),
                          clipBehavior: Clip.hardEdge,
                          child: Image.asset(
                            shown,
                            fit: BoxFit.cover,
                            filterQuality: visualStyleController.isClean
                                ? FilterQuality.medium
                                : FilterQuality.none,
                            isAntiAlias: visualStyleController.isClean,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  t.readerCategories,
                  style: AppTheme.body.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                // Same four entries as the home grid; "나에게 건네는 말"
                // opens to its categories when tapped.
                StatefulBuilder(
                  builder: (context, setSheetState) {
                    final inGroup = QuoteRepository.toMyselfCategoryIds
                        .contains(widget.mainCategory.id);
                    Widget subTile(
                      MainCategory main,
                      SubCategory sub, {
                      bool grouped = false,
                    }) {
                      final current = main.id == widget.mainCategory.id &&
                          sub.id == widget.subCategory.id;
                      return ListTile(
                        contentPadding: EdgeInsets.only(left: grouped ? 18 : 2),
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        minVerticalPadding: 0,
                        title: Text(
                          t.subCategoryTitle(sub.id),
                          style: AppTheme.body.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                        trailing: !membershipController.canAccess(main.id)
                            ? const AppPixelIcon(
                                AppGlyph.lock,
                                size: 16,
                                color: AppColors.muted,
                              )
                            : current
                            ? AppPixelIcon(
                                AppGlyph.check,
                                size: 16,
                                color: palette.accent,
                              )
                            : null,
                        onTap: () => _openCategory(
                          sheetContext,
                          main,
                          sub,
                          multiLineOnly: grouped,
                        ),
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.only(left: 2),
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          minVerticalPadding: 0,
                          title: Text(
                            t.toMyselfTitle,
                            style: AppTheme.body.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: inGroup ? palette.accent : AppColors.muted,
                            ),
                          ),
                          trailing: RotatedBox(
                            quarterTurns: _toMyselfOpen ? 1 : 0,
                            child: AppPixelIcon(
                              AppGlyph.chevronRight,
                              size: 16,
                              color: inGroup ? palette.accent : AppColors.muted,
                            ),
                          ),
                          onTap: () => setSheetState(
                            () => _toMyselfOpen = !_toMyselfOpen,
                          ),
                        ),
                        if (_toMyselfOpen)
                          for (final main in QuoteRepository.categories)
                            if (QuoteRepository.toMyselfCategoryIds
                                .contains(main.id))
                              for (final sub in main.subCategories)
                                subTile(main, sub, grouped: true),
                        for (final main in QuoteRepository.categories)
                          if (!QuoteRepository.toMyselfCategoryIds
                              .contains(main.id))
                            for (final sub in main.subCategories)
                              subTile(main, sub),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  iconColor: palette.accent,
                  leading: const HamfootIcon(size: 24),
                  title: Text(
                    t.archiveTitle,
                    style: AppTheme.body.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: AppColors.ink,
                    ),
                  ),
                  trailing: const AppPixelIcon(
                    AppGlyph.chevronRight,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  onTap: () => _openArchive(sheetContext),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// "나에게 건네는 말" folded open in the reader menu.
  bool _toMyselfOpen = false;

  void _openCategory(
    BuildContext sheetContext,
    MainCategory main,
    SubCategory sub, {
    bool multiLineOnly = false,
  }) {
    Navigator.of(sheetContext).pop();
    if (!mounted) return;
    if (!membershipController.canAccess(main.id)) {
      _showPremiumLock();
      return;
    }
    if (main.id == widget.mainCategory.id &&
        sub.id == widget.subCategory.id &&
        widget.multiLineOnly == multiLineOnly) {
      return;
    }
    selectionController.selectSubCategory(main.id, sub.id);
    final freshMain = QuoteRepository.byId(main.id);
    final freshSub = QuoteRepository.subById(main.id, sub.id) ?? sub;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => QuoteListScreen(
          mainCategory: freshMain,
          subCategory: freshSub,
          multiLineOnly: multiLineOnly,
        ),
      ),
    );
  }

  void _openArchive(BuildContext sheetContext) {
    Navigator.of(sheetContext).pop();
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ArchiveScreen(showBack: true),
      ),
    );
  }

  Future<void> _showPremiumLock() async {
    if (!mounted) return;
    final t = AppStrings.current;
    final palette = context.palette;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(
            t.premiumLockedTitle,
            style: AppTheme.body.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: SubscriptionPromptBody(
            message: t.premiumLockedBody,
            style: AppTheme.body.copyWith(
              fontSize: 13.5,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(t.premiumLockedDismiss),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                if (!await suggestSignInBeforePurchase(context) || !mounted) {
                  return;
                }
                await runMonthlySubscription(context);
              },
              child: Text(
                t.premiumLockedCta,
                style: AppTheme.body.copyWith(
                  fontWeight: FontWeight.w900,
                  color: palette.accent,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _toggleHeart({
    required Quote quote,
    required String categoryTitle,
    required String subTitle,
  }) {
    unawaited(_dismissArchiveHint());
    final t = AppStrings.current;
    final nowSaved = archiveController.toggle(
      id: quote.id,
      text: quote.text,
      categoryId: widget.mainCategory.id,
      categoryTitle: categoryTitle,
      subCategoryId: widget.subCategory.id,
      subCategoryTitle: subTitle,
      author: quote.author,
    );
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nowSaved ? t.savedToArchive : t.removedFromArchive,
          style: AppTheme.body.copyWith(color: Colors.white),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        duration: nowSaved
            ? const Duration(seconds: 2)
            : const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        localeController,
        archiveController,
        visualStyleController,
        themeController,
        QuoteBackgrounds.selected,
      ]),
      builder: (context, _) {
        final t = AppStrings.current;
        final title = t.subCategoryTitle(widget.subCategory.id);
        final source = _sourceQuotes();
        _syncOrder(source);
        final quotes = _order;
        final categoryTitle = t.mainCategoryTitle(widget.mainCategory.id);
        final topInset = MediaQuery.paddingOf(context).top;
        final pickedBackground = QuoteBackgrounds.assetFor();
        final backgroundAsset = QuoteBackgrounds.displayAsset(
          pickedBackground,
          themeController.palette.id,
        );
        final clean = visualStyleController.isClean;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark,
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                // Captured area: background + quote (no header)
                RepaintBoundary(
                  key: _shareKey,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          backgroundAsset,
                          key: ValueKey(backgroundAsset),
                          fit: BoxFit.cover,
                          alignment: Alignment.center,
                          filterQuality: clean
                              ? FilterQuality.medium
                              : FilterQuality.none,
                          isAntiAlias: clean,
                          gaplessPlayback: true,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                color: clean
                                    ? const Color(0xFFF3EDE4)
                                    : const Color(0xFFE8F1FF),
                              ),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.only(top: topInset + 48),
                        child: quotes.isEmpty
                            ? Center(
                                child: Text(
                                  t.noQuotes,
                                  style: AppTheme.body.copyWith(
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            : PageView.builder(
                                controller: _pageController,
                                scrollDirection: Axis.vertical,
                                itemCount: quotes.length,
                                onPageChanged: (index) {
                                  setState(() => _page = index);
                                },
                                itemBuilder: (context, index) {
                                  return _QuotePage(quote: quotes[index]);
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                // Header overlay — not included in share image
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const AppPixelIcon(
                              AppGlyph.chevronLeft,
                              size: 20,
                              color: AppColors.ink,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              style: AppTheme.body.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                              ),
                            ),
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                    ),
                  ),
                ),
                // Three round buttons of one size: the menu bottom left, the paw
                // (favorite) above the share button bottom right. Icons only; the
                // quote keeps the middle of the screen.
                Positioned(
                  left: 16,
                  bottom: 24,
                  child: SafeArea(
                    top: false,
                    child: _ReaderMenuButton(
                      label: t.readerMenu,
                      onTap: () => _openReaderMenu(context, pickedBackground),
                    ),
                  ),
                ),
                if (quotes.isNotEmpty)
                  Positioned(
                    right: 16,
                    bottom: 24,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              _RoundAction(
                                label: t.favorite,
                                onTap: () {
                                  final quote =
                                      quotes[_page.clamp(0, quotes.length - 1)];
                                  _toggleHeart(
                                    quote: quote,
                                    categoryTitle: categoryTitle,
                                    subTitle: title,
                                  );
                                },
                                child: HamfootIcon(
                                  size: 26,
                                  active: archiveController.contains(
                                    quotes[_page.clamp(0, quotes.length - 1)].id,
                                  ),
                                ),
                              ),
                              if (_showArchiveHint)
                                const Positioned(
                                  right: 0,
                                  bottom: 58,
                                  child: _ArchivePawHint(),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _RoundAction(
                            label: t.share,
                            onTap: _sharing ? null : _shareImage,
                            child: const AppPixelIcon(
                              AppGlyph.share,
                              size: 22,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuotePage extends StatelessWidget {
  const _QuotePage({required this.quote});

  final Quote quote;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 140),
      child: Column(
        children: [
          const Spacer(flex: 2),
          Text(
            quote.text,
            textAlign: TextAlign.center,
            style: AppTheme.body.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.55,
              color: AppColors.ink,
            ),
          ),
          if (quote.author.trim().isNotEmpty) ...[
            const SizedBox(height: 22),
            Text(
              '- ${quote.author}',
              textAlign: TextAlign.center,
              style: AppTheme.body.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}

class _ReaderMenuButton extends StatelessWidget {
  const _ReaderMenuButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _RoundAction(
      label: label,
      onTap: onTap,
      child: const AppPixelIcon(AppGlyph.menu, size: 20, color: AppColors.ink),
    );
  }
}

/// One round icon button of the reader (menu, favorite, share): same size,
/// same white disc, the icon exactly in the middle.
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.child,
    required this.label,
    required this.onTap,
  });

  static const size = 48.0;

  final Widget child;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: onTap == null ? 0.5 : 0.82),
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Tooltip(
          message: label,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// First-time tip floating above the paw, with a caret pointing at it.
class _ArchivePawHint extends StatefulWidget {
  const _ArchivePawHint();

  @override
  State<_ArchivePawHint> createState() => _ArchivePawHintState();
}

class _ArchivePawHintState extends State<_ArchivePawHint>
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
    return AnimatedBuilder(
      animation: Listenable.merge([_bounce, localeController]),
      builder: (context, _) {
        return Transform.translate(
          offset: Offset(0, -5 * _bounce.value),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            // The paw sits at the right edge: the tip hangs over its middle.
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              DecoratedBox(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Text(
                    AppStrings.current.archivePawHint,
                    textAlign: TextAlign.center,
                    style: AppTheme.body.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: palette.accent,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(right: (_RoundAction.size - 14) / 2),
                child: CustomPaint(
                  size: const Size(14, 8),
                  painter: _HintCaretPainter(color: palette.accent),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HintCaretPainter extends CustomPainter {
  const _HintCaretPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = Colors.white;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, fill);
    // Cover the top edge so it blends into the bubble border.
    canvas.drawLine(
      const Offset(1, 0),
      Offset(size.width - 1, 0),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2,
    );
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _HintCaretPainter oldDelegate) =>
      oldDelegate.color != color;
}
