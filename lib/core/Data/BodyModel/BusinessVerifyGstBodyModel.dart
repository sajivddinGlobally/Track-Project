/// Body for POST /api/v1/business/verify-gst
class BusinessVerifyGstBodyModel {
  final String gstNumber;

  /// Empty on the first call; reuse the sessionId returned by the API after.
  final String sessionId;
  final bool termsAccepted;
  final bool consentAccepted;
  final String termsVersion;
  final String languageCode;
  final String reason;
  final UserSubmittedLocation? userSubmittedLocation;

  BusinessVerifyGstBodyModel({
    required this.gstNumber,
    this.sessionId = '',
    this.termsAccepted = true,
    this.consentAccepted = true,
    this.termsVersion = 'v1',
    this.languageCode = 'en',
    this.reason = 'Company GST verification',
    this.userSubmittedLocation,
  });

  Map<String, dynamic> toJson() => {
    "gstNumber": gstNumber,
    "sessionId": sessionId,
    "termsAccepted": termsAccepted,
    "consentAccepted": consentAccepted,
    "termsVersion": termsVersion,
    "languageCode": languageCode,
    "reason": reason,
    if (userSubmittedLocation != null)
      "userSubmittedLocation": userSubmittedLocation!.toJson(),
  };
}

class UserSubmittedLocation {
  final double? latitude;
  final double? longitude;
  final String? city;
  final String? state;
  final String? pincode;

  UserSubmittedLocation({
    this.latitude,
    this.longitude,
    this.city,
    this.state,
    this.pincode,
  });

  /// Only sends the values that are actually known.
  Map<String, dynamic> toJson() => {
    if (latitude != null) "latitude": latitude,
    if (longitude != null) "longitude": longitude,
    if (city?.trim().isNotEmpty == true) "city": city!.trim(),
    if (state?.trim().isNotEmpty == true) "state": state!.trim(),
    if (pincode?.trim().isNotEmpty == true) "pincode": pincode!.trim(),
  };
}
