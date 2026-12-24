import 'package:flutter/widgets.dart';

/// The polaroid theme's outer grey frame, drawn in code so it follows the
/// widget's own rounded corners (a frame baked into the picture is square
/// and the corners cut it off). The picture itself has no outer frame.
class PolaroidFrame extends StatelessWidget {
  const PolaroidFrame({super.key, required this.radius});

  /// Corner radius of the widget the frame sits in.
  final double radius;

  static const String asset =
      'assets/images/widgetbackground/widget_pastel_11.webp';

  static bool isFramed(String? path) => path != null && path.endsWith(asset);

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(child: CustomPaint(painter: _FramePainter(radius)));
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.radius);
  final double radius;

  // About 10px of the 1100x514 picture (the old baked frame was 16).
  static const _color = Color(0xFFCFC6BF);

  @override
  void paint(Canvas canvas, Size size) {
    final bx = size.width * 10 / 1100;
    final by = size.height * 10 / 514;
    final inner = Rect.fromLTRB(bx, by, size.width - bx, size.height - by);
    // Concentric with the widget's corner, so the band keeps its width
    // all the way round.
    final r = (radius - (bx + by) / 2).clamp(0.0, double.infinity);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(inner, Radius.circular(r)));
    canvas.drawPath(path, Paint()..color = _color);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.radius != radius;
}
