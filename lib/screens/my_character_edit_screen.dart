import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quotation/data/my_character_controller.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/widgets/color_palette_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _MyCharacterEditScreenState extends State<MyCharacterEditScreen>
    with WidgetsBindingObserver {
  static const int grid = 160;
  static const String _keepAsset = 'assets/images/my_character/keep_grid.png';
  static const int _draftBytes = grid * grid * 4;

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
  Timer? _draftDebounce;

  /// First visit: a spotlight on the palette button explaining that its
  /// "투명" (clear) colour tidies lines up like an eraser. Shown once.
  static const _tipKey = 'my_character_edit_clear_tip_v1';
  final GlobalKey _paletteKey = GlobalKey();
  Rect? _tipHole;

  /// Last tutorial step, after "투명" is picked: a line over the canvas
  /// until the first stroke.
  bool _dragTip = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _draftDebounce?.cancel();
    // Best-effort: keep the in-progress drawing if the screen is torn down.
    if (_dirty && _cells != null) {
      unawaited(_writeDraft(_cells!));
    }
    _image?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _flushDraftSync();
    }
  }

  Future<File> _draftFile() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/my_character_edit_drafts');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/${widget.characterId}.rgba');
  }

  Future<void> _writeDraft(Uint8List cells) async {
    try {
      final file = await _draftFile();
      await file.writeAsBytes(cells, flush: true);
    } catch (e) {
      debugPrint('edit draft write: $e');
    }
  }

  /// Sync-ish flush for kill / background (await briefly via unawaited write).
  void _flushDraftSync() {
    _draftDebounce?.cancel();
    final cells = _cells;
    if (!_dirty || cells == null || _saving) return;
    unawaited(_writeDraft(Uint8List.fromList(cells)));
  }

  void _scheduleDraftSave() {
    if (!_dirty || _cells == null || _saving) return;
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 350), () {
      final cells = _cells;
      if (cells == null || !_dirty) return;
      unawaited(_writeDraft(Uint8List.fromList(cells)));
    });
  }

  Future<void> _clearDraft() async {
    _draftDebounce?.cancel();
    try {
      final file = await _draftFile();
      if (file.existsSync()) await file.delete();
    } catch (e) {
      debugPrint('edit draft clear: $e');
    }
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
    // Crash / kill draft: restore the unfinished drawing on top of the
    // last saved picture (original stays the saved file).
    Uint8List working = cells;
    try {
      final draft = await _draftFile();
      if (draft.existsSync()) {
        final bytes = await draft.readAsBytes();
        if (bytes.length == _draftBytes && !_sameBytes(bytes, cells)) {
          working = Uint8List.fromList(bytes);
        } else if (bytes.length == _draftBytes) {
          await draft.delete();
        }
      }
    } catch (e) {
      debugPrint('edit draft read: $e');
    }
    final keepRgba = await _rgba(
      (await rootBundle.load(_keepAsset)).buffer.asUint8List(),
    );
    final keep = Uint8List(grid * grid);
    for (var i = 0; i < grid * grid; i++) {
      keep[i] = keepRgba[i * 4] > 127 ? 1 : 0;
    }
    // Height / figure bounds from the last saved picture (stable lock).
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
      _cells = working;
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
    unawaited(_maybeShowTip());
  }

  Future<void> _maybeShowTip() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_tipKey) ?? false) return;
      await prefs.setBool(_tipKey, true);
    } catch (_) {
      return;
    }
    // Measure once the page has finished sliding in (mid-slide the button
    // sits further right).
    if (!mounted) return;
    final anim = ModalRoute.of(context)?.animation;
    if (anim != null && anim.status != AnimationStatus.completed) {
      final done = Completer<void>();
      void listen(AnimationStatus st) {
        if (st == AnimationStatus.completed && !done.isCompleted) {
          done.complete();
        }
      }

      anim.addStatusListener(listen);
      await done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
      anim.removeStatusListener(listen);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _paletteKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      setState(() => _tipHole = box.localToGlobal(Offset.zero) & box.size);
    });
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
    if (_dragTip) setState(() => _dragTip = false);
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
      _scheduleDraftSave();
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
    _scheduleDraftSave();
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(Uint8List.fromList(_cells!));
      _cells = _redo.removeLast();
    });
    _render();
    _scheduleDraftSave();
  }

  void _reset() {
    if (!_dirty) return;
    setState(() {
      _undo.add(Uint8List.fromList(_cells!));
      _redo.clear();
      _cells = Uint8List.fromList(_original!);
    });
    _render();
    unawaited(_clearDraft());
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

  /// The grid at the size every screen draws (640, each cell a 4x4 block).
  Future<Uint8List> _png640() async {
    const k = 4, side = grid * k;
    final src = _cells!;
    final out = Uint8List(side * side * 4);
    for (var y = 0; y < side; y++) {
      final row = (y ~/ k) * grid;
      for (var x = 0; x < side; x++) {
        final s = (row + x ~/ k) * 4, d = (y * side + x) * 4;
        out[d] = src[s];
        out[d + 1] = src[s + 1];
        out[d + 2] = src[s + 2];
        out[d + 3] = src[s + 3];
      }
    }
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      out,
      side,
      side,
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
      // Saved on this phone at once; the server copy follows in the
      // background (a failed send puts the old picture back and says so).
      await myCharacterController.saveEdit(
        widget.characterId,
        await _png640(),
        await _png(),
      );
      await _clearDraft();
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
          // Keep drawing as-is.
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.myCharacterEditLeaveCancel),
          ),
          // Leave and drop the in-progress drawing (saved file stays).
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.myCharacterEditLeaveConfirm),
          ),
        ],
      ),
    );
    if (leave == true) {
      await _clearDraft();
      return true;
    }
    return false;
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
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: const Color(0xFFF3F7FD),
            appBar: AppBar(
              backgroundColor: const Color(0xFFF3F7FD),
              elevation: 0,
              centerTitle: true,
              leading: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                style: IconButton.styleFrom(foregroundColor: accent),
                icon: Icon(
                  Icons.chevron_left_rounded,
                  size: 30,
                  color: accent,
                  weight: 900,
                ),
              ),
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
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              children: [
                                // Undo · redo · reset sit above the canvas, right.
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      top: 6,
                                      bottom: 8,
                                    ),
                                    child: _historyPill(),
                                  ),
                                ),
                                Expanded(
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
                                              child: Stack(
                                                children: [
                                                  CustomPaint(
                                                    size: _box,
                                                    painter: _CanvasPainter(
                                                      image: _image,
                                                      scale: _scale,
                                                      offset: _offset,
                                                    ),
                                                  ),
                                                  if (_dragTip)
                                                    Positioned(
                                                      left: 12,
                                                      right: 12,
                                                      top: 12,
                                                      child: IgnorePointer(
                                                        child: _dragHint(
                                                          t,
                                                          accent,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _cleanToolbar(accent),
                        // Same height for every tool so nothing jumps.
                        Visibility(
                          visible: _tool != _Tool.picker,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: _sizeSlider(accent),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
          ),
          if (_tipHole != null)
            Positioned.fill(child: _clearTip(t, accent, _tipHole!)),
        ],
      ),
    );
  }

  Widget _dragHint(AppStrings t, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        t.myCharacterEditClearTipDrag,
        textAlign: TextAlign.center,
        style: AppTheme.body.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }

  /// Dimmed screen with the palette button cut out and a speech bubble
  /// above it. Any tap closes it.
  Widget _clearTip(AppStrings t, Color accent, Rect hole) {
    final spot = hole.inflate(6);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _tipHole = null),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _SpotlightPainter(spot)),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: MediaQuery.sizeOf(context).height - spot.top + 12,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.myCharacterEditClearTipTitle,
                      style: AppTheme.body.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t.myCharacterEditClearTipBody,
                      style: AppTheme.body.copyWith(
                        fontSize: 13,
                        height: 1.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          setState(() => _tipHole = null);
                          _openPaletteBoard(accent, tutorial: true);
                        },
                        child: Text(
                          t.myCharacterEditClearTipNext,
                          style: AppTheme.body.copyWith(
                            fontWeight: FontWeight.w900,
                            color: accent,
                          ),
                        ),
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
  }

  /// Undo · redo · start over — above the canvas, top-right.
  Widget _historyPill() {
    Widget button(IconData icon, VoidCallback? onTap) {
      return IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        onPressed: onTap,
        icon: Icon(
          icon,
          size: 19,
          color: onTap == null
              ? const Color(0xFFC5CCD8)
              : const Color(0xFF2C3340),
        ),
      );
    }

    return Material(
      color: Colors.white.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(99),
      elevation: 1,
      shadowColor: Colors.black.withValues(alpha: 0.15),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(Icons.undo_rounded, _undo.isEmpty ? null : _undoStep),
            button(Icons.redo_rounded, _redo.isEmpty ? null : _redoStep),
            button(Icons.restart_alt_rounded, _dirty ? _reset : null),
          ],
        ),
      ),
    );
  }

  /// Four tools only: palette (shows the current colour) · pen · eraser · picker.
  Widget _cleanToolbar(Color accent) {
    final chipBg = accent.withValues(alpha: 0.22);
    Widget chip({
      Key? key,
      required Widget child,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Padding(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Material(
          color: active ? Colors.white : chipBg,
          borderRadius: BorderRadius.circular(14),
          elevation: active ? 1 : 0,
          shadowColor: Colors.black.withValues(alpha: 0.12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(width: 54, height: 50, child: Center(child: child)),
          ),
        ),
      );
    }

    Color iconColor(bool active) =>
        active ? const Color(0xFF2C3340) : Colors.white;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        chip(
          key: _paletteKey,
          active: false,
          onTap: () => _openPaletteBoard(accent),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const RainbowPaletteButton(size: 28),
              Container(
                width: 13,
                height: 13,
                clipBehavior: Clip.hardEdge,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isClearColor ? Colors.white : _color,
                ),
                child: _isClearColor
                    ? CustomPaint(painter: _MiniChecker())
                    : null,
              ),
            ],
          ),
        ),
        chip(
          active: _tool == _Tool.pen,
          onTap: () => setState(() => _tool = _Tool.pen),
          child: Icon(
            Icons.brush_rounded,
            size: 22,
            color: iconColor(_tool == _Tool.pen),
          ),
        ),
        chip(
          active: _tool == _Tool.eraser,
          onTap: () => setState(() => _tool = _Tool.eraser),
          child: Icon(
            Icons.cleaning_services_rounded,
            size: 22,
            color: iconColor(_tool == _Tool.eraser),
          ),
        ),
        chip(
          active: _tool == _Tool.picker,
          onTap: () => setState(() => _tool = _Tool.picker),
          child: Icon(
            Icons.colorize_rounded,
            size: 22,
            color: iconColor(_tool == _Tool.picker),
          ),
        ),
      ],
    );
  }

  Widget _sizeSlider(Color accent) {
    final size = _tool == _Tool.eraser ? _eraserSize : _penSize;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: SliderTheme(
        data: SliderThemeData(
          trackHeight: 4,
          activeTrackColor: accent.withValues(alpha: 0.55),
          inactiveTrackColor: accent.withValues(alpha: 0.18),
          thumbColor: Colors.white,
          overlayColor: accent.withValues(alpha: 0.12),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
        ),
        child: Slider(
          value: size.toDouble(),
          min: 1,
          max: 3,
          divisions: 2,
          onChanged: (v) {
            setState(() {
              if (_tool == _Tool.eraser) {
                _eraserSize = v.round();
              } else {
                _penSize = v.round();
              }
            });
          },
        ),
      ),
    );
  }

  void _pickColor(Color c) {
    setState(() {
      _color = c;
      _tool = _Tool.pen;
    });
  }

  Future<void> _openPaletteBoard(Color accent, {bool tutorial = false}) async {
    final t = AppStrings.current;
    await showColorPaletteSheet(
      context,
      initialArgb: _isClearColor ? 0x00000000 : _color.toARGB32(),
      allowTransparent: true,
      title: t.myCharacterEditPalette,
      transparentHint: tutorial ? t.myCharacterEditClearTipPick : null,
      // Many preset rows; each tap applies and stays open to try more.
      onChanged: (picked) {
        if (!mounted) return;
        _pickColor(Color(picked));
      },
    );
    if (tutorial && mounted && _isClearColor) {
      setState(() => _dragTip = true);
    }
  }
}

class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter(this.hole);
  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(18)));
    canvas.drawPath(dim, Paint()..color = const Color(0xA6000000));
    canvas.drawRRect(
      RRect.fromRectAndRadius(hole, const Radius.circular(18)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.hole != hole;
}

class _MiniChecker extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width / 2;
    final dark = Paint()..color = const Color(0xFFB8C0CC);
    canvas.drawRect(Rect.fromLTWH(0, 0, half, half), dark);
    canvas.drawRect(Rect.fromLTWH(half, half, half, half), dark);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
