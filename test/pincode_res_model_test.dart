import 'package:flutter_test/flutter_test.dart';
import 'package:track_loved/core/Data/ResponseModel/PincodeResModel.dart';

void main() {
  group('PincodeResModel', () {
    test('parses valid GET /api/v1/pincode/302012 response and matches state/city', () {
      final json = {
        'success': true,
        'data': {
          'pincode': '302012',
          'state': 'RAJASTHAN',
          'district': 'Jaipur',
          'city': 'JAIPUR',
          'postOffices': [
            {
              'office': 'Jhotwara S.O',
              'city': 'JAIPUR',
              'district': 'Jaipur',
              'state': 'RAJASTHAN',
              'village': 'Jaipur',
            },
          ],
        },
      };

      final res = PincodeResModel.fromJson(json);
      expect(res.isValid, isTrue);
      expect(res.data?.pincode, '302012');
      expect(res.data?.displayCity, 'Jaipur');
      expect(
        res.data?.matchIndianState(['Delhi', 'Rajasthan', 'Maharashtra']),
        'Rajasthan',
      );
      expect(res.data?.matchesState('Rajasthan'), isTrue);
      expect(res.data?.matchesState('Delhi'), isFalse);
      expect(res.data?.matchesCity('Jaipur'), isTrue);
      expect(res.data?.matchesCity('Jhotwara'), isTrue);
      expect(res.data?.matchesCity('Mumbai'), isFalse);
    });

    test('parses invalid format error response', () {
      final json = {
        'success': false,
        'message':
            'Invalid Indian PIN code format. Must be a 6-digit number.',
      };

      final res = PincodeResModel.fromJson(json);
      expect(res.isValid, isFalse);
      expect(res.success, isFalse);
      expect(
        res.message,
        'Invalid Indian PIN code format. Must be a 6-digit number.',
      );
      expect(res.data, isNull);
    });

    test('parses PIN code not found response', () {
      final json = {
        'success': false,
        'message': 'PIN code 302012 not found.',
      };

      final res = PincodeResModel.fromJson(json);
      expect(res.isValid, isFalse);
      expect(res.success, isFalse);
      expect(res.message, 'PIN code 302012 not found.');
    });
  });
}
