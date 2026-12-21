import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:track_loved/core/Data/ResponseModel/AddNetworkSearchResModel.dart'
    as ans;
import 'package:track_loved/core/Data/ResponseModel/MatchContactsResModel.dart'
    as mcr;

/// Local contact entry kept strictly on-device keyed by its SHA-256 hash.
class LocalContactEntry {
  final String hash;
  final String contactName;
  final String phone;

  const LocalContactEntry({
    required this.hash,
    required this.contactName,
    required this.phone,
  });

  factory LocalContactEntry.fromJson(Map<String, dynamic> json) =>
      LocalContactEntry(
        hash: json['hash']?.toString().toLowerCase() ?? '',
        contactName: json['contactName']?.toString() ?? 'Contact',
        phone: json['phone']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
    'hash': hash,
    'contactName': contactName,
    'phone': phone,
  };
}

/// Result of splitting on-device contacts against matched hashes from the server.
class HashedSplitResult {
  final List<ans.User> registeredUsers;
  final List<mcr.InviteItem> inviteList;

  const HashedSplitResult({
    required this.registeredUsers,
    required this.inviteList,
  });
}

/// Stateless SHA-256 contact normalization, hashing, and UI split helpers.
class ContactHashHelper {
  ContactHashHelper._();

  static final RegExp indianMobileRegex = RegExp(r'^[6-9]\d{9}$');

  /// Normalizes a phone string to a valid 10-digit Indian mobile number,
  /// or returns null if it does not match `^[6-9]\d{9}$`.
  static String? normalizeIndianPhone(String raw) {
    String clean = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('91') && clean.length == 12) {
      clean = clean.substring(2);
    } else if (clean.startsWith('0') && clean.length == 11) {
      clean = clean.substring(1);
    } else if (clean.length > 10) {
      clean = clean.substring(clean.length - 10);
    }
    return indianMobileRegex.hasMatch(clean) ? clean : null;
  }

  /// Lowercase 64-char SHA-256 hex digest of a normalized 10-digit mobile string.
  static String sha256Hex(String normalized10DigitPhone) =>
      sha256.convert(utf8.encode(normalized10DigitPhone)).toString().toLowerCase();

  /// Maps `match-hashed` `connectionStatus` / `action` values to card states.
  static String mapConnectionStatus(
    String? connectionStatus, {
    String? action,
  }) {
    final status = (connectionStatus ?? '').toLowerCase().trim();
    final act = (action ?? '').toLowerCase().trim();
    switch (status) {
      case 'friends':
      case 'connected':
        return 'connected';
      case 'request_sent':
      case 'pending':
        return 'pending';
      case 'request_received':
        return 'request_received';
      case 'blocked_by_you':
      case 'blocked_you':
        return 'unavailable';
      case 'not_connected':
        return 'not_connected';
      default:
        if (act == 'view_friend') return 'connected';
        if (act == 'request_pending') return 'pending';
        if (act == 'respond_to_request') return 'request_received';
        if (act == 'unavailable') return 'unavailable';
        return 'not_connected';
    }
  }

  /// Splits [localByHash] into "Already on App" users and "Invite" items
  /// using only the `phoneHash` matches returned by `/contacts/match-hashed`.
  static HashedSplitResult splitHashedResults({
    required Map<String, LocalContactEntry> localByHash,
    required List<mcr.Contact> matchedFromApi,
  }) {
    final matchedHashes = <String>{};
    final seenUserIds = <String>{};
    final registeredUsers = <ans.User>[];

    for (final c in matchedFromApi) {
      final hash = (c.phoneHash ?? '').trim().toLowerCase();
      if (hash.isNotEmpty) {
        matchedHashes.add(hash);
      }
      final local = hash.isNotEmpty ? localByHash[hash] : null;
      final uid = c.user?.userId;
      if (uid != null && uid.isNotEmpty && !seenUserIds.add(uid)) {
        continue;
      }

      final apiName = c.user?.name?.trim() ?? '';
      final displayName = apiName.isNotEmpty
          ? apiName
          : (local?.contactName ?? c.contactName ?? 'Unknown User');

      registeredUsers.add(
        ans.User(
          id: uid,
          name: displayName,
          profileImage: c.user?.profileImage?.toString(),
          requestStatus: mapConnectionStatus(
            c.connectionStatus,
            action: c.action,
          ),
          phone: local?.phone ?? c.matchedPhone ?? c.contactPhone,
        ),
      );
    }

    final inviteList = <mcr.InviteItem>[];
    for (final entry in localByHash.entries) {
      if (!matchedHashes.contains(entry.key)) {
        inviteList.add(
          mcr.InviteItem(
            contactName: entry.value.contactName,
            phone: entry.value.phone,
          ),
        );
      }
    }

    return HashedSplitResult(
      registeredUsers: registeredUsers,
      inviteList: inviteList,
    );
  }
}
