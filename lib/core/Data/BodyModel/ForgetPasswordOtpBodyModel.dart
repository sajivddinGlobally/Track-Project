// To parse this JSON data, do
//
//     final forgetPasswordOtpBodyModel = forgetPasswordOtpBodyModelFromJson(jsonString);

import 'dart:convert';

ForgetPasswordOtpBodyModel forgetPasswordOtpBodyModelFromJson(String str) => ForgetPasswordOtpBodyModel.fromJson(json.decode(str));

String forgetPasswordOtpBodyModelToJson(ForgetPasswordOtpBodyModel data) => json.encode(data.toJson());

class ForgetPasswordOtpBodyModel {
    String? email;
    String? otp;
    String? role;

    ForgetPasswordOtpBodyModel({
        this.email,
        this.otp,
        this.role,
    });

    factory ForgetPasswordOtpBodyModel.fromJson(Map<String, dynamic> json) => ForgetPasswordOtpBodyModel(
        email: json["email"],
        otp: json["otp"],
        role: json["role"],
    );

    Map<String, dynamic> toJson() => {
        "email": email,
        "otp": otp,
        if (role != null && role!.isNotEmpty) "role": role,
    };
}
