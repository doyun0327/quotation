import 'package:flutter/painting.dart';

/// The film-camera background develops the characters along with the photo:
/// their colors fade ([filter]) and the light leak, vignette and grain lie
/// over them ([overlay], see-through, card-sized). Bubbles and stickers stay
/// crisp. Android draws the same in DdayWidgetVisuals.kt.
abstract final class FilmLook {
  static const _photo = 'assets/images/widgetbackground/widget_film.webp';
  static const overlay =
      'assets/images/widgetbackground/widget_film_over.webp';

  static bool isOn(String? bgPath) => bgPath != null && bgPath.endsWith(_photo);

  /// Softer colors, lifted blacks, a little warmth. Kept mild: the widget is
  /// small and faces must stay readable.
  static const matrix = <double>[
    0.705, 0.147, 0.015, 0, 30, //
    0.044, 0.788, 0.015, 0, 23, //
    0.043, 0.143, 0.617, 0, 22, //
    0, 0, 0, 1, 0,
  ];

  static const filter = ColorFilter.matrix(matrix);
}
