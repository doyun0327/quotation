import 'dart:io';

import 'package:flutter/widgets.dart';

/// A character picture from either the app's assets or a downloaded file
/// (characters made from a photo live in the app's support folder).
ImageProvider characterImageProvider(String path) {
  if (path.startsWith('assets/')) return AssetImage(path);
  return FileImage(File(path));
}

/// [Image.asset] for character pictures that may also be files.
Widget characterImage(
  String path, {
  double? width,
  double? height,
  BoxFit? fit,
  int? cacheWidth,
  int? cacheHeight,
  FilterQuality filterQuality = FilterQuality.none,
  bool isAntiAlias = false,
  bool gaplessPlayback = true,
  Alignment alignment = Alignment.center,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  if (path.startsWith('assets/')) {
    return Image.asset(
      path,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      filterQuality: filterQuality,
      isAntiAlias: isAntiAlias,
      gaplessPlayback: gaplessPlayback,
      alignment: alignment,
      errorBuilder: errorBuilder,
    );
  }
  return Image.file(
    File(path),
    width: width,
    height: height,
    fit: fit,
    cacheWidth: cacheWidth,
    cacheHeight: cacheHeight,
    filterQuality: filterQuality,
    isAntiAlias: isAntiAlias,
    gaplessPlayback: gaplessPlayback,
    alignment: alignment,
    errorBuilder: errorBuilder,
  );
}
