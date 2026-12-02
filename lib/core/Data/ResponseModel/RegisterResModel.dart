// To parse this JSON data, do
//
//     final registerResModel = registerResModelFromJson(jsonString);

import 'dart:convert';

RegisterResModel registerResModelFromJson(String str) => RegisterResModel.fromJson(json.decode(str));

String registerResModelToJson(RegisterResModel data) => json.encode(data.toJson());

class RegisterResModel {
    bool? success;
    String? role;
    bool? adult;
    bool? requiresParentConsent;
    bool? requiresDocumentVerification;
    String? message;

    RegisterResModel({
        this.success,
        this.role,
        this.adult,
        this.requiresParentConsent,
        this.requiresDocumentVerification,
        this.message,
    });

    factory RegisterResModel.fromJson(Map<String, dynamic> json) => RegisterResModel(
        success: json["success"],
        role: json["role"],
        adult: json["adult"],
        requiresParentConsent: json["requiresParentConsent"],
        requiresDocumentVerification: json["requiresDocumentVerification"],
        message: json["message"],
    );

    Map<String, dynamic> toJson() => {
        "success": success,
        "role": role,
        "adult": adult,
        "requiresParentConsent": requiresParentConsent,
        "requiresDocumentVerification": requiresDocumentVerification,
        "message": message,
    };
}
