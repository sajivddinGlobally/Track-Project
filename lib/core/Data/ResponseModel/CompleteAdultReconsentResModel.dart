import 'dart:convert';

CompleteAdultReconsentResModel completeAdultReconsentResModelFromJson(
  String str,
) => CompleteAdultReconsentResModel.fromJson(json.decode(str));

String completeAdultReconsentResModelToJson(
  CompleteAdultReconsentResModel data,
) => json.encode(data.toJson());

class CompleteAdultReconsentResModel {
  bool? success;
  String? message;
  AdultReconsentData? data;

  CompleteAdultReconsentResModel({this.success, this.message, this.data});

  factory CompleteAdultReconsentResModel.fromJson(Map<String, dynamic> json) =>
      CompleteAdultReconsentResModel(
        success: json['success'] is bool
            ? json['success'] as bool
            : json['success']?.toString() == 'true',
        message: json['message']?.toString(),
        data: json['data'] is Map<String, dynamic>
            ? AdultReconsentData.fromJson(json['data'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {
    'success': success,
    'message': message,
    'data': data?.toJson(),
  };
}

class AdultReconsentData {
  AdultReconsentUser? user;

  AdultReconsentData({this.user});

  factory AdultReconsentData.fromJson(Map<String, dynamic> json) =>
      AdultReconsentData(
        user: json['user'] is Map<String, dynamic>
            ? AdultReconsentUser.fromJson(json['user'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {'user': user?.toJson()};
}

class AdultReconsentUser {
  String? id;
  String? role;
  bool? adult;
  bool? isOver18;
  bool? requiresAdultReconsent;
  bool? isProfileComplete;

  AdultReconsentUser({
    this.id,
    this.role,
    this.adult,
    this.isOver18,
    this.requiresAdultReconsent,
    this.isProfileComplete,
  });

  factory AdultReconsentUser.fromJson(Map<String, dynamic> json) =>
      AdultReconsentUser(
        id: json['_id']?.toString() ?? json['id']?.toString(),
        role: json['role']?.toString(),
        adult: json['adult'] is bool ? json['adult'] as bool : null,
        isOver18: json['isOver18'] is bool ? json['isOver18'] as bool : null,
        requiresAdultReconsent: json['requiresAdultReconsent'] is bool
            ? json['requiresAdultReconsent'] as bool
            : null,
        isProfileComplete: json['isProfileComplete'] is bool
            ? json['isProfileComplete'] as bool
            : null,
      );

  Map<String, dynamic> toJson() => {
    '_id': id,
    'role': role,
    'adult': adult,
    'isOver18': isOver18,
    'requiresAdultReconsent': requiresAdultReconsent,
    'isProfileComplete': isProfileComplete,
  };
}
