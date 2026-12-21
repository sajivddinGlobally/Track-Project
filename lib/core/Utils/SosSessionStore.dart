import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:track_loved/core/Utils/BackgroundLocationService.dart';
import 'package:track_loved/core/Utils/SecureHiveHelper.dart';

/// Remembers that this user triggered an SOS.
///
/// While it is active, the Dashboard's location stream also pushes every new
/// position to the SOS session (/sos/update-location), so the people who got
/// the alert keep seeing live movement instead of only the trigger point.
///
/// Every SOS button (Dashboard, Network Location Permissions, Search Loved
/// Ones) must call [markActive] after a successful trigger.
class SosSessionStore {
  SosSessionStore._();

  static const String _kActiveSosId = 'active_sos_id';
  static const String _kActiveSosStartedAt = 'active_sos_started_at';

  /// Live location is sent to the SOS session until the server ends it
  /// (4xx on update-location) or this window passes.
  static const Duration trackingWindow = Duration(hours: 2);

  /// Bumped on every new SOS so the Dashboard can make sure its location
  /// stream is running (permission may have been granted in the SOS flow).
  static final ValueNotifier<int> sosStartedNotifier = ValueNotifier<int>(0);

  static Future<void> markActive(String? sosId) async {
    final box = Hive.isBoxOpen(SecureHiveHelper.boxName)
        ? Hive.box(SecureHiveHelper.boxName)
        : await SecureHiveHelper.openUserDataBox();
    final now = DateTime.now();
    await box.put(_kActiveSosStartedAt, now.toIso8601String());
    if (sosId != null && sosId.isNotEmpty) {
      await box.put(_kActiveSosId, sosId);
    } else {
      await box.delete(_kActiveSosId);
    }
    await BackgroundLocationService.syncSos(
      activeUntil: now.add(trackingWindow),
    );
    sosStartedNotifier.value++;
  }

  static DateTime? activeUntil() {
    if (!Hive.isBoxOpen(SecureHiveHelper.boxName)) return null;
    final box = Hive.box(SecureHiveHelper.boxName);
    final startedAt = DateTime.tryParse(
      box.get(_kActiveSosStartedAt)?.toString() ?? '',
    );
    if (startedAt == null) return null;
    final until = startedAt.add(trackingWindow);
    if (DateTime.now().isAfter(until)) {
      clear();
      return null;
    }
    return until;
  }

  static bool isActive() => activeUntil() != null;

  static void clear() {
    if (Hive.isBoxOpen(SecureHiveHelper.boxName)) {
      final box = Hive.box(SecureHiveHelper.boxName);
      box.delete(_kActiveSosId);
      box.delete(_kActiveSosStartedAt);
    }
    BackgroundLocationService.syncSos(activeUntil: null);
  }
}
