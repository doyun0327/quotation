import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';

/// "Select only the person": a box over the photo the user moves and
/// resizes. Pops the box as fractions (0..1) of the photo, or null.
class PersonCropScreen extends StatefulWidget {
  const PersonCropScreen({super.key, required this.photo});

  final Uint8List photo;

  @override
  State<PersonCropScreen> createState() => _PersonCropScreenState();
}

class _PersonCropScreenState extends State<PersonCropScreen> {
  Size? _imageSize;

  /// The box in fractions of the photo.
  Rect _box = const Rect.fromLTWH(0.15, 0.05, 0.7, 0.9);
  static const _minSide = 0.12;
  static const _handle = 28.0;

  @override
  void initState() {
    super.initState();
    _readSize();
  }

  Future<void> _readSize() async {
    final codec = await ui.instantiateImageCodec(widget.photo);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() => _imageSize = Size(frame.image.width.toDouble(), frame.image.height.toDouble()));
    frame.image.dispose();
  }

  Rect _clamp(Rect r) {
    var w = r.width.clamp(_minSide, 1.0);
    var h = r.height.clamp(_minSide, 1.0);
    final l = r.left.clamp(0.0, 1.0 - w);
    final t = r.top.clamp(0.0, 1.0 - h);
    return Rect.fromLTWH(l, t, w, h);
  }

  void _drag(Offset delta, Size shown, {bool left = false, bool top = false, bool right = false, bool bottom = false}) {
    final dx = delta.dx / shown.width, dy = delta.dy / shown.height;
    var r = _box;
    final move = !left && !top && !right && !bottom;
    if (move) {
      r = r.shift(Offset(dx, dy));
      r = Rect.fromLTWH(r.left.clamp(0.0, 1.0 - r.width), r.top.clamp(0.0, 1.0 - r.height), r.width, r.height);
    } else {
      var l = r.left, t = r.top, rr = r.right, b = r.bottom;
      if (left) l = (l + dx).clamp(0.0, rr - _minSide);
      if (right) rr = (rr + dx).clamp(l + _minSide, 1.0);
      if (top) t = (t + dy).clamp(0.0, b - _minSide);
      if (bottom) b = (b + dy).clamp(t + _minSide, 1.0);
      r = Rect.fromLTRB(l, t, rr, b);
    }
    setState(() => _box = _clamp(r));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final accent = context.palette.accent;
    return Scaffold(
      backgroundColor: const Color(0xFF1D2129),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1D2129),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(t.myCharacterCropTitle, style: AppTheme.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                t.myCharacterCropHint,
                textAlign: TextAlign.center,
                style: AppTheme.body.copyWith(color: Colors.white70, fontSize: 13, height: 1.5),
              ),
            ),
            Expanded(
              child: _imageSize == null
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(builder: (context, c) {
                      final img = _imageSize!;
                      final scale = (c.maxWidth / img.width).clamp(0.0, c.maxHeight / img.height);
                      final shown = Size(img.width * scale, img.height * scale);
                      final box = Rect.fromLTWH(_box.left * shown.width, _box.top * shown.height,
                          _box.width * shown.width, _box.height * shown.height);
                      Widget corner(Alignment a, {bool l = false, bool t = false, bool r = false, bool b = false}) {
                        return Positioned(
                          left: (a.x < 0 ? box.left : box.right) - _handle / 2,
                          top: (a.y < 0 ? box.top : box.bottom) - _handle / 2,
                          width: _handle,
                          height: _handle,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (d) => _drag(d.delta, shown, left: l, top: t, right: r, bottom: b),
                            child: Center(
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(color: accent, width: 3),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      return Center(
                        child: SizedBox(
                          width: shown.width,
                          height: shown.height,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(child: Image.memory(widget.photo, fit: BoxFit.fill)),
                              // Dim everything outside the box.
                              Positioned.fill(
                                child: CustomPaint(painter: _DimPainter(box)),
                              ),
                              Positioned.fromRect(
                                rect: box,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanUpdate: (d) => _drag(d.delta, shown),
                                  child: Container(
                                    decoration: BoxDecoration(border: Border.all(color: accent, width: 2.5)),
                                  ),
                                ),
                              ),
                              corner(Alignment.topLeft, l: true, t: true),
                              corner(Alignment.topRight, r: true, t: true),
                              corner(Alignment.bottomLeft, l: true, b: true),
                              corner(Alignment.bottomRight, r: true, b: true),
                            ],
                          ),
                        ),
                      );
                    }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(t.myCharacterCropCancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _imageSize == null ? null : () => Navigator.of(context).pop(_box),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(t.myCharacterCropDone, style: AppTheme.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DimPainter extends CustomPainter {
  _DimPainter(this.box);
  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(box);
    canvas.drawPath(path, Paint()..color = AppColors.ink.withValues(alpha: 0.6));
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.box != box;
}
