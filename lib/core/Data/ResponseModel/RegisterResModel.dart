// To parse this JSON data, do
//
//     final registerResModel = registerResModelFromJson(jsonString);

import 'dart:convert';

RegisterResModel registerResModelFromJson(String str) => RegisterResModel.fromJson(json.decode(str));

String registerResModelToJson(RegisterResModel data) => json.encode(data.toJson());

class RegisterResModel {
    bool? success;
    bool? parentAccountRequired;
    String? role;
    bool? adult;
    bool? requiresParentConsent;
    bool? requiresDocumentVerification;
    String? message;

    RegisterResModel({
        this.success,
        this.parentAccountRequired,
        this.role,
        this.adult,
        this.requiresParentConsent,
        this.requiresDocumentVerification,
        this.message,
    });

    factory RegisterResModel.fromJson(Map<String, dynamic> json) => RegisterResModel(
        success: json["success"],
        parentAccountRequired: json["parentAccountRequired"] is bool
            ? json["parentAccountRequired"] as bool
            : null,
        role: json["role"],
        adult: json["adult"],
        requiresParentConsent: json["requiresParentConsent"],
        requiresDocumentVerification: json["requiresDocumentVerification"],
        message: json["message"],
    );

    Map<String, dynamic> toJson() => {
        "success": success,
        if (parentAccountRequired != null)
          "parentAccountRequired": parentAccountRequired,
        "role": role,
        "adult": adult,
        "requiresParentConsent": requiresParentConsent,
        "requiresDocumentVerification": requiresDocumentVerification,
        "message": message,
    };
}
