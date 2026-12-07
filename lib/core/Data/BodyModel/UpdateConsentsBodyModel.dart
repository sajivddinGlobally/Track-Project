class UpdateConsentsBodyModel {
  final bool? realTimeLocation;
  final bool? jobMarketplace;
  final bool? analytics;
  final bool? contactsSharing;
  final bool? phoneSharing;

  UpdateConsentsBodyModel({
    this.realTimeLocation,
    this.jobMarketplace,
    this.analytics,
    this.contactsSharing,
    this.phoneSharing,
  });

  factory UpdateConsentsBodyModel.fromJson(Map<String, dynamic> json) =>
      UpdateConsentsBodyModel(
        realTimeLocation: json["realTimeLocation"],
        jobMarketplace: json["jobMarketplace"],
        analytics: json["analytics"],
        contactsSharing: json["contactsSharing"] ?? json["contacts"],
        phoneSharing: json["phoneSharing"] ?? json["phone"],
      );

  Map<String, dynamic> toJson() => {
        if (realTimeLocation != null) "realTimeLocation": realTimeLocation,
        if (jobMarketplace != null) "jobMarketplace": jobMarketplace,
        if (analytics != null) "analytics": analytics,
        if (contactsSharing != null) "contactsSharing": contactsSharing,
        if (phoneSharing != null) "phoneSharing": phoneSharing,
      };
}
