import 'package:flutter_test/flutter_test.dart';
import 'package:track_loved/core/Data/ResponseModel/MatchContactsResModel.dart'
    as mcr;
import 'package:track_loved/core/Utils/ContactHashHelper.dart';

void main() {
  group('ContactHashHelper', () {
    test('normalizes Indian mobile numbers to 10 digits and rejects invalid', () {
      expect(
        ContactHashHelper.normalizeIndianPhone('+91 98765-43210'),
        '9876543210',
      );
      expect(
        ContactHashHelper.normalizeIndianPhone('09876543210'),
        '9876543210',
      );
      expect(
        ContactHashHelper.normalizeIndianPhone('919876543210'),
        '9876543210',
      );
      expect(
        ContactHashHelper.normalizeIndianPhone('6123456789'),
        '6123456789',
      );
      // Must start with 6-9 and be 10 digits
      expect(ContactHashHelper.normalizeIndianPhone('5123456789'), isNull);
      expect(ContactHashHelper.normalizeIndianPhone('12345'), isNull);
    });

    test('produces lowercase 64-character SHA-256 hex hash', () {
      final hash = ContactHashHelper.sha256Hex('9876543210');
      expect(hash.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(hash), isTrue);
    });

    test('splits matched hashes into Already on App and unmatched into Invite', () {
      final h1 = ContactHashHelper.sha256Hex('9876543210');
      final h2 = ContactHashHelper.sha256Hex('8765432109');

      final localByHash = {
        h1: LocalContactEntry(
          hash: h1,
          contactName: 'Aman Local',
          phone: '9876543210',
        ),
        h2: LocalContactEntry(
          hash: h2,
          contactName: 'Riya Local',
          phone: '8765432109',
        ),
      };

      final apiMatched = [
        mcr.Contact(
          phoneHash: h1,
          user: mcr.User(userId: 'u1', name: 'Aman'),
          connectionStatus: 'not_connected',
          action: 'send_request',
        ),
      ];

      final split = ContactHashHelper.splitHashedResults(
        localByHash: localByHash,
        matchedFromApi: apiMatched,
      );

      expect(split.registeredUsers.length, 1);
      expect(split.registeredUsers.first.id, 'u1');
      expect(split.registeredUsers.first.name, 'Aman');
      expect(split.registeredUsers.first.phone, '9876543210');
      expect(split.registeredUsers.first.requestStatus, 'not_connected');

      expect(split.inviteList.length, 1);
      expect(split.inviteList.first.contactName, 'Riya Local');
      expect(split.inviteList.first.phone, '8765432109');
    });

    test('maps match-hashed connectionStatus and action values accurately', () {
      expect(ContactHashHelper.mapConnectionStatus('friends'), 'connected');
      expect(ContactHashHelper.mapConnectionStatus('request_sent'), 'pending');
      expect(
        ContactHashHelper.mapConnectionStatus('request_received'),
        'request_received',
      );
      expect(
        ContactHashHelper.mapConnectionStatus('blocked_by_you'),
        'unavailable',
      );
      expect(
        ContactHashHelper.mapConnectionStatus('blocked_you'),
        'unavailable',
      );
      expect(
        ContactHashHelper.mapConnectionStatus('not_connected'),
        'not_connected',
      );
      expect(
        ContactHashHelper.mapConnectionStatus(null, action: 'view_friend'),
        'connected',
      );
      expect(
        ContactHashHelper.mapConnectionStatus(null, action: 'request_pending'),
        'pending',
      );
    });
  });
}
