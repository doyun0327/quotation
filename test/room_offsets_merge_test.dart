import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_bubble.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved looks for one room, as another copy of the app (the push isolate)
/// writes them.
String savedRooms(String roomId, String words, int editedAt) => jsonEncode({
      'rooms': {
        roomId: {
          'bubbles': [
            const TogetherBubble(id: 'b1', text: '').copyWith(text: words).toJson(),
          ],
          'editedAt': editedAt,
        },
      },
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = 'dday_duo_offsets_v3';
  const room = 'room-1';

  test('an older saved copy does not roll back a newer bubble edit', () async {
    SharedPreferences.setMockInitialValues({key: savedRooms(room, 'old', 1)});
    final controller = DdayController();
    await controller.load();
    expect(controller.bubblesForRoom(room).single.text, 'old');

    await controller.setDuoOffsets(
      roomId: room,
      bubbles: [const TogetherBubble(id: 'b1', text: 'new')],
    );
    expect(controller.bubblesForRoom(room).single.text, 'new');

    // The push isolate writes its older copy of every room back.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, savedRooms(room, 'old', 1));

    await controller.reloadOffsetsFromPrefs();
    expect(controller.bubblesForRoom(room).single.text, 'new');
    await controller.load();
    expect(controller.bubblesForRoom(room).single.text, 'new');
  });

  test('a newer saved copy is taken', () async {
    SharedPreferences.setMockInitialValues({key: savedRooms(room, 'old', 1)});
    final controller = DdayController();
    await controller.load();

    final later = DateTime.now().millisecondsSinceEpoch + 60000;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, savedRooms(room, 'friend', later));

    await controller.reloadOffsetsFromPrefs();
    expect(controller.bubblesForRoom(room).single.text, 'friend');
  });
}
