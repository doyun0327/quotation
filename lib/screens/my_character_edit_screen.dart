import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quotation/data/my_character_controller.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';

enum _Tool { pen, eraser, picker }

/// Pixel editor for one of the user's photo characters (160x160 cells).
///
/// Locked, here and again on the server (edit_my_character): the face and
/// ears (the same keep mask the generator uses) and the height (nothing is
/// painted above the picture's top row or below its bottom row).
class MyCharacterEditScreen extends StatefulWidget {
  const MyCharacterEditScreen({
    super.key,
    required this.characterId,
    required this.path,
  });

  final String characterId;

  /// The downloaded 640x640 PNG.
  final String path;

  @override
  State<MyCharacterEditScreen> createState() => _MyCharacterEditScreenState();
}

class _MyCharacterEditScreenState extends State<MyCharacterEditScreen> {
  static const int grid = 160;
  static const String _keepAsset = 'assets/images/my_character/keep_grid.png';

  Uint8List? _cells; // RGBA, grid*grid*4
  Uint8List? _original;
  Uint8List? _keep; // 1 = locked cell
  int _top = 0;
  int _bottom = grid; // exclusive
  ui.Image? _image;

  /// Colours taken from the picture, shown in the full palette sheet.
  List<Color> _imageColors = const [];

  _Tool _tool = _Tool.pen;
  Color _color = const Color(0xFFE53935);

  /// Fixed rainbow strip on the editor (red → violet).
  static const _quickColors = <Color>[
    Color(0xFFE53935), // 빨
    Color(0xFFFB8C00), // 주
    Color(0xFFFDD835), // 노
    Color(0xFF43A047), // 초
    Color(0xFF1E88E5), // 파
    Color(0xFF3949AB), // 남
    Color(0xFF8E24AA), // 보
  ];

  /// Extra colours for the pixel palette board (not in the quick strip).
  static const _boardColors = <Color>[
    Color(0xFF000000),
    Color(0xFF2C3340),
    Color(0xFF5C6570),
    Color(0xFF9AA3AF),
    Color(0xFFDCE4F0),
    Color(0xFFFFFFFF),
    Color(0xFF5D4037),
    Color(0xFF8D6E63),
    Color(0xFFBCAAA4),
    Color(0xFFE0A890),
    Color(0xFFF5C6A5),
    Color(0xFFFFE0BD),
    Color(0xFFC62828),
    Color(0xFFEF6C00),
    Color(0xFFF9A825),
    Color(0xFF2E7D32),
    Color(0xFF1565C0),
    Color(0xFF283593),
    Color(0xFF6A1B9A),
    Color(0xFFAD1457),
    Color(0xFFFFCDD2),
    Color(0xFFFFE0B2),
    Color(0xFFFFF9C4),
    Color(0xFFC8E6C9),
    Color(0xFFBBDEFB),
    Color(0xFFC5CAE9),
    Color(0xFFE1BEE7),
    Color(0xFFF8BBD0),
    Color(0xFF80CBC4),
    Color(0xFFFFAB91),
  ];

  final List<Uint8List> _undo = [];
  final List<Uint8List> _redo = [];
  bool get _dirty =>
      _cells != null && _original != null && !_sameBytes(_cells!, _original!);

  // View: scale and offset of the picture inside the canvas box.
  double _scale = 1;
  Offset _offset = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;
  Size _box = Size.zero;

  /// The drawn figure in cells; the first view is zoomed onto it.
  Rect? _figure;
  bool _fitted = false;

  // Drawing state for one stroke.
  bool _drawing = false;
  bool _zooming = false;
  Uint8List? _strokeStart;
  (int, int)? _lastCell;
  bool _lockedWarned = false;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<Uint8List> _rgba(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = img.width, h = img.height;
    img.dispose();
    codec.dispose();
    final src = data!.buffer.asUint8List();
    // One pixel per cell: the centre of each block.
    final out = Uint8List(grid * grid * 4);
    for (var y = 0; y < grid; y++) {
      final sy = ((y + 0.5) * h / grid).floor();
      for (var x = 0; x < grid; x++) {
        final sx = ((x + 0.5) * w / grid).floor();
        final s = (sy * w + sx) * 4;
        final d = (y * grid + x) * 4;
        if (src[s + 3] >= 128) {
          out[d] = src[s];
          out[d + 1] = src[s + 1];
          out[d + 2] = src[s + 2];
          out[d + 3] = 255;
        }
      }
    }
    return out;
  }

