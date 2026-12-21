import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Flutter bridge to the native Android [BackgroundLocationService].
///
/// Runs live location tracking & 1-minute heartbeats in a detached Android
/// foreground service (`stopWithTask="false"`, `START_STICKY`) so tracking
/// stays active even when the app is minimized or swiped from Recent Apps.
/// On non-Android platforms all methods safely no-op.
class BackgroundLocationService {
  BackgroundLocationService._();

  static const MethodChannel _channel = MethodChannel(
    'com.trackLovedOne/background_location',
  );

  static const String defaultBaseUrl = 'https://api.tracklovedones.com';

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> start({
    required String token,
    String baseUrl = defaultBaseUrl,
    int sosStartedAtMs = 0,
    int sosWindowMs = 2 * 60 * 60 * 1000,
  }) async {
    if (!_isAndroid || token.trim().isEmpty) return false;
    try {
      final result = await _channel.invokeMethod<bool>('startService', {
        'token': token.trim(),
        'baseUrl': baseUrl,
        'sosStartedAtMs': sosStartedAtMs,
        'sosWindowMs': sosWindowMs,
      });
      return result == true;
    } catch (e) {
      log('[BgLocationBridge] start failed: $e');
      return false;
    }
  }

  static Future<void> stop() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stopService');
    } catch (e) {
      log('[BgLocationBridge] stop failed: $e');
    }
  }

  static Future<void> syncToken(String? token) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('syncToken', {
        'token': token?.trim() ?? '',
      });
    } catch (e) {
      log('[BgLocationBridge] syncToken failed: $e');
    }
  }

  static Future<void> updateSosSession({
    required int startedAtMs,
    int windowMs = 2 * 60 * 60 * 1000,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('updateSosSession', {
        'startedAtMs': startedAtMs,
        'windowMs': windowMs,
      });
    } catch (e) {
      log('[BgLocationBridge] updateSosSession failed: $e');
    }
  }

  static Future<bool> isServiceRunning() async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isServiceRunning');
      return result == true;
    } catch (e) {
      log('[BgLocationBridge] isServiceRunning failed: $e');
      return false;
    }
  }

  static Future<bool> isIgnoringBatteryOptimizations() async {
    if (!_isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>(
        'isIgnoringBatteryOptimizations',
      );
      return result == true;
    } catch (e) {
      log('[BgLocationBridge] isIgnoringBatteryOptimizations failed: $e');
      return false;
    }
  }

  static Future<void> requestIgnoreBatteryOptimizations() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
    } catch (e) {
      log('[BgLocationBridge] requestIgnoreBatteryOptimizations failed: $e');
    }
  }

  /// Shows a Google Play-compliant Prominent Disclosure dialog before
  /// requesting `ACCESS_BACKGROUND_LOCATION` ("Allow all the time").
  static Future<bool> showBackgroundLocationDisclosureDialog(
    BuildContext context, {
    required bool isHindi,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF0F3D38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFD4AF37), width: 1),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.location_on_rounded,
              color: Color(0xFFD4AF37),
              size: 26,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isHindi
                    ? 'बैकग्राउंड लोकेशन अनुमति'
                    : 'Allow Background Location',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          isHindi
              ? 'TrackLovedOnes आपकी सटीक लोकेशन तब भी इकट्ठा करता है जब ऐप बंद हो या उपयोग में न हो, ताकि आपके अधिकृत परिवार/विश्वसनीय संपर्क आपकी लाइव लोकेशन देख सकें और SOS आपातकाल के दौरान आपकी सुरक्षा सुनिश्चित हो सके।\n\nअगली स्क्रीन पर कृपया "Allow all the time" (हर समय अनुमति दें) चुनें।'
              : 'TrackLovedOnes collects your precise location data even when the app is closed or not in use to keep live location sharing active with your authorized trusted contacts and to support emergency SOS safety alerts.\n\nOn the next screen, please choose "Allow all the time".',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              isHindi ? 'अभी नहीं' : 'Not Now',
              style: const TextStyle(color: Colors.white60, fontSize: 14),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD4AF37),
              foregroundColor: const Color(0xFF072420),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              isHindi ? 'आगे बढ़ें' : 'Continue',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  /// Shows the Prominent Disclosure dialog and, if accepted, requests
  /// `Permission.locationAlways`. Also optionally prompts Battery Optimization
  /// exemption on Android so OEMs do not kill the tracking service.
  static Future<PermissionStatus> requestBackgroundLocationWithDisclosure(
    BuildContext context, {
    required bool isHindi,
    bool promptBatteryOptimization = true,
  }) async {
    final current = await Permission.locationAlways.status;
    if (current.isGranted) {
      if (promptBatteryOptimization && _isAndroid) {
        if (!await isIgnoringBatteryOptimizations()) {
          await requestIgnoreBatteryOptimizations();
        }
      }
      return current;
    }

    if (!context.mounted) return current;
    final accepted = await showBackgroundLocationDisclosureDialog(
      context,
      isHindi: isHindi,
    );
    if (!accepted) return current;

    final updated = await Permission.locationAlways.request();
    if (updated.isGranted && promptBatteryOptimization && _isAndroid) {
      if (!await isIgnoringBatteryOptimizations()) {
        await requestIgnoreBatteryOptimizations();
      }
    }
    return updated;
  }
}
