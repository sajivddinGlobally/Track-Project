// To parse this JSON data, do
//
//     final registerBodyModel = registerBodyModelFromJson(jsonString);

import 'dart:convert';

RegisterBodyModel registerBodyModelFromJson(String str) => RegisterBodyModel.fromJson(json.decode(str));

String registerBodyModelToJson(RegisterBodyModel data) => json.encode(data.toJson());

class RegisterBodyModel {
    String? email;
    String? password;
    String? name;
    String? phone;
    String? role;
    String? parentPhone;
    String? dob;
    bool? areYou18Plus;
    List<String>? ownedAssetsOnName;

    RegisterBodyModel({
        this.email,
        this.password,
        this.name,
        this.phone,
        this.role,
        this.parentPhone,
        this.dob,
        this.areYou18Plus,
        this.ownedAssetsOnName,
    });

    factory RegisterBodyModel.fromJson(Map<String, dynamic> json) => RegisterBodyModel(
        email: json["email"],
        password: json["password"],
        name: json["name"],
        phone: json["phone"],
        role: json["role"],
        parentPhone: json["parentPhone"],
        dob: json["dob"],
        areYou18Plus: json["areYou18Plus"],
        ownedAssetsOnName: json["ownedAssetsOnName"] == null
            ? null
            : List<String>.from(json["ownedAssetsOnName"].map((x) => x.toString())),
    );

    Map<String, dynamic> toJson() => {
        "email": email,
        "password": password,
        "name": name,
        "phone": phone,
        if (role != null) "role": role,
        if (parentPhone != null && parentPhone!.isNotEmpty) "parentPhone": parentPhone,
        if (dob != null && dob!.isNotEmpty) "dob": dob,
        if (areYou18Plus != null) "areYou18Plus": areYou18Plus,
        if (ownedAssetsOnName != null) "ownedAssetsOnName": ownedAssetsOnName,
    };
}
