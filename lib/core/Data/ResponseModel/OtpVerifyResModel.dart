// To parse this JSON data, do
//
//     final otpVerifyResModel = otpVerifyResModelFromJson(jsonString);

import 'dart:convert';

OtpVerifyResModel otpVerifyResModelFromJson(String str) => OtpVerifyResModel.fromJson(json.decode(str));

String otpVerifyResModelToJson(OtpVerifyResModel data) => json.encode(data.toJson());

class OtpVerifyResModel {
    bool? success;
    String? message;
    bool? requiresPayment;
    Data? data;

    OtpVerifyResModel({
        this.success,
        this.message,
        this.requiresPayment,
        this.data,
    });

    factory OtpVerifyResModel.fromJson(Map<String, dynamic> json) => OtpVerifyResModel(
        success: json["success"],
        message: json["message"],
        requiresPayment: json["requiresPayment"] ?? json["data"]?["requiresPayment"],
        data: json["data"] == null ? null : Data.fromJson(json["data"]),
    );

    Map<String, dynamic> toJson() => {
        "success": success,
        "message": message,
        if (requiresPayment != null) "requiresPayment": requiresPayment,
        "data": data?.toJson(),
    };
}

class Data {
    String? token;
    User? user;
    bool? requiresPayment;
    bool? requiresParentConsent;
    bool? requiresDocumentVerification;

    Data({
        this.token,
        this.user,
        this.requiresPayment,
        this.requiresParentConsent,
        this.requiresDocumentVerification,
    });

    factory Data.fromJson(Map<String, dynamic> json) => Data(
        token: json["token"],
        user: json["user"] == null ? null : User.fromJson(json["user"]),
        requiresPayment: json["requiresPayment"],
        requiresParentConsent: json["requiresParentConsent"],
        requiresDocumentVerification: json["requiresDocumentVerification"],
    );

    Map<String, dynamic> toJson() => {
        "token": token,
        "user": user?.toJson(),
        if (requiresPayment != null) "requiresPayment": requiresPayment,
        if (requiresParentConsent != null) "requiresParentConsent": requiresParentConsent,
        if (requiresDocumentVerification != null) "requiresDocumentVerification": requiresDocumentVerification,
    };
}

class User {
    String? id;
    String? name;
    String? email;
    String? phone;
    String? role;
    String? profileImage;
    bool? isVerified;
    bool? isProfileComplete;
    bool? adult;
    bool? isOver18;
    bool? isAdultDocumentVerified;
    List<String>? ownedAssetsOnName;
    bool? isParentConsentApproved;

    User({
        this.id,
        this.name,
        this.email,
        this.phone,
        this.role,
        this.profileImage,
        this.isVerified,
        this.isProfileComplete,
        this.adult,
        this.isOver18,
        this.isAdultDocumentVerified,
        this.ownedAssetsOnName,
        this.isParentConsentApproved,
    });

    factory User.fromJson(Map<String, dynamic> json) => User(
        id: json["id"],
        name: json["name"],
        email: json["email"],
        phone: json["phone"],
        role: json["role"],
        profileImage: json["profileImage"],
        isVerified: json["isVerified"],
        isProfileComplete: json["isProfileComplete"],
        adult: json["adult"],
        isOver18: json["isOver18"],
        isAdultDocumentVerified: json["isAdultDocumentVerified"],
        ownedAssetsOnName: json["ownedAssetsOnName"] == null
            ? null
            : List<String>.from(json["ownedAssetsOnName"].map((x) => x.toString())),
        isParentConsentApproved: json["isParentConsentApproved"],
    );

    Map<String, dynamic> toJson() => {
        "id": id,
        "name": name,
        "email": email,
        "phone": phone,
        "role": role,
        "profileImage": profileImage,
        "isVerified": isVerified,
        "isProfileComplete": isProfileComplete,
        "adult": adult,
        "isOver18": isOver18,
        "isAdultDocumentVerified": isAdultDocumentVerified,
        "ownedAssetsOnName": ownedAssetsOnName,
        "isParentConsentApproved": isParentConsentApproved,
    };
}
