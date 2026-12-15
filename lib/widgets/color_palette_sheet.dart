import 'package:flutter/material.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/theme/style_text_scale.dart';
import 'package:quotation/widgets/pixel_color_tile.dart';

/// Floating colour board. Each tap applies through [onChanged]; drag the
/// panel to move it; tap outside or the × to close.
Future<int?> showColorPaletteSheet(
  BuildContext context, {
  required int initialArgb,
  required ValueChanged<int> onChanged,
  bool allowTransparent = false,
  String? title,
  bool pixelStyle = false,
  String? transparentHint,
}) {
  return showGeneralDialog<int>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.16),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, animation, secondary) {
      return _DraggableColorPalette(
        initialArgb: initialArgb,
        onChanged: onChanged,
        allowTransparent: allowTransparent,
        title: title,
        pixelStyle: pixelStyle,
        transparentHint: transparentHint,
      );
    },
    transitionBuilder: (ctx, animation, secondary, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}

class _DraggableColorPalette extends StatefulWidget {
  const _DraggableColorPalette({
    required this.initialArgb,
    required this.onChanged,
    required this.allowTransparent,
    this.title,
    this.pixelStyle = false,
    this.transparentHint,
  });

  /// Tutorial: the "투명" row is outlined with this line under it until
  /// the clear colour is picked.
  final String? transparentHint;

  final int initialArgb;
  final ValueChanged<int> onChanged;
  final bool allowTransparent;
  final String? title;
  final bool pixelStyle;

  @override
  State<_DraggableColorPalette> createState() => _DraggableColorPaletteState();
}

class _DraggableColorPaletteState extends State<_DraggableColorPalette> {
  late int _selected;
  late bool _hinting = widget.transparentHint != null;
  Offset? _offset;
  Size _panel = Size.zero;

  /// Soft pastel rows for pixel widget bg (incl. cream tones from reference).
  static const _pixelPresetRows = <List<int>>[
    kPixelCreamShades,
    [
      0xFFFFFFFF,
      0xFFFFF3E8,
      0xFFFFE4EC,
      0xFFFFD6E8,
      0xFFF8BBD0,
      0xFFF48FB1,
      0xFFF26B8A,
      0xFFE85A7A,
    ],
    [
      0xFFE8F5E9,
      0xFFC8E6C9,
      0xFFA5D6A7,
      0xFFC8F0E0,
      0xFF81C784,
      0xFF66BB6A,
      0xFF43A047,
      0xFF2E7D32,
    ],
    [
      0xFFE3F2FD,
      0xFFBBDEFB,
      0xFFD4E5FF,
      0xFF90CAF9,
      0xFF64B5F6,
      0xFF42A5F5,
      0xFF1E88E5,
      0xFF1565C0,
    ],
    [
      0xFFF3E5F5,
      0xFFE1BEE7,
      0xFFCE93D8,
      0xFFBA68C8,
      0xFFAB47BC,
      0xFF8E24AA,
      0xFF6A1B9A,
      0xFF4A148C,
    ],
    [
      0xFFFFF8E1,
      0xFFFFECB3,
      0xFFFFE082,
      0xFFFFD54F,
      0xFFFFCA28,
      0xFFFFB300,
      0xFFFFA000,
      0xFFFF6F00,
    ],
    [
      0xFFEFEBE9,
      0xFFD7CCC8,
      0xFFBCAAA4,
      0xFFA1887F,
      0xFF8D6E63,
      0xFF6D4C41,
      0xFF5D4037,
      0xFF3E2723,
    ],
    [
      0xFFFAFAFA,
      0xFFEEEEEE,
      0xFFE0E0E0,
      0xFFBDBDBD,
      0xFF9E9E9E,
      0xFF757575,
      0xFF616161,
      0xFF212121,
    ],
  ];

