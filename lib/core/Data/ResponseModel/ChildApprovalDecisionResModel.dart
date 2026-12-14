import 'dart:convert';

ChildApprovalDecisionResModel childApprovalDecisionResModelFromJson(
  String str,
) => ChildApprovalDecisionResModel.fromJson(json.decode(str));

String childApprovalDecisionResModelToJson(
  ChildApprovalDecisionResModel data,
) => json.encode(data.toJson());

class ChildApprovalDecisionResModel {
  bool? success;
  String? message;
  dynamic data;

  ChildApprovalDecisionResModel({this.success, this.message, this.data});

  factory ChildApprovalDecisionResModel.fromJson(Map<String, dynamic> json) =>
      ChildApprovalDecisionResModel(
        success: json["success"] == true,
        message: json["message"]?.toString(),
        data: json["data"],
      );

  Map<String, dynamic> toJson() => {
        "success": success,
        if (message != null) "message": message,
        if (data != null) "data": data,
      };
}
