import 'package:flutter_test/flutter_test.dart';
import 'package:track_loved/core/Utils/ChildAgeHelper.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 19);

  group('ChildAgeHelper', () {
    test('maxDobFor14Plus and earliestDobForUnder18 define 14..17 range', () {
      expect(
        ChildAgeHelper.maxDobFor14Plus(now: fixedNow),
        DateTime(2012, 12, 19),
      );
      expect(
        ChildAgeHelper.earliestDobForUnder18(now: fixedNow),
        DateTime(2008, 12, 20),
      );
    });

    test('rejects empty and malformed DOB strings', () {
      expect(
        ChildAgeHelper.validateChildDob('', now: fixedNow),
        isNotNull,
      );
      expect(
        ChildAgeHelper.validateChildDob('19-12-2012', now: fixedNow),
        isNotNull,
      );
      expect(
        ChildAgeHelper.validateChildDob('2012-02-31', now: fixedNow),
        isNotNull,
      );
    });

    test('allows user turning 14 today and 17-year-old', () {
      expect(
        ChildAgeHelper.validateChildDob('2012-12-19', now: fixedNow),
        isNull,
      );
      expect(
        ChildAgeHelper.validateChildDob('2008-12-20', now: fixedNow),
        isNull,
      );
    });

    test('blocks users under 14 from registering', () {
      // 1 day before turning 14
      expect(
        ChildAgeHelper.validateChildDob('2012-12-20', now: fixedNow),
        contains('14'),
      );
      // 10 years old
      expect(
        ChildAgeHelper.validateChildDob('2016-05-10', now: fixedNow),
        contains('14'),
      );
    });

    test('blocks users 18 or older from registering as Under 18', () {
      expect(
        ChildAgeHelper.validateChildDob('2008-12-19', now: fixedNow),
        contains('18'),
      );
      expect(
        ChildAgeHelper.validateChildDob('2000-01-01', now: fixedNow),
        contains('18'),
      );
    });
  });
}
