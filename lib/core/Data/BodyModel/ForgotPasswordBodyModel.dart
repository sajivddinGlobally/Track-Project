// To parse this JSON data, do
//
//     final forgetPasswordBodyModel = forgetPasswordBodyModelFromJson(jsonString);

import 'dart:convert';

ForgetPasswordBodyModel forgetPasswordBodyModelFromJson(String str) => ForgetPasswordBodyModel.fromJson(json.decode(str));

String forgetPasswordBodyModelToJson(ForgetPasswordBodyModel data) => json.encode(data.toJson());

class ForgetPasswordBodyModel {
    String? email;
    String? role;

    ForgetPasswordBodyModel({
        this.email,
        this.role,
    });

    factory ForgetPasswordBodyModel.fromJson(Map<String, dynamic> json) => ForgetPasswordBodyModel(
        email: json["email"],
        role: json["role"],
    );

    Map<String, dynamic> toJson() => {
        "email": email,
        if (role != null && role!.isNotEmpty) "role": role,
    };
}
