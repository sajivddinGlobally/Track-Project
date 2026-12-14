import 'dart:convert';

CompleteAdultReconsentBodyModel completeAdultReconsentBodyModelFromJson(
  String str,
) => CompleteAdultReconsentBodyModel.fromJson(json.decode(str));

String completeAdultReconsentBodyModelToJson(
  CompleteAdultReconsentBodyModel data,
) => json.encode(data.toJson());

class CompleteAdultReconsentBodyModel {
  final bool termsAccepted;
  final bool realTimeLocation;
  final bool jobMarketplace;
  final bool analytics;

  CompleteAdultReconsentBodyModel({
    required this.termsAccepted,
    required this.realTimeLocation,
    required this.jobMarketplace,
    required this.analytics,
  });

  factory CompleteAdultReconsentBodyModel.fromJson(Map<String, dynamic> json) =>
      CompleteAdultReconsentBodyModel(
        termsAccepted: json['termsAccepted'] == true,
        realTimeLocation: json['realTimeLocation'] == true,
        jobMarketplace: json['jobMarketplace'] == true,
        analytics: json['analytics'] == true,
      );

  Map<String, dynamic> toJson() => {
    'termsAccepted': termsAccepted,
    'realTimeLocation': realTimeLocation,
    'jobMarketplace': jobMarketplace,
    'analytics': analytics,
  };
}
