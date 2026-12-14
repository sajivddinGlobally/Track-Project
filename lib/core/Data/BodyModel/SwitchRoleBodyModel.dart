import 'dart:convert';

SwitchRoleBodyModel switchRoleBodyModelFromJson(String str) =>
    SwitchRoleBodyModel.fromJson(json.decode(str));

String switchRoleBodyModelToJson(SwitchRoleBodyModel data) =>
    json.encode(data.toJson());

class SwitchRoleBodyModel {
  String? targetRole;

  SwitchRoleBodyModel({this.targetRole});

  factory SwitchRoleBodyModel.fromJson(Map<String, dynamic> json) =>
      SwitchRoleBodyModel(targetRole: json["targetRole"]?.toString());

  Map<String, dynamic> toJson() => {
        if (targetRole != null && targetRole!.isNotEmpty)
          "targetRole": targetRole,
      };
}
