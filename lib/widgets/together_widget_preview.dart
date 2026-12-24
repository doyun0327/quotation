import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quotation/widgets/film_look.dart';
import 'package:quotation/widgets/polaroid_frame.dart';
import 'package:quotation/data/together_pegs.dart';
import 'package:quotation/data/together_signs.dart';
import 'package:quotation/data/together_sticker.dart';
import 'package:quotation/data/character_art_insets.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_bg_themes.dart';
import 'package:quotation/data/together_bubble.dart';
import 'package:quotation/data/together_cheer_layout.dart';
import 'package:quotation/data/widget_fonts.dart';
import 'package:quotation/widgets/together_bubble_view.dart';
import 'package:quotation/widgets/character_art.dart';

typedef TogetherWidgetPanDelta = void Function(double dx, double dy);

/// One character drawn on the shared widget.
class TogetherPreviewSprite {
  const TogetherPreviewSprite({
    required this.keyId,
    required this.assetPath,
    required this.x,
    required this.y,
    required this.scale,
    this.rotation = 0,
    this.highlight = false,
    this.isMe = false,
    this.onPan,
    this.onSelect,
    this.onRotate,
    this.onPinchStart,
    this.onPinch,
  });

  final String keyId;

  /// My own character: always drawn in front of everyone else.
  final bool isMe;
  final String assetPath;
  final double x;
  final double y;

  /// Multiplies [TogetherWidgetPreview.charW] and charH.
  final double scale;

  /// Clockwise degrees. The rotate handle exists only while [onRotate] is set.
  final double rotation;
  final bool highlight;
  final TogetherWidgetPanDelta? onPan;
  final VoidCallback? onSelect;
  final ValueChanged<double>? onRotate;

  /// Two fingers on the selected character: [onPinchStart] when they land,
  /// then [onPinch] with the spread since then (1 = unchanged, 2 = twice).
  final VoidCallback? onPinchStart;
  final ValueChanged<double>? onPinch;
}

/// One speech bubble in the decorate preview.
class TogetherPreviewBubble {
  const TogetherPreviewBubble({
    required this.bubble,
    this.highlight = false,
    this.onPan,
    this.onSelect,
    this.onEdit,
    this.onRotate,
  });

  final TogetherBubble bubble;
  final bool highlight;
  final TogetherWidgetPanDelta? onPan;

  /// Drag start: focus this bubble so it can be moved and turned.
  final VoidCallback? onSelect;

  /// Tap: select, or start typing when already selected. Falls back to
  /// [onSelect].
  final VoidCallback? onEdit;

  /// Rotate handle above the bubble while it is selected.
  final ValueChanged<double>? onRotate;
}

/// Decode only the pixels the preview actually shows. Source files are
/// ~1600px; decoding them whole stalls the decorate screen on each change.
int _decodePx(BuildContext context, double logical) {
  final ratio = MediaQuery.devicePixelRatioOf(context);
  return (logical * ratio).round().clamp(1, 1600);
}

