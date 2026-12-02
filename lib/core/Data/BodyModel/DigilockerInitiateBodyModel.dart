// To parse this JSON data, do
//
//     final digilockerInitiateBodyModel = digilockerInitiateBodyModelFromJson(jsonString);

import 'dart:convert';

DigilockerInitiateBodyModel digilockerInitiateBodyModelFromJson(String str) =>
    DigilockerInitiateBodyModel.fromJson(json.decode(str));

String digilockerInitiateBodyModelToJson(DigilockerInitiateBodyModel data) =>
    json.encode(data.toJson());

/// Body for POST /api/v1/kyc/digilocker/user/initiate
///
/// [docType] allowed: "pan" | "aadhaar" | "driving_license" | "vehicle_rc"
class DigilockerInitiateBodyModel {
  String? docType;
  String? flow;

  DigilockerInitiateBodyModel({this.docType, this.flow = 'signin'});

  factory DigilockerInitiateBodyModel.fromJson(Map<String, dynamic> json) =>
      DigilockerInitiateBodyModel(docType: json["docType"], flow: json["flow"]);

  Map<String, dynamic> toJson() => {
    "docType": docType,
    if (flow != null) "flow": flow,
  };
}
