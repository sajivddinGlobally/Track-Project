import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge to the native Android `LocationTrackingService` so live location
/// updates keep running even when the app is minimized, swiped away from
/// recents, or after a device reboot (when background location is allowed).
class BackgroundLocationService {
  BackgroundLocationService._();

  static const MethodChannel _channel = MethodChannel(
    'com.trackLovedOne/background_location',
  );

  static const String defaultBaseUrl = 'https://api.tracklovedones.com';

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> start({
    required String token,
    String baseUrl = defaultBaseUrl,
  }) async {
    if (!isSupported || token.trim().isEmpty) return false;
    try {
      final started = await _channel.invokeMethod<bool>('start', {
        'token': token.trim(),
        'baseUrl': baseUrl,
      });
      log('[BackgroundLocation] start -> $started');
      return started ?? false;
    } catch (e) {
      log('[BackgroundLocation] start failed: $e');
      return false;
    }
  }

  static Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('stop');
      log('[BackgroundLocation] stopped');
    } catch (e) {
      log('[BackgroundLocation] stop failed: $e');
    }
  }

  static Future<void> syncSos({DateTime? activeUntil}) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('syncSos', {
        'activeUntilMs': activeUntil?.millisecondsSinceEpoch ?? 0,
      });
    } catch (e) {
      log('[BackgroundLocation] syncSos failed: $e');
    }
  }

  static Future<bool> isRunning() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isRunning') ?? false;
    } catch (_) {
      return false;
    }
  }
}
