// To parse this JSON data, do
//
//     final digilockerVerifyResModel = digilockerVerifyResModelFromJson(jsonString);

import 'dart:convert';

DigilockerVerifyResModel digilockerVerifyResModelFromJson(String str) =>
    DigilockerVerifyResModel.fromJson(json.decode(str));

String digilockerVerifyResModelToJson(DigilockerVerifyResModel data) =>
    json.encode(data.toJson());

/// Response of GET /api/v1/kyc/digilocker/user/sessions/{sessionId}/verify
///
/// Success check: `data.verified == true && data.isOver18 == true`
class DigilockerVerifyResModel {
  bool? success;
  String? message;
  DigilockerVerifyData? data;

  DigilockerVerifyResModel({this.success, this.message, this.data});

  bool get isAdultVerified =>
      data?.verified == true && data?.isOver18 == true;

  factory DigilockerVerifyResModel.fromJson(Map<String, dynamic> json) =>
      DigilockerVerifyResModel(
        success: json["success"],
        message: json["message"],
        data: json["data"] == null
            ? null
            : DigilockerVerifyData.fromJson(json["data"]),
      );

  Map<String, dynamic> toJson() => {
    "success": success,
    "message": message,
    "data": data?.toJson(),
  };
}

class DigilockerVerifyData {
  String? status;
  bool? verified;
  bool? approved;
  bool? adult;
  bool? isOver18;
  bool? isAdultDocumentVerified;
  String? role;
  List<String>? verifiedDocTypes;
  String? maskedAadhaar;
  String? transactionId;
  AdultDocumentVerification? adultDocumentVerification;
  String? message;

  DigilockerVerifyData({
    this.status,
    this.verified,
    this.approved,
    this.adult,
    this.isOver18,
    this.isAdultDocumentVerified,
    this.role,
    this.verifiedDocTypes,
    this.maskedAadhaar,
    this.transactionId,
    this.adultDocumentVerification,
    this.message,
  });

  factory DigilockerVerifyData.fromJson(Map<String, dynamic> json) =>
      DigilockerVerifyData(
        status: json["status"],
        verified: json["verified"],
        approved: json["approved"],
        adult: json["adult"],
        isOver18: json["isOver18"],
        isAdultDocumentVerified: json["isAdultDocumentVerified"],
        role: json["role"],
        verifiedDocTypes: json["verifiedDocTypes"] == null
            ? null
            : List<String>.from(
                json["verifiedDocTypes"].map((x) => x.toString()),
              ),
        maskedAadhaar: json["maskedAadhaar"],
        transactionId: json["transactionId"],
        adultDocumentVerification: json["adultDocumentVerification"] == null
            ? null
            : AdultDocumentVerification.fromJson(
                json["adultDocumentVerification"],
              ),
        message: json["message"],
      );

  Map<String, dynamic> toJson() => {
    "status": status,
    "verified": verified,
    "approved": approved,
    "adult": adult,
    "isOver18": isOver18,
    "isAdultDocumentVerified": isAdultDocumentVerified,
    "role": role,
    "verifiedDocTypes": verifiedDocTypes,
    "maskedAadhaar": maskedAadhaar,
    "transactionId": transactionId,
    "adultDocumentVerification": adultDocumentVerification?.toJson(),
    "message": message,
  };
}

class AdultDocumentVerification {
  bool? digilockerVerified;
  String? verificationMethod;
  List<String>? verifiedDocTypes;
  List<String>? documentsConsented;
  String? maskedAadhaar;
  String? verifiedName;
  String? verifiedAt;
  String? provider;
  String? verificationReference;
  String? sessionId;
  String? proofHash;

  AdultDocumentVerification({
    this.digilockerVerified,
    this.verificationMethod,
    this.verifiedDocTypes,
    this.documentsConsented,
    this.maskedAadhaar,
    this.verifiedName,
    this.verifiedAt,
    this.provider,
    this.verificationReference,
    this.sessionId,
    this.proofHash,
  });

  factory AdultDocumentVerification.fromJson(Map<String, dynamic> json) =>
      AdultDocumentVerification(
        digilockerVerified: json["digilockerVerified"],
        verificationMethod: json["verificationMethod"],
        verifiedDocTypes: json["verifiedDocTypes"] == null
            ? null
            : List<String>.from(
                json["verifiedDocTypes"].map((x) => x.toString()),
              ),
        documentsConsented: json["documentsConsented"] == null
            ? null
            : List<String>.from(
                json["documentsConsented"].map((x) => x.toString()),
              ),
        maskedAadhaar: json["maskedAadhaar"],
        verifiedName: json["verifiedName"],
        verifiedAt: json["verifiedAt"],
        provider: json["provider"],
        verificationReference: json["verificationReference"],
        sessionId: json["sessionId"],
        proofHash: json["proofHash"],
      );

  Map<String, dynamic> toJson() => {
    "digilockerVerified": digilockerVerified,
    "verificationMethod": verificationMethod,
    "verifiedDocTypes": verifiedDocTypes,
    "documentsConsented": documentsConsented,
    "maskedAadhaar": maskedAadhaar,
    "verifiedName": verifiedName,
    "verifiedAt": verifiedAt,
    "provider": provider,
    "verificationReference": verificationReference,
    "sessionId": sessionId,
    "proofHash": proofHash,
  };
}
