/// Body for POST /api/v1/business/verify-pan
class BusinessVerifyPanBodyModel {
  final String panNumber;
  final String nameAsPerPan;

  /// Incorporation date / DOB as YYYY-MM-DD
  final String dateOfBirth;

  /// sessionId returned by verify-gst (empty if GST was not verified first)
  final String sessionId;
  final bool termsAccepted;
  final bool consentAccepted;

  BusinessVerifyPanBodyModel({
    required this.panNumber,
    required this.nameAsPerPan,
    required this.dateOfBirth,
    this.sessionId = '',
    this.termsAccepted = true,
    this.consentAccepted = true,
  });

  Map<String, dynamic> toJson() => {
    "panNumber": panNumber,
    "nameAsPerPan": nameAsPerPan,
    "dateOfBirth": dateOfBirth,
    "sessionId": sessionId,
    "termsAccepted": termsAccepted,
    "consentAccepted": consentAccepted,
  };
}
