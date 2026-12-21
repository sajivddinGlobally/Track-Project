// To parse this JSON data, do
//
//     final loginResModel = loginResModelFromJson(jsonString);

import 'dart:convert';

LoginResModel loginResModelFromJson(String str) =>
    LoginResModel.fromJson(json.decode(str));

String loginResModelToJson(LoginResModel data) => json.encode(data.toJson());

class LoginResModel {
  bool? success;
  bool? isParentConsentPending;
  bool? requiresAdultReconsent;
  String? message;
  Data? data;

  LoginResModel({
    this.success,
    this.isParentConsentPending,
    this.requiresAdultReconsent,
    this.message,
    this.data,
  });

  factory LoginResModel.fromJson(Map<String, dynamic> json) => LoginResModel(
    success: json["success"],
    isParentConsentPending: json["isParentConsentPending"],
    requiresAdultReconsent:
        json["requiresAdultReconsent"] ??
        json["data"]?["user"]?["requiresAdultReconsent"] ??
        json["user"]?["requiresAdultReconsent"],
    message: json["message"],
    data: json["data"] == null ? null : Data.fromJson(json["data"]),
  );

  Map<String, dynamic> toJson() => {
    "success": success,
    if (isParentConsentPending != null)
      "isParentConsentPending": isParentConsentPending,
    if (requiresAdultReconsent != null)
      "requiresAdultReconsent": requiresAdultReconsent,
    "message": message,
    "data": data?.toJson(),
  };
}

class Data {
  User? user;
  String? token;
  String? role;

  Data({this.user, this.token, this.role});

  factory Data.fromJson(Map<String, dynamic> json) => Data(
    user: json["user"] == null ? null : User.fromJson(json["user"]),
    token: json["token"],
    role: json["role"]?.toString(),
  );

  Map<String, dynamic> toJson() => {
    "user": user?.toJson(),
    "token": token,
    if (role != null) "role": role,
  };
}

class User {
  String? id;
  String? name;
  String? email;
  String? phone;
  String? role;
  String? parentPhone;
  String? profileImage;
  bool? isVerified;
  bool? isProfileComplete;
  bool? requiresAdultReconsent;
  bool? isCompanyPaymentCompleted;
  String? companyProfileStatus;

  User({
    this.id,
    this.name,
    this.email,
    this.phone,
    this.role,
    this.parentPhone,
    this.profileImage,
    this.isVerified,
    this.isProfileComplete,
    this.requiresAdultReconsent,
    this.isCompanyPaymentCompleted,
    this.companyProfileStatus,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json["id"] ?? json["_id"],
    name: json["name"],
    email: json["email"],
    phone: json["phone"],
    role: json["role"],
    parentPhone: json["parentPhone"],
    profileImage: json["profileImage"],
    isVerified: json["isVerified"],
    isProfileComplete: json["isProfileComplete"],
    requiresAdultReconsent: json["requiresAdultReconsent"],
    isCompanyPaymentCompleted: json["isCompanyPaymentCompleted"] is bool
        ? json["isCompanyPaymentCompleted"] as bool
        : null,
    companyProfileStatus: json["companyProfileStatus"]?.toString(),
  );

  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    "email": email,
    "phone": phone,
    if (role != null) "role": role,
    if (parentPhone != null) "parentPhone": parentPhone,
    "profileImage": profileImage,
    "isVerified": isVerified,
    "isProfileComplete": isProfileComplete,
    if (requiresAdultReconsent != null)
      "requiresAdultReconsent": requiresAdultReconsent,
    if (isCompanyPaymentCompleted != null)
      "isCompanyPaymentCompleted": isCompanyPaymentCompleted,
    if (companyProfileStatus != null)
      "companyProfileStatus": companyProfileStatus,
  };
}
