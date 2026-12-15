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

  _Tool _tool = _Tool.pen;
  Color _color = const Color(0xFFE53935);

  /// Brush side length in cells (1×1, 2×2, or 3×3).
  int _penSize = 1;
  int _eraserSize = 1;
  static const _brushSizes = <int>[1, 2, 3];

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
    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < grid; x++) {
        final d = (y * grid + x) * 4;
        if (cells[d + 3] == 0) continue;
        if (y < top) top = y;
        if (y + 1 > bottom) bottom = y + 1;
        if (x < left) left = x;
        if (x + 1 > right) right = x + 1;
      }
    }
    if (!mounted) return;
    setState(() {
      _cells = cells;
      _original = Uint8List.fromList(cells);
      _keep = keep;
      _top = top == grid ? 0 : top;
      _bottom = bottom == 0 ? grid : bottom;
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

  bool get _isClearColor => _color.a == 0;

  /// Paints or erases one cell; false when it is locked.
  bool _applyCell(int x, int y) {
    final cells = _cells!, keep = _keep!;
    final i = y * grid + x;
    if (keep[i] == 1) return false;
    final d = i * 4;
    if (_tool == _Tool.eraser) {
      // Restore the starting / last-saved pixel (not a hole).
      final o = _original!;
      cells[d] = o[d];
      cells[d + 1] = o[d + 1];
      cells[d + 2] = o[d + 2];
      cells[d + 3] = o[d + 3];
      return true;
    }
    if (y < _top || y >= _bottom) return false; // height stays
    if (_isClearColor) {
      // Palette "투명": punch a hole (for cleaning stray original lines).
      cells[d] = cells[d + 1] = cells[d + 2] = cells[d + 3] = 0;
      return true;
    }
    final c = _color.toARGB32();
    cells[d] = (c >> 16) & 0xFF;
    cells[d + 1] = (c >> 8) & 0xFF;
    cells[d + 2] = c & 0xFF;
    cells[d + 3] = 255;
    return true;
  }

  /// Pen uses [_penSize]×[_penSize]; eraser uses [_eraserSize]×[_eraserSize].
  bool _stamp(int cx, int cy) {
    final size = _tool == _Tool.eraser ? _eraserSize : _penSize;
    final origin = size ~/ 2;
    var lockedHit = false;
    var any = false;
    for (var dy = 0; dy < size; dy++) {
      for (var dx = 0; dx < size; dx++) {
        final x = cx - origin + dx;
        final y = cy - origin + dy;
        if (x < 0 || y < 0 || x >= grid || y >= grid) continue;
        if (_applyCell(x, y)) {
          any = true;
        } else if (_keep![y * grid + x] == 1) {
          lockedHit = true;
        }
      }
    }
    if (lockedHit && !_lockedWarned) {
      _lockedWarned = true;
      _toast(AppStrings.current.myCharacterEditLocked);
    }
    return any;
  }

  void _paintLine((int, int) a, (int, int) b) {
    // Bresenham, so a quick stroke leaves no gaps.
    var (x0, y0) = a;
    final (x1, y1) = b;
    final dx = (x1 - x0).abs(), sx = x0 < x1 ? 1 : -1;
    final dy = -(y1 - y0).abs(), sy = y0 < y1 ? 1 : -1;
    var err = dx + dy;
    while (true) {
      _stamp(x0, y0);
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
        contentPadding: const EdgeInsets.fromLTRB(24, 36, 24, 12),
        actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        content: Text(
          t.myCharacterEditLeaveTitle,
          textAlign: TextAlign.center,
          style: AppTheme.body.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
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
                    if (_tool == _Tool.pen) ...[
                      const SizedBox(height: 8),
                      _brushSizeRow(
                        label: t.myCharacterEditPenSize,
                        selected: _penSize,
                        accent: accent,
                        onSelect: (size) => setState(() => _penSize = size),
                      ),
                    ],
                    if (_tool == _Tool.eraser) ...[
                      const SizedBox(height: 8),
                      _brushSizeRow(
                        label: t.myCharacterEditEraserSize,
                        selected: _eraserSize,
                        accent: accent,
                        onSelect: (size) => setState(() => _eraserSize = size),
                      ),
                    ],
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

  Widget _brushSizeRow({
    required String label,
    required int selected,
    required Color accent,
    required ValueChanged<int> onSelect,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Text(
            label,
            style: AppTheme.body.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 10),
          for (final size in _brushSizes) ...[
            _BrushSizeChip(
              size: size,
              selected: selected == size,
              accent: accent,
              onTap: () => onSelect(size),
            ),
            const SizedBox(width: 8),
          ],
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
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFFF3F7FD),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (context) {
        return _PixelPaletteSheet(
          initial: _color,
          accent: accent,
        );
      },
    );
    if (picked != null && mounted) _pickColor(picked);
  }

  Widget _paletteRow(Color accent) {
    final t = AppStrings.current;
    final painting = _tool != _Tool.eraser;
    final clear = _isClearColor;
    final inQuick =
        !clear && _quickColors.any((c) => c.toARGB32() == _color.toARGB32());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          // Always shows the active paint colour (incl. eyedropper / clear).
          SizedBox(
            width: 44,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 36,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: painting ? accent : const Color(0xFF2C3340),
                      width: painting ? 3 : 1,
                    ),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: clear
                      ? const _CheckerboardFill()
                      : ColoredBox(color: _color),
                ),
                const SizedBox(height: 2),
                Text(
                  clear
                      ? t.myCharacterEditClear
                      : t.myCharacterEditCurrentColor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          for (final c in _quickColors) ...[
            Expanded(
              child: _PixelSwatch(
                color: c,
                selected: painting && !clear && c.toARGB32() == _color.toARGB32(),
                accent: accent,
                onTap: () => _pickColor(c),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: _ClearSwatch(
              selected: painting && clear,
              accent: accent,
              onTap: () => _pickColor(const Color(0x00000000)),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Material(
              color: Colors.white,
              child: InkWell(
                onTap: () => _openPaletteBoard(accent),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: accent,
                      width: painting && !inQuick && !clear ? 3 : 2,
                    ),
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

class _BrushSizeChip extends StatelessWidget {
  const _BrushSizeChip({
    required this.size,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final int size;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final box = 10.0 + size * 4;
    return Material(
      color: selected ? accent : Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? accent : const Color(0xFF2C3340),
              width: selected ? 2 : 1,
            ),
          ),
          child: Container(
            width: box,
            height: box,
            color: selected ? Colors.white : const Color(0xFF2C3340),
          ),
        ),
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

class _ClearSwatch extends StatelessWidget {
  const _ClearSwatch({
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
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
          clipBehavior: Clip.hardEdge,
          child: const _CheckerboardFill(),
        ),
      ),
    );
  }
}

class _CheckerboardFill extends StatelessWidget {
  const _CheckerboardFill();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CheckerboardPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const a = Color(0xFFE8ECF2);
    const b = Color(0xFFB8C0CC);
    const step = 6.0;
    final paint = Paint();
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = 0.0; x < size.width; x += step) {
        final dark = ((x / step).floor() + (y / step).floor()).isOdd;
        paint.color = dark ? b : a;
        canvas.drawRect(Rect.fromLTWH(x, y, step, step), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Bottom sheet: a pixel colour wheel (every hue) plus optional colours
/// taken from the picture.
class _PixelPaletteSheet extends StatelessWidget {
  const _PixelPaletteSheet({
    required this.initial,
    required this.accent,
  });

  final Color initial;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + bottom),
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
          Center(
            child: _PixelColorWheel(
              color: initial,
              size: 260,
              // One tap picks the colour and closes the sheet.
              onChanged: (c) => Navigator.pop(context, c),
            ),
          ),
        ],
      ),
    );
  }
}

/// HSV colour wheel drawn as a coarse pixel grid (no smooth gradient).
class _PixelColorWheel extends StatelessWidget {
  const _PixelColorWheel({
    required this.color,
    required this.size,
    required this.onChanged,
  });

  final Color color;
  final double size;
  final ValueChanged<Color> onChanged;

  /// How many cells across the diameter — chunky pixel look.
  static const int cells = 28;

  static Color colorAt(int cx, int cy) {
    final mid = (cells - 1) / 2.0;
    final dx = cx - mid;
    final dy = cy - mid;
    final r = math.sqrt(dx * dx + dy * dy) / (mid + 0.001);
    if (r > 1.02) return const Color(0x00000000);
    final sat = r.clamp(0.0, 1.0);
    // 0 at the top (+y down in screens): match a normal wheel (red on top-right).
    var hue = (math.atan2(dx, -dy) * 180 / math.pi) % 360;
    if (hue < 0) hue += 360;
    return HSVColor.fromAHSV(1, hue, sat, 1).toColor();
  }

  void _pick(Offset local) {
    final cell = size / cells;
    final cx = (local.dx / cell).floor().clamp(0, cells - 1);
    final cy = (local.dy / cell).floor().clamp(0, cells - 1);
    final mid = (cells - 1) / 2.0;
    final dx = cx - mid;
    final dy = cy - mid;
    if (math.sqrt(dx * dx + dy * dy) > mid + 0.6) return;
    onChanged(colorAt(cx, cy));
  }

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(color);
    return GestureDetector(
      // Tap (or first touch) picks; no drag-preview — the sheet closes at once.
      onTapDown: (d) => _pick(d.localPosition),
      child: CustomPaint(
        size: Size.square(size),
        painter: _PixelWheelPainter(
          cells: cells,
          selected: color,
          selectedHue: hsv.hue,
          selectedSat: hsv.saturation,
        ),
      ),
    );
  }
}

class _PixelWheelPainter extends CustomPainter {
  _PixelWheelPainter({
    required this.cells,
    required this.selected,
    required this.selectedHue,
    required this.selectedSat,
  });

  final int cells;
  final Color selected;
  final double selectedHue;
  final double selectedSat;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.shortestSide / cells;
    final mid = (cells - 1) / 2.0;
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < cells; y++) {
      for (var x = 0; x < cells; x++) {
        final dx = x - mid;
        final dy = y - mid;
        final r = math.sqrt(dx * dx + dy * dy) / (mid + 0.001);
        if (r > 1.02) continue;
        paint.color = _PixelColorWheel.colorAt(x, y);
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5),
          paint,
        );
      }
    }

    // White rim around the wheel.
    final radius = (mid + 0.55) * cell;
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..isAntiAlias = false,
    );

    // Centre preview of the chosen colour.
    final previewR = size.shortestSide * 0.16;
    canvas.drawCircle(center, previewR + 3, Paint()..color = Colors.white);
    canvas.drawCircle(center, previewR, Paint()..color = selected);

    // Marker on the wheel for the current hue/sat.
    final markerR = selectedSat.clamp(0.0, 1.0) * mid * cell;
    final rad = selectedHue * math.pi / 180;
    final marker = Offset(
      center.dx + markerR * math.sin(rad),
      center.dy - markerR * math.cos(rad),
    );
    canvas.drawCircle(marker, cell * 0.85, Paint()..color = Colors.white);
    canvas.drawCircle(
      marker,
      cell * 0.55,
      Paint()
        ..color = selected
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _PixelWheelPainter old) =>
      old.selected != selected ||
      old.selectedHue != selectedHue ||
      old.selectedSat != selectedSat;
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