  static const _presetRows = <List<int>>[
    [
      0xFFFFFFFF,
      0xFFF5F5F5,
      0xFFECEFF1,
      0xFFCFD8DC,
      0xFF90A4AE,
      0xFF546E7A,
      0xFF37474F,
      0xFF212121,
    ],
    [
      0xFFFFEBEE,
      0xFFFFCDD2,
      0xFFEF9A9A,
      0xFFE57373,
      0xFFF44336,
      0xFFD32F2F,
      0xFFB71C1C,
      0xFF880E4F,
    ],
    [
      0xFFFCE4EC,
      0xFFF8BBD0,
      0xFFF48FB1,
      0xFFF06292,
      0xFFE91E63,
      0xFFC2185B,
      0xFFAD1457,
      0xFFF26B8A,
    ],
    [
      0xFFF3E5F5,
      0xFFE1BEE7,
      0xFFCE93D8,
      0xFFBA68C8,
      0xFF9C27B0,
      0xFF7B1FA2,
      0xFF4A148C,
      0xFF311B92,
    ],
    [
      0xFFE8EAF6,
      0xFFC5CAE9,
      0xFF9FA8DA,
      0xFF7986CB,
      0xFF3F51B5,
      0xFF303F9F,
      0xFF1A237E,
      0xFF0D47A1,
    ],
    [
      0xFFE3F2FD,
      0xFFBBDEFB,
      0xFF90CAF9,
      0xFF64B5F6,
      0xFF2196F3,
      0xFF1976D2,
      0xFF1565C0,
      0xFF0D47A1,
    ],
    [
      0xFFE0F7FA,
      0xFFB2EBF2,
      0xFF80DEEA,
      0xFF4DD0E1,
      0xFF00BCD4,
      0xFF0097A7,
      0xFF006064,
      0xFF004D40,
    ],
    [
      0xFFE8F5E9,
      0xFFC8E6C9,
      0xFFA5D6A7,
      0xFF81C784,
      0xFF4CAF50,
      0xFF388E3C,
      0xFF2E7D32,
      0xFF1B5E20,
    ],
    [
      0xFFFFF8E1,
      0xFFFFECB3,
      0xFFFFE082,
      0xFFFFD54F,
      0xFFFFC107,
      0xFFFFA000,
      0xFFFF6F00,
      0xFFE65100,
    ],
    [
      0xFFFFF3E0,
      0xFFFFE0B2,
      0xFFFFCC80,
      0xFFFFB74D,
      0xFFFF9800,
      0xFFF57C00,
      0xFFE65100,
      0xFFBF360C,
    ],
    [
      0xFFEFEBE9,
      0xFFD7CCC8,
      0xFFBCAAA4,
      0xFFA1887F,
      0xFF795548,
      0xFF5D4037,
      0xFF4E342E,
      0xFF3E2723,
    ],
  ];

