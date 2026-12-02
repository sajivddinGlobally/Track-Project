// To parse this JSON data, do
//
//     final digilockerInitiateResModel = digilockerInitiateResModelFromJson(jsonString);

import 'dart:convert';

DigilockerInitiateResModel digilockerInitiateResModelFromJson(String str) =>
    DigilockerInitiateResModel.fromJson(json.decode(str));

String digilockerInitiateResModelToJson(DigilockerInitiateResModel data) =>
    json.encode(data.toJson());

/// Response of POST /api/v1/kyc/digilocker/user/initiate
class DigilockerInitiateResModel {
  bool? success;
  String? message;
  DigilockerInitiateData? data;

  DigilockerInitiateResModel({this.success, this.message, this.data});

  factory DigilockerInitiateResModel.fromJson(Map<String, dynamic> json) =>
      DigilockerInitiateResModel(
        success: json["success"],
        message: json["message"],
        data: json["data"] == null
            ? null
            : DigilockerInitiateData.fromJson(json["data"]),
      );

  Map<String, dynamic> toJson() => {
    "success": success,
    "message": message,
    "data": data?.toJson(),
  };
}

class DigilockerInitiateData {
  String? sessionId;
  String? authorizationUrl;
  List<String>? requestedDocTypes;
  int? expiresInSeconds;

  DigilockerInitiateData({
    this.sessionId,
    this.authorizationUrl,
    this.requestedDocTypes,
    this.expiresInSeconds,
  });

  factory DigilockerInitiateData.fromJson(Map<String, dynamic> json) =>
      DigilockerInitiateData(
        sessionId: json["sessionId"],
        authorizationUrl: json["authorizationUrl"],
        requestedDocTypes: json["requestedDocTypes"] == null
            ? null
            : List<String>.from(
                json["requestedDocTypes"].map((x) => x.toString()),
              ),
        expiresInSeconds: (json["expiresInSeconds"] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
    "sessionId": sessionId,
    "authorizationUrl": authorizationUrl,
    "requestedDocTypes": requestedDocTypes,
    "expiresInSeconds": expiresInSeconds,
  };
}
