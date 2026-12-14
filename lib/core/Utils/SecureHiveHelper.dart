import 'dart:convert';
import 'dart:developer';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Opens and migrates the `userdata` Hive box with AES encryption whose key is
/// stored in OS-backed secure storage (`FlutterSecureStorage`).
class SecureHiveHelper {
  SecureHiveHelper._();

  static const String boxName = 'userdata';
  static const String _keyStorageKey = 'hive_userdata_aes_key_v1';
  static const String _migratedKey = 'hive_userdata_migrated_v1';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static Future<Box<dynamic>>? _openingFuture;

  /// Returns the already-open `userdata` box or opens it with AES encryption.
  static Future<Box<dynamic>> openUserDataBox() async {
    if (Hive.isBoxOpen(boxName)) {
      return Hive.box(boxName);
    }
    final inFlight = _openingFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _openInternal();
    _openingFuture = future;
    try {
      return await future;
    } finally {
      _openingFuture = null;
    }
  }

  static Future<List<int>> _getOrCreateEncryptionKey() async {
    final encoded = await _secureStorage.read(key: _keyStorageKey);
    if (encoded != null && encoded.isNotEmpty) {
      try {
        final decoded = base64Url.decode(encoded);
        if (decoded.length == 32) {
          return decoded;
        }
      } catch (_) {}
    }
    final newKey = Hive.generateSecureKey();
    await _secureStorage.write(
      key: _keyStorageKey,
      value: base64UrlEncode(newKey),
    );
    return newKey;
  }

  static Future<Box<dynamic>> _openInternal() async {
    if (Hive.isBoxOpen(boxName)) {
      return Hive.box(boxName);
    }

    final key = await _getOrCreateEncryptionKey();
    final cipher = HiveAesCipher(key);

    final isMigrated = await _secureStorage.read(key: _migratedKey) == 'true';
    if (!isMigrated && await Hive.boxExists(boxName)) {
      Map<dynamic, dynamic> legacyData = {};
      try {
        final legacyBox = await Hive.openBox(boxName);
        legacyData = Map<dynamic, dynamic>.from(legacyBox.toMap());
        await legacyBox.close();
        await Hive.deleteBoxFromDisk(boxName);
      } catch (e) {
        log('[SecureHive] Legacy migration read skipped (already encrypted?): $e');
        if (Hive.isBoxOpen(boxName)) {
          await Hive.box(boxName).close();
        }
      }

      try {
        final encryptedBox = await Hive.openBox(
          boxName,
          encryptionCipher: cipher,
        );
        if (legacyData.isNotEmpty) {
          await encryptedBox.putAll(legacyData);
        }
        await _secureStorage.write(key: _migratedKey, value: 'true');
        return encryptedBox;
      } catch (e) {
        log('[SecureHive] Failed opening migrated box cleanly: $e');
        if (Hive.isBoxOpen(boxName)) {
          await Hive.box(boxName).close();
        }
        await Hive.deleteBoxFromDisk(boxName);
      }
    }

    try {
      final box = await Hive.openBox(boxName, encryptionCipher: cipher);
      if (!isMigrated) {
        await _secureStorage.write(key: _migratedKey, value: 'true');
      }
      return box;
    } catch (e) {
      // Recover cleanly if box on disk is unreadable with current cipher.
      log('[SecureHive] Recovering unreadable userdata box: $e');
      if (Hive.isBoxOpen(boxName)) {
        await Hive.box(boxName).close();
      }
      await Hive.deleteBoxFromDisk(boxName);
      final box = await Hive.openBox(boxName, encryptionCipher: cipher);
      await _secureStorage.write(key: _migratedKey, value: 'true');
      return box;
    }
  }
}
