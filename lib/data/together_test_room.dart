import 'package:quotation/data/dday_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The two-phone test room from early builds no longer exists. This only
/// removes it from phones that joined it back then; it cannot be joined.
abstract final class LegacyTestRoom {
  static const roomId = 'together-test-room';
  static const _enabledKey = 'together_test_room_enabled';
  static const _previousPinKey = 'together_test_room_previous_pin';

  static Future<void> cleanUp() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_enabledKey);
    await prefs.remove(_previousPinKey);
    if (ddayController.items.any((e) => e.id == roomId)) {
      await ddayController.markLeft(roomId);
      await ddayController.remove(roomId);
    }
  }
}
