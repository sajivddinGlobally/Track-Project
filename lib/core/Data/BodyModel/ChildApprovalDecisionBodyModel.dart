import 'dart:convert';

ChildApprovalDecisionBodyModel childApprovalDecisionBodyModelFromJson(
  String str,
) => ChildApprovalDecisionBodyModel.fromJson(json.decode(str));

String childApprovalDecisionBodyModelToJson(
  ChildApprovalDecisionBodyModel data,
) => json.encode(data.toJson());

class ChildApprovalDecisionBodyModel {
  String? decision;

  ChildApprovalDecisionBodyModel({this.decision});

  factory ChildApprovalDecisionBodyModel.fromJson(Map<String, dynamic> json) =>
      ChildApprovalDecisionBodyModel(decision: json["decision"]?.toString());

  Map<String, dynamic> toJson() => {
        if (decision != null) "decision": decision,
      };
}
