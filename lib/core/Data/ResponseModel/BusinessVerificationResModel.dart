/// Response of POST /api/v1/business/verify-gst and /verify-pan.
/// The verified flags come both at the top level and inside `data`.
class BusinessVerificationResModel {
  final bool success;
  final String? message;
  final String? sessionId;
  final bool isGstVerified;
  final bool isPanVerified;

  BusinessVerificationResModel({
    required this.success,
    this.message,
    this.sessionId,
    this.isGstVerified = false,
    this.isPanVerified = false,
  });

  factory BusinessVerificationResModel.fromJson(Map<String, dynamic> json) {
    final data = json["data"] is Map
        ? Map<String, dynamic>.from(json["data"] as Map)
        : <String, dynamic>{};

    bool flag(String key, String altKey) =>
        json[key] == true ||
        json[altKey] == true ||
        data[key] == true ||
        data[altKey] == true;

    final session = (data["sessionId"] ?? json["sessionId"])?.toString();

    return BusinessVerificationResModel(
      success: json["success"] == true,
      message: json["message"]?.toString(),
      sessionId: (session == null || session.isEmpty) ? null : session,
      isGstVerified: flag("isGstVerified", "isGstNumberVerified"),
      isPanVerified: flag("isPanVerified", "isPanNumberVerified"),
    );
  }

  Map<String, dynamic> toJson() => {
    "success": success,
    "message": message,
    "data": {
      "sessionId": sessionId,
      "isGstVerified": isGstVerified,
      "isPanVerified": isPanVerified,
    },
  };
}
