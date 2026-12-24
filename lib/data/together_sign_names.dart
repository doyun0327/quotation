import 'package:quotation/data/auth_controller.dart';
import 'package:quotation/data/blocked_users_controller.dart';
import 'package:quotation/data/dday_controller.dart';
import 'package:quotation/data/together_crowd_layout.dart';
import 'package:quotation/data/together_signs.dart';

/// Whose name goes on which signature line of a contract background.
abstract final class TogetherSignNames {
  /// Everyone in the room and their nickname by uid, the host first. Empty
  /// for someone blocked or without one.
  static Map<String, String> everyone(
    DdayItem room, {
    required String? myNickname,
  }) {
    final me = authController.viewerUid;
    String nickname(String uid) {
      if (uid == me) return myNickname?.trim() ?? '';
      if (blockedUsersController.isBlocked(uid)) return '';
      for (final friend in room.friends) {
        if (friend.uid == uid) return friend.displayName?.trim() ?? '';
      }
      return '';
    }

    return {
      for (final person in TogetherCrowdLayout.roster(
        myUid: me,
        myCharacterId: '',
        myIds: authController.myIds,
        hostUid: room.cloudOwnerUid,
        friends: room.friends,
      ))
        person.uid: nickname(person.uid),
    };
  }

  /// The host is always on the left and the first friend on the right, so
  /// every phone in the room shows the same contract. A typed name wins over
  /// the nickname. Empty when nobody is there yet.
  ///
  /// [myNickname] is passed in because the push isolate has no signed-in
  /// AuthController (see UserProfileSync.savedNickname).
  static ({String left, String right}) forRoom(
    DdayItem room, {
    required TogetherSigns signs,
    required String? myNickname,
  }) {
    final nicknames = everyone(room, myNickname: myNickname).values.toList();
    String nickname(int index) =>
        index < nicknames.length ? nicknames[index] : '';

    String pick(String typed, String by, int index) =>
        typed.isNotEmpty &&
            !blockedUsersController.hidesSign(room.id, typed, by: by)
        ? typed
        : nickname(index);

    return (
      left: pick(signs.left, signs.leftBy, 0),
      right: pick(signs.right, signs.rightBy, 1),
    );
  }
}
