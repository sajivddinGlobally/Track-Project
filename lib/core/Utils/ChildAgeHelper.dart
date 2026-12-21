import 'package:intl/intl.dart';

/// Age calculation and validation helpers for Under-18 (child) registration.
///
/// Users selecting "Under 18" must be at least 14 years old and strictly under 18.
class ChildAgeHelper {
  ChildAgeHelper._();

  static const int minChildAge = 14;
  static const int adultAge = 18;

  /// Latest allowed DOB for a user who is at least 14 years old today.
  static DateTime maxDobFor14Plus({DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    return DateTime(today.year - minChildAge, today.month, today.day);
  }

  /// Earliest allowed DOB for a user who is strictly under 18 today.
  static DateTime earliestDobForUnder18({DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    return DateTime(today.year - adultAge, today.month, today.day + 1);
  }

  /// Computes completed years of age as of [now] (or today).
  static int calculateAge(DateTime dob, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final birth = _dateOnly(dob);
    int age = today.year - birth.year;
    if (today.month < birth.month ||
        (today.month == birth.month && today.day < birth.day)) {
      age--;
    }
    return age;
  }

  /// Parses `yyyy-MM-dd` strictly (rejecting rolled-over invalid dates).
  static DateTime? parseDob(String? rawDob) {
    final trimmed = rawDob?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    try {
      final parsed = DateFormat('yyyy-MM-dd').parseStrict(trimmed);
      return _dateOnly(parsed);
    } catch (_) {
      return null;
    }
  }

  /// Validates a child's DOB string for Under-18 registration (14 to 17 years).
  static String? validateChildDob(String? rawDob, {DateTime? now}) {
    final trimmed = rawDob?.trim() ?? '';
    if (trimmed.isEmpty) {
      return "Please select child's date of birth";
    }
    final dob = parseDob(trimmed);
    if (dob == null) {
      return 'Please enter a valid date of birth (YYYY-MM-DD)';
    }
    final age = calculateAge(dob, now: now);
    if (age < minChildAge) {
      return 'Minimum age is $minChildAge years. Users under $minChildAge cannot register.';
    }
    if (age >= adultAge) {
      return "Age is 18 or older. Please select 'Yes, 18+' to register.";
    }
    return null;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
