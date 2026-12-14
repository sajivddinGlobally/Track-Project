import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:track_loved/core/Utils/SecureHiveHelper.dart';

/// Persists child-initiated actions awaiting parent approval (location ON/OFF,
/// connect invite, accept invite) so repeated taps cannot send duplicate
/// approval requests to the parent until the parent approves/rejects.
class ChildPendingApprovalHelper {
  static const Duration _pendingTtl = Duration(hours: 24);

  static String _userSuffix(Box box) {
    final uid =
        box.get('userId')?.toString() ??
        box.get('id')?.toString() ??
        box.get('email')?.toString() ??
        'default';
    return uid.trim().isEmpty ? 'default' : uid.trim();
  }

  static String _locationKey(Box box) =>
      'child_pending_location_${_userSuffix(box)}';
  static String _inviteKey(Box box) =>
      'child_pending_invite_${_userSuffix(box)}';
  static String _acceptKey(Box box) =>
      'child_pending_accept_${_userSuffix(box)}';

  static Future<Box> _ensureBox() async {
    return Hive.isBoxOpen('userdata')
        ? Hive.box('userdata')
        : await SecureHiveHelper.openUserDataBox();
  }

  static Map<String, dynamic> _readMapSync(Box box, String key) {
    final raw = box.get(key);
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    } else if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return <String, dynamic>{};
  }

  static bool _isFresh(int? ts) {
    if (ts == null) return false;
    final ageMs = DateTime.now().millisecondsSinceEpoch - ts;
    return ageMs >= 0 && ageMs < _pendingTtl.inMilliseconds;
  }

  static bool isLocationPending(String friendId, {bool? currentServerValue}) {
    if (friendId.isEmpty || !Hive.isBoxOpen('userdata')) return false;
    final box = Hive.box('userdata');
    final map = _readMapSync(box, _locationKey(box));
    final entry = map[friendId];
    if (entry is! Map) return false;

    final ts = entry['ts'] is int ? entry['ts'] as int : null;
    if (!_isFresh(ts)) {
      clearLocationPending(friendId);
      return false;
    }

    // If server state now matches the requested value, parent already approved.
    if (currentServerValue != null &&
        entry['requested'] is bool &&
        entry['requested'] == currentServerValue) {
      clearLocationPending(friendId);
      return false;
    }

    return true;
  }

  static Future<void> markLocationPending(
    String friendId, {
    required bool previous,
    required bool requested,
  }) async {
    if (friendId.isEmpty) return;
    final box = await _ensureBox();
    final map = _readMapSync(box, _locationKey(box));
    map[friendId] = {
      'previous': previous,
      'requested': requested,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    await box.put(_locationKey(box), jsonEncode(map));
  }

  static Future<void> clearLocationPending(String friendId) async {
    if (friendId.isEmpty) return;
    final box = await _ensureBox();
    final map = _readMapSync(box, _locationKey(box));
    if (map.remove(friendId) != null) {
      await box.put(_locationKey(box), jsonEncode(map));
    }
  }

  static bool isInvitePending(String userId) {
    if (userId.isEmpty || !Hive.isBoxOpen('userdata')) return false;
    final box = Hive.box('userdata');
    final map = _readMapSync(box, _inviteKey(box));
    final ts = map[userId] is int ? map[userId] as int : null;
    if (!_isFresh(ts)) {
      if (map.containsKey(userId)) clearInvitePending(userId);
      return false;
    }
    return true;
  }

  static Future<void> markInvitePending(String userId) async {
    if (userId.isEmpty) return;
    final box = await _ensureBox();
    final map = _readMapSync(box, _inviteKey(box));
    map[userId] = DateTime.now().millisecondsSinceEpoch;
    await box.put(_inviteKey(box), jsonEncode(map));
  }

  static Future<void> clearInvitePending(String userId) async {
    if (userId.isEmpty) return;
    final box = await _ensureBox();
    final map = _readMapSync(box, _inviteKey(box));
    if (map.remove(userId) != null) {
      await box.put(_inviteKey(box), jsonEncode(map));
    }
  }

  static bool isAcceptPending(String requestId) {
    if (requestId.isEmpty || !Hive.isBoxOpen('userdata')) return false;
    final box = Hive.box('userdata');
    final map = _readMapSync(box, _acceptKey(box));
    final ts = map[requestId] is int ? map[requestId] as int : null;
    if (!_isFresh(ts)) {
      if (map.containsKey(requestId)) clearAcceptPending(requestId);
      return false;
    }
    return true;
  }

  static Future<void> markAcceptPending(String requestId) async {
    if (requestId.isEmpty) return;
    final box = await _ensureBox();
    final map = _readMapSync(box, _acceptKey(box));
    map[requestId] = DateTime.now().millisecondsSinceEpoch;
    await box.put(_acceptKey(box), jsonEncode(map));
  }

  static Future<void> clearAcceptPending(String requestId) async {
    if (requestId.isEmpty) return;
    final box = await _ensureBox();
    final map = _readMapSync(box, _acceptKey(box));
    if (map.remove(requestId) != null) {
      await box.put(_acceptKey(box), jsonEncode(map));
    }
  }

  /// Clears matching pending locks when `parent_approval_result` arrives.
  static Future<void> clearFromNotificationData(
    Map<String, dynamic> data,
  ) async {
    final box = await _ensureBox();
    final actionType = data['actionType']?.toString().toLowerCase().trim() ?? '';
    final targetId =
        (data['targetUserId'] ??
                data['friendId'] ??
                data['receiverId'] ??
                data['requestId'])
            ?.toString()
            .trim();

    Future<void> clearKey(String key) async {
      if (targetId != null && targetId.isNotEmpty) {
        final map = _readMapSync(box, key);
        if (map.remove(targetId) != null) {
          await box.put(key, jsonEncode(map));
          return;
        }
      }
      await box.delete(key);
    }

    if (actionType == 'location_share_on' ||
        actionType == 'location_share_off') {
      await clearKey(_locationKey(box));
    } else if (actionType == 'send_invite') {
      await clearKey(_inviteKey(box));
    } else if (actionType == 'accept_invite') {
      await clearKey(_acceptKey(box));
    } else {
      await box.delete(_locationKey(box));
      await box.delete(_inviteKey(box));
      await box.delete(_acceptKey(box));
    }
  }
}