  @override
  void initState() {
    super.initState();
    _selected = widget.initialArgb;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _offset != null) return;
      final media = MediaQuery.of(context);
      final pad = media.padding;
      final screen = media.size;
      final w = (screen.width - 32).clamp(260.0, 340.0);
      setState(() {
        _offset = Offset(
          ((screen.width - w) / 2).clamp(pad.left + 8, screen.width),
          (screen.height - pad.bottom - 340).clamp(pad.top + 8, screen.height),
        );
      });
    });
  }

  void _pick(int argb, {required bool transparent}) {
    final tutorialDone = transparent && _hinting;
    if (tutorialDone) setState(() => _hinting = false);
    final value = transparent ? 0x00000000 : argb;
    setState(() => _selected = value);
    widget.onChanged(value);
    // Tutorial: the clear colour is picked, back to the canvas for the
    // next step.
    if (tutorialDone) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) Navigator.pop(context, value);
      });
    }
  }

  Offset _clamp(Offset raw, Size screen, EdgeInsets pad) {
    final pw = _panel.width > 0 ? _panel.width : 300.0;
    final ph = _panel.height > 0 ? _panel.height : 280.0;
    final maxX = (screen.width - pw - pad.right).clamp(pad.left, screen.width);
    final maxY = (screen.height - ph - pad.bottom).clamp(
      pad.top,
      screen.height,
    );
    return Offset(raw.dx.clamp(pad.left, maxX), raw.dy.clamp(pad.top, maxY));
  }

  Widget _swatch(int argb, {required bool transparent}) {
    final selected = transparent
        ? (_selected & 0xFF000000) == 0
        : _selected == argb ||
              ((_selected & 0x00FFFFFF) == (argb & 0x00FFFFFF) &&
                  (_selected & 0xFF000000) != 0);
    if (widget.pixelStyle) {
      return PixelColorTile(
        argb: argb,
        selected: selected,
        transparent: transparent,
        onTap: () => _pick(argb, transparent: transparent),
      );
    }
    final fill = transparent ? Colors.transparent : Color(argb);
    final needsRing = !transparent && Color(argb).computeLuminance() > 0.88;
    return GestureDetector(
      onTap: () => _pick(argb, transparent: transparent),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          // No white outer ring — only a thin grey for near-white swatches,
          // and an accent ring when selected.
          border: Border.all(
            color: selected
                ? const Color(0xFF2C3340)
                : needsRing
                ? const Color(0xFFD0D5DE)
                : Colors.transparent,
            width: selected ? 2.5 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: transparent ? CustomPaint(painter: _CheckerPainter()) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final media = MediaQuery.of(context);
    final pad = media.padding;
    final screen = media.size;
    final rows = widget.pixelStyle ? _pixelPresetRows : _presetRows;
    final origin =
        _offset ??
        Offset(
          ((screen.width - 300) / 2).clamp(pad.left + 8, screen.width),
          (screen.height - pad.bottom - 340).clamp(pad.top + 8, screen.height),
        );

    final panel = Material(
      color: widget.pixelStyle ? const Color(0xFFFFF8F0) : Colors.white,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(widget.pixelStyle ? 6 : 18),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: 260,
          maxWidth: (screen.width - 32).clamp(260.0, 340.0),
          maxHeight: screen.height * (widget.pixelStyle ? 0.55 : 0.48),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle + title + close.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) {
                  setState(() {
                    _offset = _clamp(_offset! + d.delta, screen, pad);
                  });
                },
                child: Row(
                  children: [
                    const Icon(
                      Icons.drag_indicator_rounded,
                      size: 20,
                      color: Color(0xFFB0B8C6),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        widget.title ?? t.ddayDecoratePickColor,
                        style: AppTheme.body.copyWith(
                          fontFamily: widget.pixelStyle ? 'Galmuri' : null,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF2C3340),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: () => Navigator.pop(context, _selected),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: Color(0xFF8A94A6),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.allowTransparent) ...[
                const SizedBox(height: 4),
                Container(
                  padding: _hinting
                      ? const EdgeInsets.fromLTRB(6, 6, 10, 6)
                      : EdgeInsets.zero,
                  decoration: _hinting
                      ? BoxDecoration(
                          color: const Color(0xFFEAF1FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF5B8DEF),
                            width: 2,
                          ),
                        )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _swatch(0x00000000, transparent: true),
                          const SizedBox(width: 8),
                          Text(
                            t.ddayDecorateTransparent,
                            style: AppTheme.body.copyWith(
                              fontFamily: widget.pixelStyle ? 'Galmuri' : null,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF5B6B8C),
                            ),
                          ),
                        ],
                      ),
                      if (_hinting) ...[
                        const SizedBox(height: 4),
                        Text(
                          widget.transparentHint!,
                          style: AppTheme.body.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF5B8DEF),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    children: [
                      for (final row in rows) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final c in row)
                              _swatch(c | 0xFF000000, transparent: false),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final measured = MeasureSize(
      onChange: (size) {
        if (size == _panel) return;
        setState(() {
          _panel = size;
          _offset = _clamp(_offset ?? origin, screen, pad);
        });
      },
      child: widget.pixelStyle
          ? StyleTextScale.pixelOnly(context, panel)
          : panel,
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned(left: origin.dx, top: origin.dy, child: measured),
        ],
      ),
    );
  }
}

/// Reports child size once laid out (for clamping the floating panel).
class MeasureSize extends StatefulWidget {
  const MeasureSize({super.key, required this.onChange, required this.child});

  final ValueChanged<Size> onChange;
  final Widget child;

  @override
  State<MeasureSize> createState() => _MeasureSizeState();
}

class _MeasureSizeState extends State<MeasureSize> {
  Size? _last;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = context.size;
      if (size == null || size == _last) return;
      _last = size;
      widget.onChange(size);
    });
    return widget.child;
  }
}

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const n = 4;
    final cell = size.width / n;
    final light = Paint()..color = const Color(0xFFE8E8E8);
    final dark = Paint()..color = const Color(0xFFBDBDBD);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5),
          ((x + y).isEven) ? light : dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Rainbow disc used as the "more colours" control — no white outer ring.
class RainbowPaletteButton extends StatelessWidget {
  const RainbowPaletteButton({
    super.key,
    this.onTap,
    this.size = 36,
    this.selected = false,
  });

  final VoidCallback? onTap;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final disc = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const SweepGradient(
          colors: [
            Color(0xFFE53935),
            Color(0xFFFFB300),
            Color(0xFFFDD835),
            Color(0xFF43A047),
            Color(0xFF1E88E5),
            Color(0xFF5E35B1),
            Color(0xFFD81B60),
            Color(0xFFE53935),
          ],
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
    );
    if (onTap == null) return disc;
    return GestureDetector(onTap: onTap, child: disc);
  }
}
