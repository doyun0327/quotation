import 'package:flutter/material.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/widgets/film_look.dart';

/// One background in the picker, in the widget's own shape so nothing is cut.
class TogetherBgTile extends StatelessWidget {
  const TogetherBgTile({
    super.key,
    required this.theme,
    required this.width,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  /// Width : height of the home widget card.
  static const ratio = 1100 / 514;

  final TogetherBgTheme theme;
  final double width;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    final cacheWidth = (width * MediaQuery.devicePixelRatioOf(context)).round();
    Widget picture(String asset) => Image.asset(
      asset,
      fit: BoxFit.fill,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      filterQuality: FilterQuality.none,
      isAntiAlias: false,
    );
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: width,
          height: width / ratio,
          decoration: BoxDecoration(
            color: const Color(0xFFE8EEF6),
            borderRadius: BorderRadius.circular(12),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : Colors.transparent,
              width: 3,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (theme.isNone)
                Center(
                  child: Text(
                    AppStrings.current.ddayDecorateBgNone,
                    style: AppTheme.body.copyWith(
                      fontFamily: 'Galmuri',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF5B6B8C),
                    ),
                  ),
                )
              else
                Opacity(
                  // Subscribers only: faded so it reads as unavailable.
                  opacity: locked ? 0.22 : 1,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      picture(theme.assetPath),
                      // The film photo's light leak is a picture of its own.
                      if (FilmLook.isOn(theme.assetPath))
                        picture(FilmLook.overlay),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 파스텔 / 테마.
class TogetherBgTabs extends StatelessWidget {
  const TogetherBgTabs({super.key, required this.tab, required this.onChanged});

  final TogetherBgTab tab;
  final ValueChanged<TogetherBgTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final accent = context.palette.accent;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final value in TogetherBgTab.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Semantics(
              button: true,
              selected: tab == value,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(value),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: tab == value ? accent : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: tab == value ? accent : const Color(0xFFE4ECF7),
                    ),
                  ),
                  child: Text(
                    value == TogetherBgTab.pastel
                        ? t.ddayDecorateBgTabPastel
                        : t.ddayDecorateBgTabTheme,
                    style: AppTheme.body.copyWith(
                      fontFamily: 'Galmuri',
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: tab == value ? Colors.white : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