Widget _backgroundImage(
  BuildContext context,
  String path,
  bool isPixel,
  double width,
) {
  final quality = isPixel ? FilterQuality.none : FilterQuality.medium;
  // One side only. Setting both forces the bitmap into that box and squashes it.
  final cacheW = _decodePx(context, width);
  if (path.startsWith('assets/')) {
    return Image.asset(
      path,
      fit: BoxFit.fill,
      cacheWidth: cacheW,
      gaplessPlayback: true,
      filterQuality: quality,
      isAntiAlias: !isPixel,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
  return Image.file(
    File(path),
    key: ValueKey(path),
    fit: BoxFit.cover,
    cacheWidth: cacheW,
    gaplessPlayback: true,
    filterQuality: quality,
    isAntiAlias: !isPixel,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}

/// Shared preview for the Together home widget (solo / duo).
class TogetherWidgetPreview extends StatelessWidget {
  const TogetherWidgetPreview({
    super.key,
    required this.width,
    required this.height,
    required this.charW,
    required this.charH,
    required this.label,
    this.labelListenable,
    required this.me,
    required this.friend,
    required this.meX,
    required this.meY,
    required this.friendX,
    required this.friendY,
    required this.isPixel,
    this.textX = 0,
    this.textY = 0,
    this.textRotation = 0,
    this.meScale = 100,
    this.friendScale = 100,
    this.textScale = 100,
    this.bgColor = 0xFFFFF3E8,
    this.bgOpacity = 100,
    this.bgAssetPath,
    this.iosWallpaperPath,
    this.iosGlass = true,
    this.textColor = 0xFFF26B8A,
    this.textFont = WidgetFont.basic,
    this.shape = TogetherWidgetShape.square,
    this.cornerRadius,
    this.onMePan,
    this.onFriendPan,
    this.onTextPan,
    this.onMePinchStart,
    this.onMePinch,
    this.onFriendPinchStart,
    this.onFriendPinch,
    this.onTextPinchStart,
    this.onTextPinch,
    this.onTextRotate,
    this.onTextSelect,
    this.highlightText = false,
    this.onMeSelect,
    this.onFriendSelect,
    this.highlightMe = false,
    this.highlightFriend = false,
    this.onDragStart,
    this.onDragEnd,
    this.onBlankTap,
    this.crowd,
    this.bubbles = const [],
    this.signs = const [],
    this.pegs = const [],
    this.onSignTap,
  });

  final double width;
  final double height;
  final double charW;
  final double charH;
  final String label;

  /// Typed cheer. When set, only the label rebuilds while the user types.
  final ValueNotifier<String>? labelListenable;
  final AppCharacter me;
  final AppCharacter? friend;
  final double meX;
  final double meY;
  final double friendX;
  final double friendY;
  final double textX;
  final double textY;

  /// Clockwise degrees. Tap the selected label to add 45, same as a character.
  final double textRotation;
  final bool isPixel;
  final int meScale;
  final int friendScale;
  final int textScale;
  final int bgColor;
  final int bgOpacity;

  /// Image theme path; when set, used instead of solid/mosaic fill.
  final String? bgAssetPath;

  /// iPhone: the registered home screen crop, shown only for "투명". The
  /// widget also lays it under other themes, but their preview shows the
  /// theme alone.
  final String? iosWallpaperPath;

  /// iPhone "투명": draw the frosted-glass plate (the decorator). False
  /// leaves it see-through like on Galaxy (the room screen).
  final bool iosGlass;
  final int textColor;
  final WidgetFont textFont;
  final TogetherWidgetShape shape;

  /// Matches Android system widget corner when provided.
  final double? cornerRadius;
  final TogetherWidgetPanDelta? onMePan;
  final TogetherWidgetPanDelta? onFriendPan;
  final TogetherWidgetPanDelta? onTextPan;

  /// Pinch to resize the selected character / the background text; see
  /// [TogetherPreviewSprite.onPinch].
  final VoidCallback? onMePinchStart;
  final ValueChanged<double>? onMePinch;
  final VoidCallback? onFriendPinchStart;
  final ValueChanged<double>? onFriendPinch;
  final VoidCallback? onTextPinchStart;
  final ValueChanged<double>? onTextPinch;
  final ValueChanged<double>? onTextRotate;
  final VoidCallback? onTextSelect;
  final bool highlightText;
  final VoidCallback? onMeSelect;
  final VoidCallback? onFriendSelect;
  final bool highlightMe;
  final bool highlightFriend;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  /// Empty card area (not character / cheer / bubble). Clears decorate selection.
  final VoidCallback? onBlankTap;

  /// When set, these sprites replace the single me/friend pair.
  final List<TogetherPreviewSprite>? crowd;

  /// Drawn above the characters, same as the home widget.
  final List<TogetherPreviewBubble> bubbles;

  /// Names on a contract background's signature lines, above the characters.
  final List<TogetherSignText> signs;

  /// Clothes pegs over the feet of whoever hangs from the washing line.
  final List<TogetherPeg> pegs;

  /// Decorator: the left or right signature line was tapped.
  final void Function(bool onLeft)? onSignTap;

  /// Same dp as the home widget: measured launcher cell, else One UI span.
  static Size sizeForShape(
    TogetherWidgetShape shape, [
    TogetherWidgetSize widgetSize = TogetherWidgetSize.s42,
    Size? hostSize,
    TogetherWidgetSize? hostForSize,
  ]) {
    final host = hostSize;
    if (host != null && host.width >= 40 && host.height >= 40) {
      final forSize = hostForSize ?? widgetSize;
      if (forSize.cellsW == widgetSize.cellsW &&
          forSize.cellsH == widgetSize.cellsH) {
        return TogetherWidgetSize.fitCardAspect(host);
      }
      final cellW = host.width / forSize.cellsW;
      final cellH = host.height / forSize.cellsH;
      return TogetherWidgetSize.fitCardAspect(
        Size(cellW * widgetSize.cellsW, cellH * widgetSize.cellsH),
      );
    }
    return widgetSize.homeSize(_screenWidthDp());
  }

  static double _screenWidthDp() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return 360;
    final width = views.first.physicalSize.width / views.first.devicePixelRatio;
    if (width.isFinite && width > 0) return width;
    return 360;
  }

  /// Border follows the fill — a slightly darker/richer tone of [bgColor].
  static Color borderColorForBg(int bgColor) {
    final hsl = HSLColor.fromColor(Color(bgColor));
    final lightness = (hsl.lightness * 0.78).clamp(0.15, 0.92);
    final saturation = (hsl.saturation * 1.05).clamp(0.0, 1.0);
    return hsl.withLightness(lightness).withSaturation(saturation).toColor();
  }

  static int _modified(String path) {
    try {
      return File(path).lastModifiedSync().millisecondsSinceEpoch;
    } catch (_) {
      return 0;
    }
  }

  bool get _iosGlass =>
      iosGlass && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final raw = Color(bgColor);
    final opacity = raw.a == 0
        ? 0.0
        : (raw.a < 1 ? raw.a : (bgOpacity / 100).clamp(0.0, 1.0));
    final color = raw.withValues(alpha: opacity);
    final meFactor = (meScale / 100).clamp(
      DdayController.scaleMin / 100,
      DdayController.charScaleMax / 100,
    );
    final friendFactor = (friendScale / 100).clamp(
      DdayController.scaleMin / 100,
      DdayController.charScaleMax / 100,
    );
    final meW = charW * meFactor;
    final meH = charH * meFactor;
    final friendW = charW * friendFactor;
    final friendH = charH * friendFactor;
    final mePos = TogetherCharacterBounds.me(
      x: meX,
      y: meY,
      width: width,
      height: height,
      charW: meW,
      charH: meH,
      art: CharacterArtInsets.forAsset(me.assetPath),
    );
    final friendPos = TogetherCharacterBounds.me(
      x: friendX,
      y: friendY,
      width: width,
      height: height,
      charW: friendW,
      charH: friendH,
      art: friend == null
          ? CharacterArtInsets.none
          : CharacterArtInsets.forAsset(friend!.assetPath),
    );
    // Same outer corner the launcher clips, so the frame matches the home widget.
    final radius = (cornerRadius ?? 6.0).clamp(0.0, 40.0).toDouble();
    // Stay inside the rounded corner so letters are not clipped.
    final textBox = TogetherCheerLayout.innerSize(width, height, radius);
    final innerW = textBox.width;
    final innerH = textBox.height;
    final labelStyle = TogetherCheerLayout.style(
      isPixel: isPixel,
      textScale: textScale.toDouble(),
      font: textFont,
    ).copyWith(color: Color(textColor));

    Widget panTarget({
      required Widget child,
      required TogetherWidgetPanDelta? onPan,
      VoidCallback? onSelect,
      double rotation = 0,
      ValueChanged<double>? onRotate,
      VoidCallback? onPinchStart,
      ValueChanged<double>? onPinch,
    }) {
      final VoidCallback? onTap = onRotate != null
          ? () {
              onDragStart?.call();
              onRotate((rotation + 45) % 360);
              onDragEnd?.call();
            }
          : onSelect;
      if (onTap == null && onPan == null) return child;
      // Selected and resizable: one finger moves it, two fingers spread or
      // pinch to resize it. (A scale gesture covers both; it cannot be mixed
      // with a pan on the same detector.)
      if (onPan != null && onPinch != null) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onScaleStart: (_) {
            onSelect?.call();
            onDragStart?.call();
            onPinchStart?.call();
          },
          onScaleUpdate: (d) {
            if (d.pointerCount >= 2) {
              onPinch(d.scale);
            } else {
              onPan(d.focalPointDelta.dx, -d.focalPointDelta.dy);
            }
          },
          onScaleEnd: (_) => onDragEnd?.call(),
          child: child,
        );
      }
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onPanStart: onPan == null
            ? null
            : (_) {
                onSelect?.call();
                onDragStart?.call();
              },
        onPanUpdate: onPan == null
            ? null
            : (d) => onPan(d.delta.dx, -d.delta.dy),
        onPanEnd: onPan == null
            ? null
            : (_) {
                onDragEnd?.call();
              },
        onPanCancel: onPan == null
            ? null
            : () {
                onDragEnd?.call();
              },
        child: child,
      );
    }

    Widget sprite({
      required String asset,
      required double spriteW,
      required double spriteH,
      required bool highlight,
      required TogetherWidgetPanDelta? onPan,
      required VoidCallback? onSelect,
      double rotation = 0,
      ValueChanged<double>? onRotate,
      VoidCallback? onPinchStart,
      ValueChanged<double>? onPinch,
      bool art = true,
    }) {
      final artGap = CharacterArtInsets.forAsset(asset).gaps(spriteW, spriteH);
      // The rotate handle is drawn by the preview itself (see
      // characterKnobs), because it follows the head and so can leave this box.
      return SizedBox(
        width: spriteW,
        height: spriteH,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              bottom: 0,
              width: spriteW,
              height: spriteH,
              child: panTarget(
                onPan: onPan,
                onSelect: onSelect,
                rotation: rotation,
                onRotate: onRotate,
                onPinchStart: onPinchStart,
                onPinch: onPinch,
                child: Transform.rotate(
                  alignment: Alignment.center,
                  angle: rotation * math.pi / 180,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: art ? 1 : 0,
                        child: characterImage(
                          asset,
                          width: spriteW,
                          height: spriteH,
                          fit: BoxFit.contain,
                          cacheWidth: _decodePx(
                            context,
                            math.max(spriteW, spriteH),
                          ),
                          gaplessPlayback: true,
                          filterQuality: rotation % 90 == 0 && isPixel
                              ? FilterQuality.none
                              : FilterQuality.medium,
                          isAntiAlias: !isPixel || rotation % 90 != 0,
                        ),
                      ),
                      // Same dashed frame as the art, so it turns with the sprite.
                      if (highlight)
                        Positioned(
                          left: artGap.left,
                          top: artGap.top,
                          width: math.max(
                            1.0,
                            spriteW - artGap.left - artGap.right,
                          ),
                          height: math.max(
                            1.0,
                            spriteH - artGap.top - artGap.bottom,
                          ),
                          child: const IgnorePointer(
                            child: CustomPaint(painter: _PixelSelectPainter()),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final orderedCrowd = crowd == null
        ? const <TogetherPreviewSprite>[]
        : [
            // Others first (a selected friend on top of them), me last, so
            // my character always stays in front. Order kept otherwise.
            for (final p in crowd!)
              if (!p.isMe && !p.highlight) p,
            for (final p in crowd!)
              if (!p.isMe && p.highlight) p,
            for (final p in crowd!)
              if (p.isMe) p,
          ];

    /// [art]: the drawn characters (clipped to the background, no input).
    /// Otherwise: invisible hit area + selection outline + rotate knob, left
    /// unclipped so handles near the edge stay usable.
    List<Widget> spriteLayer({required bool art}) {
      final meSprite = Positioned(
        key: const ValueKey('together-me'),
        left: 4 + mePos.x,
        bottom: mePos.y,
        child: sprite(
          asset: me.assetPath,
          spriteW: meW,
          spriteH: meH,
          highlight: !art && highlightMe,
          onPan: art ? null : onMePan,
          onSelect: art ? null : onMeSelect,
          onPinchStart: art ? null : onMePinchStart,
          onPinch: art ? null : onMePinch,
          art: art,
        ),
      );
      final friendSprite = friend == null
          ? null
          : Positioned(
              key: const ValueKey('together-friend'),
              left: 4 + friendPos.x,
              bottom: friendPos.y,
              child: sprite(
                asset: friend!.assetPath,
                spriteW: friendW,
                spriteH: friendH,
                highlight: !art && highlightFriend,
                onPan: art ? null : onFriendPan,
                onSelect: art ? null : onFriendSelect,
                onPinchStart: art ? null : onFriendPinchStart,
                onPinch: art ? null : onFriendPinch,
                art: art,
              ),
            );
      if (crowd != null) {
        return [
          for (final person in orderedCrowd)
            Positioned(
              key: ValueKey('together-${person.keyId}'),
              left: 4 + person.x,
              bottom: person.y,
              child: sprite(
                asset: person.assetPath,
                spriteW: charW * person.scale,
                spriteH: charH * person.scale,
                highlight: !art && person.highlight,
                onPan: art ? null : person.onPan,
                onSelect: art ? null : person.onSelect,
                rotation: person.rotation,
                onRotate: art ? null : person.onRotate,
                onPinchStart: art ? null : person.onPinchStart,
                onPinch: art ? null : person.onPinch,
                art: art,
              ),
            ),
        ];
      }
      // Me last: my character is always in front.
      return [?friendSprite, meSprite];
    }

    final bubbleBoxes = [
      for (final b in bubbles)
        TogetherBubbleLayout.size(
          b.bubble.text,
          isPixel: isPixel,
          font: textFont,
          scale: b.bubble.scale,
          sticker: b.bubble.sticker,
        ),
    ];
    Offset bubbleAt(int i) => TogetherBubbleLayout.topLeft(
      bubbles[i].bubble,
      bubbleBoxes[i],
      width,
      height,
    );

    final hasImage = bgAssetPath != null && bgAssetPath!.isNotEmpty;
    final rotatingText = highlightText && onTextRotate != null;

    /// The rotate handle sits just past the head of whatever is selected, in
    /// the direction it points now, so it turns with the picture: you hold
    /// the head and turn it. [halfExtent] is the distance from [center] to
    /// the top edge of the drawn thing; [degrees] is its clockwise rotation.
    /// The handle stays inside the card (the card is where touches land), and
    /// the drag math is told how far the real center is from the handle.
    Widget rotateKnob({
      required Key key,
      required Offset center,
      required double halfExtent,
      required double degrees,
      required ValueChanged<double> onRotate,
    }) {
      const knob = 36.0;
      const clearance = 16.0;
      final rad = degrees * math.pi / 180;
      final reach = halfExtent + clearance;
      final wanted = center + Offset(math.sin(rad), -math.cos(rad)) * reach;
      final at = Offset(
        wanted.dx.clamp(knob / 2, math.max(knob / 2, width - knob / 2)),
        wanted.dy.clamp(knob / 2, math.max(knob / 2, height - knob / 2)),
      );
      return Positioned(
        key: key,
        left: at.dx - knob / 2,
        top: at.dy - knob / 2,
        width: knob,
        height: knob,
        child: _RotateKnob(
          centerOffset: center - at,
          onRotate: onRotate,
          onDragStart: onDragStart,
          onDragEnd: onDragEnd,
        ),
      );
    }

    // Characters in the crowd: sprite box center and the drawn head's reach.
    List<Widget> characterKnobs() {
      final people = crowd;
      if (people == null) return const [];
      return [
        for (final person in people)
          if (person.highlight && person.onRotate != null)
            () {
              final w = charW * person.scale;
              final h = charH * person.scale;
              final gap = CharacterArtInsets.forAsset(
                person.assetPath,
              ).gaps(w, h);
              return rotateKnob(
                key: ValueKey('together-knob-${person.keyId}'),
                center: Offset(4 + person.x + w / 2, height - person.y - h / 2),
                halfExtent: math.max(0.0, h / 2 - gap.top),
                degrees: person.rotation,
                onRotate: person.onRotate!,
              );
            }(),
      ];
    }

    final shownLabel = TogetherCheerLayout.wrapStyled(
      labelListenable?.value ?? label,
      labelStyle,
    );
    // Lines are fixed by the shared wrap width; only scale them to fit.
    final measure = TextPainter(
      text: TextSpan(
        text: shownLabel.isEmpty ? ' ' : shownLabel,
        style: labelStyle,
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final rawW = measure.width;
    final rawH = measure.height;
    measure.dispose();
    final fit = rawW <= 0 || rawH <= 0
        ? 1.0
        : math.min(1.0, math.min(innerW / rawW, innerH / rawH));
    final textH = rawH * fit;
    // Moving stays on the letters. Turning uses the same handle as a character.
    // The letters themselves are drawn in a separate clipped layer so a long
    // rotated line is cut at the card edge, the same way the home widget clips.
    final cheer = panTarget(
      onPan: onTextPan,
      onSelect: onTextSelect,
      onPinchStart: onTextPinchStart,
      onPinch: onTextPinch,
      child: const SizedBox.expand(),
    );
    final cheerVisual = Transform.rotate(
      alignment: Alignment.center,
      angle: textRotation * math.pi / 180,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Stack(
          children: [
            _LiveCheerText(
              label: label,
              labelListenable: labelListenable,
              style: labelStyle,
            ),
            if (highlightText)
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _PixelSelectPainter()),
                ),
              ),
          ],
        ),
      ),
    );

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: hasImage
            ? Colors.transparent
            : (_iosGlass && opacity <= 0.01
                  ? Colors.transparent
                  : (opacity <= 0.01 ? Colors.transparent : color)),
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.none,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // iPhone "투명": the registered home photo. Other themes preview as
          // the theme alone; the widget still lays the photo under them.
          if (!hasImage && _iosGlass && iosWallpaperPath != null)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Image.file(
                        File(iosWallpaperPath!),
                        // Same file name after a change: the time reloads it.
                        key: ValueKey(
                          '$iosWallpaperPath|${_modified(iosWallpaperPath!)}',
                        ),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
                    const ColoredBox(color: Color(0x29FFFFFF)),
                  ],
                ),
              ),
            )
          // iPhone “투명”: frosted glass. Other themes stay full-strength.
          else if (!hasImage && _iosGlass)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          TogetherBgTheme.iosGlassHighlight,
                          TogetherBgTheme.iosGlassFill,
                          TogetherBgTheme.iosGlassShade,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (hasImage)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: _backgroundImage(
                        context,
                        bgAssetPath!,
                        isPixel,
                        width,
                      ),
                    ),
                    if (PolaroidFrame.isFramed(bgAssetPath))
                      PolaroidFrame(radius: radius),
                  ],
                ),
              ),
            ),
          // Behind characters / cheer / bubbles so empty taps clear selection.
          if (onBlankTap != null)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onBlankTap,
              ),
            ),
          Positioned(
            left: (width - innerW) / 2 + textX,
            top: (height - innerH) / 2 - textY,
            width: innerW,
            height: innerH,
            child: cheer,
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                  children: [
                    Positioned(
                      left: (width - innerW) / 2 + textX,
                      top: (height - innerH) / 2 - textY,
                      width: innerW,
                      height: innerH,
                      child: cheerVisual,
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Characters are clipped to the background exactly like the home
          // widget, so anything past the edge looks cut off here too.
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (FilmLook.isOn(bgAssetPath))
                      Positioned.fill(
                        child: ColorFiltered(
                          colorFilter: FilmLook.filter,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: spriteLayer(art: true),
                          ),
                        ),
                      )
                    else
                      ...spriteLayer(art: true),
                    for (final sign in signs)
                      Positioned(
                        left: sign.center.dx - sign.size.width / 2,
                        top: sign.center.dy - sign.size.height / 2,
                        child: TogetherSignView(sign: sign, font: textFont),
                      ),
                    if (FilmLook.isOn(bgAssetPath))
                      Positioned.fill(
                        child: Image.asset(
                          FilmLook.overlay,
                          fit: BoxFit.fill,
                          filterQuality: isPixel
                              ? FilterQuality.none
                              : FilterQuality.medium,
                          gaplessPlayback: true,
                        ),
                      ),
                    for (final peg in pegs)
                      Positioned.fromRect(
                        key: ValueKey('peg-${peg.uid}'),
                        rect: Rect.fromCenter(
                          center: peg.center,
                          width: peg.size.width,
                          height: peg.size.height,
                        ),
                        child: Transform.rotate(
                          angle: peg.rotation * math.pi / 180,
                          child: Image.asset(
                            peg.asset,
                            fit: BoxFit.fill,
                            filterQuality: FilterQuality.medium,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    for (var i = 0; i < bubbles.length; i++)
                      Positioned(
                        key: ValueKey('bubble-art-${bubbles[i].bubble.id}'),
                        left: bubbleAt(i).dx,
                        top: bubbleAt(i).dy,
                        child: Transform.rotate(
                          angle: bubbles[i].bubble.rotation * math.pi / 180,
                          child: switch (TogetherSticker.styleFor(
                            bubbles[i].bubble.sticker,
                          )) {
                            final style? => SizedBox(
                              width: bubbleBoxes[i].width,
                              height: bubbleBoxes[i].height,
                              child: Image.asset(
                                style.asset,
                                fit: BoxFit.fill,
                                filterQuality: isPixel
                                    ? FilterQuality.none
                                    : FilterQuality.medium,
                                gaplessPlayback: true,
                              ),
                            ),
                            null => TogetherBubbleView(
                              text: bubbles[i].bubble.text,
                              tail: bubbles[i].bubble.tail,
                              isPixel: isPixel,
                              font: textFont,
                              textColor: bubbles[i].bubble.textColorOn(
                                textColor,
                              ),
                              scale: bubbles[i].bubble.scale,
                            ),
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          ...spriteLayer(art: false),
          // Translucent and tap only: a tap edits the name even when a
          // character stands there, while a drag still moves the character.
          if (onSignTap != null)
            for (final sign in signs.where((s) => s.isEditable))
              Positioned.fromRect(
                key: ValueKey('sign-hit-${sign.onLeft ? 'left' : 'right'}'),
                rect: sign.hitBox,
                child: Semantics(
                  button: true,
                  label: sign.text,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => onSignTap!(sign.onLeft),
                  ),
                ),
              ),
          // Bubbles sit on top of the characters, so their hit boxes do too.
          for (var i = 0; i < bubbles.length; i++)
            Positioned(
              key: ValueKey('bubble-hit-${bubbles[i].bubble.id}'),
              left: bubbleAt(i).dx,
              top: bubbleAt(i).dy,
              width: bubbleBoxes[i].width,
              height: bubbleBoxes[i].height,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: bubbles[i].onEdit ?? bubbles[i].onSelect,
                onPanStart: bubbles[i].onPan == null
                    ? null
                    : (_) {
                        bubbles[i].onSelect?.call();
                        onDragStart?.call();
                      },
                onPanUpdate: bubbles[i].onPan == null
                    ? null
                    : (d) => bubbles[i].onPan!(d.delta.dx, -d.delta.dy),
                onPanEnd: bubbles[i].onPan == null
                    ? null
                    : (_) => onDragEnd?.call(),
                onPanCancel: bubbles[i].onPan == null
                    ? null
                    : () => onDragEnd?.call(),
                child: bubbles[i].highlight
                    ? IgnorePointer(
                        child: Transform.rotate(
                          angle: bubbles[i].bubble.rotation * math.pi / 180,
                          child: const CustomPaint(
                            painter: _PixelSelectPainter(),
                          ),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          // Rotate handles, last so nothing covers them: they follow the
          // head of the selected character, bubble or text.
          ...characterKnobs(),
          for (var i = 0; i < bubbles.length; i++)
            if (bubbles[i].highlight && bubbles[i].onRotate != null)
              rotateKnob(
                key: ValueKey('bubble-knob-${bubbles[i].bubble.id}'),
                center: Offset(
                  bubbleAt(i).dx + bubbleBoxes[i].width / 2,
                  bubbleAt(i).dy + bubbleBoxes[i].height / 2,
                ),
                halfExtent: bubbleBoxes[i].height / 2,
                degrees: bubbles[i].bubble.rotation.toDouble(),
                onRotate: bubbles[i].onRotate!,
              ),
          if (rotatingText)
            rotateKnob(
              key: const ValueKey('text-knob'),
              // The letters turn about the middle of the text box.
              center: Offset(
                (width - innerW) / 2 + textX + innerW / 2,
                (height - innerH) / 2 - textY + innerH / 2,
              ),
              halfExtent: textH / 2,
              degrees: textRotation.toDouble(),
              onRotate: onTextRotate!,
            ),
        ],
      ),
    );
  }
}

/// Cheer label that follows typing without rebuilding the rest of the preview.
class _LiveCheerText extends StatelessWidget {
  const _LiveCheerText({
    required this.label,
    required this.style,
    this.labelListenable,
  });

  final String label;
  final TextStyle style;
  final ValueNotifier<String>? labelListenable;

  @override
  Widget build(BuildContext context) {
    final listenable = labelListenable;
    if (listenable == null) return _text(label);
    return ValueListenableBuilder<String>(
      valueListenable: listenable,
      builder: (context, draft, _) => _text(draft),
    );
  }

  Widget _text(String value) {
    // Same line breaks as the home widget on every device.
    final shown = TogetherCheerLayout.wrapStyled(value, style);
    return Text(
      shown.isEmpty ? ' ' : shown,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      style: style,
    );
  }
}

/// 1px dashed outline so the selected character reads as pixel art.
class _PixelSelectPainter extends CustomPainter {
  const _PixelSelectPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dark = Paint()
      ..color = const Color(0xFF1A1A22)
      ..isAntiAlias = false;
    final light = Paint()
      ..color = const Color(0xFFFFF6E8)
      ..isAntiAlias = false;
    final w = size.width.floor();
    final h = size.height.floor();
    if (w < 2 || h < 2) return;
    void pixel(int x, int y, bool lightOn) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
        lightOn ? light : dark,
      );
    }

    for (var x = 0; x < w; x++) {
      final lightOn = (x ~/ 2).isEven;
      pixel(x, 0, lightOn);
      pixel(x, h - 1, lightOn);
    }
    for (var y = 1; y < h - 1; y++) {
      final lightOn = (y ~/ 2).isEven;
      pixel(0, y, lightOn);
      pixel(w - 1, y, lightOn);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Drag handle shown above the selected character in the widget decorator.
class _RotateKnob extends StatefulWidget {
  const _RotateKnob({
    required this.centerOffset,
    required this.onRotate,
    this.onDragStart,
    this.onDragEnd,
  });

  /// From the middle of this handle to the middle of what it turns.
  final Offset centerOffset;
  final ValueChanged<double> onRotate;
  final VoidCallback? onDragStart;
  final VoidCallback? onDragEnd;

  @override
  State<_RotateKnob> createState() => _RotateKnobState();
}

class _RotateKnobState extends State<_RotateKnob> {
  /// Degrees from the center of what is turned to the finger.
  /// 0 is upright. The same angle turns the picture so the head points at the
  /// finger. The handle sits on the head, so a new grab never makes it jump.
  double _degrees(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    final center = box.localToGlobal(
      box.size.center(Offset.zero) + widget.centerOffset,
    );
    final delta = global - center;
    return math.atan2(delta.dx, -delta.dy) * 180 / math.pi;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) {
        widget.onDragStart?.call();
        widget.onRotate(_degrees(details.globalPosition));
      },
      onPanUpdate: (details) {
        widget.onRotate(_degrees(details.globalPosition));
      },
      onPanEnd: (_) => widget.onDragEnd?.call(),
      onPanCancel: () => widget.onDragEnd?.call(),
      child: const Center(
        child: Icon(
          Icons.rotate_right_rounded,
          size: 22,
          color: Color(0xFF5C5348),
        ),
      ),
    );
  }
}

/// Keeps a character sprite fully inside the widget background.
abstract final class TogetherCharacterBounds {
  static ({double x, double y}) me({
    required double x,
    required double y,
    required double width,
    required double height,
    required double charW,
    required double charH,
    CharacterArtInsets art = CharacterArtInsets.none,
  }) {
    // Bound the drawn art, not the sprite box: the image is contained in a
    // 3:4 box and each character has its own transparent margins, so the
    // box edge kept a standing character away from the walls and floor.
    // Sprite left = 4 + x, bottom = y.
    final gap = art.gaps(charW, charH);
    final loX = -4 - gap.left;
    final maxX = width - 4 - charW + gap.right;
    final hiX = maxX < loX ? loX : maxX;
    final loY = -gap.bottom;
    final maxY = height - charH + gap.top;
    final hiY = maxY < loY ? loY : maxY;
    return (x: x.clamp(loX, hiX).toDouble(), y: y.clamp(loY, hiY).toDouble());
  }

  static ({double x, double y}) friend({
    required double x,
    required double y,
    required double width,
    required double height,
    required double charW,
    required double charH,
    CharacterArtInsets art = CharacterArtInsets.none,
  }) {
    return me(
      x: x,
      y: y,
      width: width,
      height: height,
      charW: charW,
      charH: charH,
      art: art,
    );
  }
}
