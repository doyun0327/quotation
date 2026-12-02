import 'package:flutter/foundation.dart';

/// Debug-console trace of Together push handling (`DEARLY_PUSH ...` lines).
/// Nothing is stored on the device and nothing is shown in the app.
abstract final class PushTrace {
  static Future<void> add(String text) {
    debugPrint('DEARLY_PUSH $text');
    return Future.value();
  }
}