  Future<void> _load() async {
    final cells = await _rgba(await File(widget.path).readAsBytes());
    final keepRgba = await _rgba(
      (await rootBundle.load(_keepAsset)).buffer.asUint8List(),
    );
    final keep = Uint8List(grid * grid);
    for (var i = 0; i < grid * grid; i++) {
      keep[i] = keepRgba[i * 4] > 127 ? 1 : 0;
    }
    var top = grid, bottom = 0, left = grid, right = 0;
    final counts = <int, int>{};
    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < grid; x++) {
        final d = (y * grid + x) * 4;
        if (cells[d + 3] == 0) continue;
        if (y < top) top = y;
        if (y + 1 > bottom) bottom = y + 1;
        if (x < left) left = x;
        if (x + 1 > right) right = x + 1;
        final argb =
            0xFF000000 | (cells[d] << 16) | (cells[d + 1] << 8) | cells[d + 2];
        counts[argb] = (counts[argb] ?? 0) + 1;
      }
    }
    // The picture's own colours, most used first (at most 30), shown from
    // dark to light.
    final common =
        (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .take(30)
            .map((e) => Color(e.key))
            .toList()
          ..sort(
            (a, b) => a.computeLuminance().compareTo(b.computeLuminance()),
          );
    if (!mounted) return;
    setState(() {
      _cells = cells;
      _original = Uint8List.fromList(cells);
      _keep = keep;
      _top = top == grid ? 0 : top;
      _bottom = bottom == 0 ? grid : bottom;
      _imageColors = common;
      _figure = right > left
          ? Rect.fromLTRB(
              left.toDouble(),
              _top.toDouble(),
              right.toDouble(),
              _bottom.toDouble(),
            )
          : null;
    });
    _render();
  }

  void _render() {
    final cells = _cells;
    if (cells == null) return;
    ui.decodeImageFromPixels(
      Uint8List.fromList(cells),
      grid,
      grid,
      ui.PixelFormat.rgba8888,
      (img) {
        if (!mounted) {
          img.dispose();
          return;
        }
        setState(() {
          _image?.dispose();
          _image = img;
        });
      },
    );
  }

  // ------------------------------------------------------------ editing
  (int, int)? _cellAt(Offset local) {
    final side = _box.shortestSide;
    if (side == 0) return null;
    final p = (local - _offset) / _scale;
    final cell = side / grid;
    final x = (p.dx / cell).floor();
    final y = (p.dy / cell).floor();
    if (x < 0 || y < 0 || x >= grid || y >= grid) return null;
    return (x, y);
  }

  /// Paints one cell; false when it is locked.
  bool _apply(int x, int y) {
    final cells = _cells!, keep = _keep!;
    final i = y * grid + x;
    if (keep[i] == 1) return false;
    final d = i * 4;
    if (_tool == _Tool.eraser) {
      cells[d] = cells[d + 1] = cells[d + 2] = cells[d + 3] = 0;
      return true;
    }
    if (y < _top || y >= _bottom) return false; // height stays
    final c = _color.toARGB32();
    cells[d] = (c >> 16) & 0xFF;
    cells[d + 1] = (c >> 8) & 0xFF;
    cells[d + 2] = c & 0xFF;
    cells[d + 3] = 255;
    return true;
  }

  void _paintLine((int, int) a, (int, int) b) {
    // Bresenham, so a quick stroke leaves no gaps.
    var (x0, y0) = a;
    final (x1, y1) = b;
    final dx = (x1 - x0).abs(), sx = x0 < x1 ? 1 : -1;
    final dy = -(y1 - y0).abs(), sy = y0 < y1 ? 1 : -1;
    var err = dx + dy;
    var lockedHit = false;
    while (true) {
      if (!_apply(x0, y0) && _keep![y0 * grid + x0] == 1) lockedHit = true;
      if (x0 == x1 && y0 == y1) break;
      final e2 = 2 * err;
      if (e2 >= dy) {
        err += dy;
        x0 += sx;
      }
      if (e2 <= dx) {
        err += dx;
        y0 += sy;
      }
    }
    if (lockedHit && !_lockedWarned) {
      _lockedWarned = true;
      _toast(AppStrings.current.myCharacterEditLocked);
    }
  }

  void _pick((int, int) cell) {
    final d = (cell.$2 * grid + cell.$1) * 4;
    final cells = _cells!;
    if (cells[d + 3] == 0) return;
    setState(() {
      _color = Color.fromARGB(255, cells[d], cells[d + 1], cells[d + 2]);
      _tool = _Tool.pen;
    });
  }

  void _beginStroke(Offset local) {
    final cell = _cellAt(local);
    if (cell == null || _cells == null) return;
    if (_tool == _Tool.picker) {
      _pick(cell);
      return;
    }
    _drawing = true;
    _lockedWarned = false;
    _strokeStart = Uint8List.fromList(_cells!);
    _lastCell = cell;
    _paintLine(cell, cell);
    _render();
  }

  void _continueStroke(Offset local) {
    if (!_drawing) return;
    final cell = _cellAt(local);
    if (cell == null) return;
    if (cell != _lastCell) {
      _paintLine(_lastCell!, cell);
      _lastCell = cell;
      _render();
    }
  }

  void _endStroke() {
    if (!_drawing) return;
    _drawing = false;
    final before = _strokeStart;
    _strokeStart = null;
    _lastCell = null;
    if (before != null && !_sameBytes(before, _cells!)) {
      setState(() {
        _undo.add(before);
        if (_undo.length > 60) _undo.removeAt(0);
        _redo.clear();
      });
    }
  }

  void _cancelStroke() {
    if (!_drawing) return;
    _drawing = false;
    if (_strokeStart != null) {
      _cells = _strokeStart;
      _render();
    }
    _strokeStart = null;
    _lastCell = null;
  }

  void _undoStep() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(Uint8List.fromList(_cells!));
      _cells = _undo.removeLast();
    });
    _render();
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(Uint8List.fromList(_cells!));
      _cells = _redo.removeLast();
    });
    _render();
  }

  void _reset() {
    if (!_dirty) return;
    setState(() {
      _undo.add(Uint8List.fromList(_cells!));
      _redo.clear();
      _cells = Uint8List.fromList(_original!);
    });
    _render();
  }

  // ------------------------------------------------------------ gestures
  void _onScaleStart(ScaleStartDetails d) {
    if (d.pointerCount >= 2) {
      _zooming = true;
      _startZoom(d.localFocalPoint);
    } else {
      _zooming = false;
      _beginStroke(d.localFocalPoint);
    }
  }

  void _startZoom(Offset focal) {
    _startScale = _scale;
    _startOffset = _offset;
    _startFocal = focal;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount >= 2) {
      if (!_zooming) {
        // A second finger came down mid-stroke: it was a zoom after all.
        _cancelStroke();
        _zooming = true;
        _startZoom(d.localFocalPoint);
        return;
      }
      final scale = (_startScale * d.scale).clamp(1.0, 10.0);
      // Keep the point under the fingers where it was.
      final focusInPicture = (_startFocal - _startOffset) / _startScale;
      setState(() {
        _scale = scale;
        _offset = _clampOffset(d.localFocalPoint - focusInPicture * scale);
      });
      return;
    }
    if (!_zooming) _continueStroke(d.localFocalPoint);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_zooming) {
      if (d.pointerCount == 0) _zooming = false;
      return;
    }
    _endStroke();
  }

  /// The figure fills most of the box at first (the picture's own margins
  /// are wide), centred.
  void _fitToFigure() {
    final f = _figure;
    final side = _box.shortestSide;
    if (f == null || side == 0) return;
    _fitted = true;
    final scale = (grid / (math.max(f.width, f.height) + 12)).clamp(1.0, 10.0);
    final cell = side / grid;
    final center = f.center * cell * scale;
    _scale = scale;
    _offset = _clampOffset(Offset(side / 2, side / 2) - center);
  }

  Offset _clampOffset(Offset o) {
    final side = _box.shortestSide;
    final span = side * _scale;
    final minX = side - span, minY = side - span;
    return Offset(o.dx.clamp(minX, 0.0), o.dy.clamp(minY, 0.0));
  }

  // ------------------------------------------------------------ saving
  Future<Uint8List> _png() async {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.fromList(_cells!),
      grid,
      grid,
      ui.PixelFormat.rgba8888,
      c.complete,
    );
    final img = await c.future;
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> _save() async {
    if (_saving || _cells == null) return;
    final t = AppStrings.current;
    setState(() => _saving = true);
    try {
      await myCharacterController.saveEdit(widget.characterId, await _png());
      if (!mounted) return;
      _original = Uint8List.fromList(_cells!);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t.myCharacterEditSaved)));
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('edit save: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(t.myCharacterEditFailed);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1600),
        ),
      );
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty || _saving) return true;
    final t = AppStrings.current;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(t.myCharacterEditLeaveTitle, style: AppTheme.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.myCharacterEditLeaveStay),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.myCharacterEditLeaveDiscard),
          ),
        ],
      ),
    );
    return leave == true;
  }

  // ------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final accent = context.palette.accent;
    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F7FD),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF3F7FD),
          elevation: 0,
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.chevron_left_rounded, size: 28),
          ),
          centerTitle: true,
          title: Text(
            t.myCharacterEditTitle,
            style: AppTheme.body.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: _dirty && !_saving ? _save : null,
                child: _saving
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      )
                    : Text(
                        t.myCharacterEditSave,
                        style: AppTheme.body.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: _dirty ? accent : AppColors.muted,
                        ),
                      ),
              ),
            ),
          ],
        ),
        body: _cells == null
            ? Center(child: CircularProgressIndicator(color: accent))
            : SafeArea(
                top: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Text(
                        t.myCharacterEditHint,
                        textAlign: TextAlign.center,
                        style: AppTheme.body.copyWith(
                          fontSize: 12,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  _box = constraints.biggest;
                                  if (!_fitted) _fitToFigure();
                                  return GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onScaleStart: _onScaleStart,
                                    onScaleUpdate: _onScaleUpdate,
                                    onScaleEnd: _onScaleEnd,
                                    onTapUp: (d) {
                                      _beginStroke(d.localPosition);
                                      _endStroke();
                                    },
                                    child: CustomPaint(
                                      size: _box,
                                      painter: _CanvasPainter(
                                        image: _image,
                                        scale: _scale,
                                        offset: _offset,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _toolRow(t, accent),
                    const SizedBox(height: 10),
                    _paletteRow(accent),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _toolRow(AppStrings t, Color accent) {
    Widget tool(_Tool which, IconData icon, String label) {
      final on = _tool == which;
      return _ToolButton(
        icon: icon,
        label: label,
        active: on,
        accent: accent,
        onTap: () => setState(() => _tool = which),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          tool(
            _Tool.eraser,
            Icons.cleaning_services_rounded,
            t.myCharacterEditEraser,
          ),
          tool(_Tool.picker, Icons.colorize_rounded, t.myCharacterEditPicker),
          _ToolButton(
            icon: Icons.undo_rounded,
            label: t.myCharacterEditUndo,
            accent: accent,
            onTap: _undo.isEmpty ? null : _undoStep,
          ),
          _ToolButton(
            icon: Icons.redo_rounded,
            label: t.myCharacterEditRedo,
            accent: accent,
            onTap: _redo.isEmpty ? null : _redoStep,
          ),
          _ToolButton(
            icon: Icons.restart_alt_rounded,
            label: t.myCharacterEditReset,
            accent: accent,
            onTap: _dirty ? _reset : null,
          ),
        ],
      ),
    );
  }

  void _pickColor(Color c) {
    setState(() {
      _color = c;
      _tool = _Tool.pen;
    });
  }

  Future<void> _openPaletteBoard(Color accent) async {
    final picked = await showModalBottomSheet<Color>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFFF3F7FD),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (context) {
        final t = AppStrings.current;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.myCharacterEditPalette,
                style: AppTheme.body.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: accent,
                ),
              ),
              const SizedBox(height: 12),
              _PixelColorGrid(
                colors: _boardColors,
                selected: _color,
                accent: accent,
                onPick: (c) => Navigator.pop(context, c),
              ),
              if (_imageColors.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  t.myCharacterEditImageColors,
                  style: AppTheme.body.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                _PixelColorGrid(
                  colors: _imageColors,
                  selected: _color,
                  accent: accent,
                  onPick: (c) => Navigator.pop(context, c),
                ),
              ],
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) _pickColor(picked);
  }

  Widget _paletteRow(Color accent) {
    final t = AppStrings.current;
    final selected = _tool != _Tool.eraser;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final c in _quickColors) ...[
            Expanded(
              child: _PixelSwatch(
                color: c,
                selected: selected && c.toARGB32() == _color.toARGB32(),
                accent: accent,
                onTap: () => _pickColor(c),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Material(
              color: Colors.white,
              child: InkWell(
                onTap: () => _openPaletteBoard(accent),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(color: accent, width: 2),
                  ),
                  child: Text(
                    t.myCharacterEditPalette,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: accent,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PixelSwatch extends StatelessWidget {
  const _PixelSwatch({
    required this.color,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? accent : const Color(0xFF2C3340),
              width: selected ? 3 : 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _PixelColorGrid extends StatelessWidget {
  const _PixelColorGrid({
    required this.colors,
    required this.selected,
    required this.accent,
    required this.onPick,
  });

  final List<Color> colors;
  final Color selected;
  final Color accent;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: colors.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1,
      ),
      itemBuilder: (context, i) {
        final c = colors[i];
        return _PixelSwatch(
          color: c,
          selected: c.toARGB32() == selected.toARGB32(),
          accent: accent,
          onTap: () => onPick(c),
        );
      },
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = active
        ? Colors.white
        : enabled
        ? accent
        : AppColors.muted.withValues(alpha: 0.5);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 54,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: active ? accent : Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: AppTheme.body.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.image,
    required this.scale,
    required this.offset,
  });

  final ui.Image? image;
  final double scale;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    // Faint checkerboard so erased (clear) cells read as empty.
    final cell = side / _MyCharacterEditScreenState.grid;
    final check = Paint()..color = const Color(0xFFF1F4F9);
    for (var y = 0; y < _MyCharacterEditScreenState.grid; y += 8) {
      for (
        var x = (y ~/ 8).isEven ? 0 : 8;
        x < _MyCharacterEditScreenState.grid;
        x += 16
      ) {
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell * 8, cell * 8),
          check,
        );
      }
    }
    final img = image;
    if (img != null) {
      paintImage(
        canvas: canvas,
        rect: Rect.fromLTWH(0, 0, side, side),
        image: img,
        // paintImage defaults to scaleDown: the 160px picture stayed small
        // and centred while taps were mapped to the full box.
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
        isAntiAlias: false,
      );
    }
    // Cell lines once cells are big enough to aim at.
    if (cell * scale >= 9) {
      final line = Paint()
        ..color = const Color(0x1A2C3340)
        ..strokeWidth = 1 / scale;
      for (var i = 0; i <= _MyCharacterEditScreenState.grid; i++) {
        canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, side), line);
        canvas.drawLine(Offset(0, i * cell), Offset(side, i * cell), line);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CanvasPainter old) =>
      old.image != image || old.scale != scale || old.offset != offset;
}
