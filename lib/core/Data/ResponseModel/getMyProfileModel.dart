// To parse this JSON data, do
//
//     final getMyProfileModel = getMyProfileModelFromJson(jsonString);

import 'dart:convert';
import 'UpdateConsentsResModel.dart';

GetMyProfileModel getMyProfileModelFromJson(String str) =>
    GetMyProfileModel.fromJson(json.decode(str));

String getMyProfileModelToJson(GetMyProfileModel data) =>
    json.encode(data.toJson());

class GetMyProfileModel {
  bool? success;
  int? statusCode;
  String? message;
  Data? data;

  GetMyProfileModel({this.success, this.statusCode, this.message, this.data});

  factory GetMyProfileModel.fromJson(Map<String, dynamic> json) =>
      GetMyProfileModel(
        success: json["success"],
        statusCode: json["statusCode"],
        message: json["message"],
        data: json["data"] == null ? null : Data.fromJson(json["data"]),
      );

  Map<String, dynamic> toJson() => {
    "success": success,
    "statusCode": statusCode,
    "message": message,
    "data": data?.toJson(),
  };
}

class Data {
  User? user;

  Data({this.user});

  factory Data.fromJson(Map<String, dynamic> json) =>
      Data(user: json["user"] == null ? null : User.fromJson(json["user"]));

  Map<String, dynamic> toJson() => {"user": user?.toJson()};
}

class User {
  Location? location;
  String? role;
  String? currentAddress;
  String? permanentAddress;
  String? campusLocation;
  String? graduationYear;
  String? id;
  String? name;
  String? email;
  String? phone;
  bool? isVerified;
  bool? isProfileComplete;
  bool? isBlocked;
  String? companyProfileStatus;
  dynamic referredBy;
  String? profileImage;
  String? bio;
  String? profession;
  String? education;
  String? city;
  String? state;
  String? country;
  String? school;
  String? college;
  String? villageTown;
  String? pincode;
  bool? companyVerifiedStatus;
  String? parentPhone;
  String? permanentCity;
  String? permanentState;
  String? permanentPincode;
  String? permanentCountry;
  DateTime? createdAt;
  DateTime? updatedAt;
  bool? requiresAdultReconsent;
  bool? isOver18;
  bool? adult;
  UserConsents? consents;

  User({
    this.location,
    this.role,
    this.currentAddress,
    this.permanentAddress,
    this.campusLocation,
    this.graduationYear,
    this.id,
    this.name,
    this.email,
    this.phone,
    this.isVerified,
    this.isProfileComplete,
    this.isBlocked,
    this.companyProfileStatus,
    this.referredBy,
    this.profileImage,
    this.bio,
    this.profession,
    this.education,
    this.city,
    this.state,
    this.country,
    this.school,
    this.college,
    this.villageTown,
    this.pincode,
    this.companyVerifiedStatus,
    this.parentPhone,
    this.permanentCity,
    this.permanentState,
    this.permanentPincode,
    this.permanentCountry,
    this.createdAt,
    this.updatedAt,
    this.requiresAdultReconsent,
    this.isOver18,
    this.adult,
    this.consents,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    location: json["location"] == null
        ? null
        : Location.fromJson(json["location"]),
    role: json["role"],
    currentAddress: json["currentAddress"],
    permanentAddress: json["permanentAddress"],
    campusLocation: json["campusLocation"],
    graduationYear: json["graduationYear"],
    id: json["_id"],
    name: json["name"],
    email: json["email"],
    phone: json["phone"],
    isVerified: json["isVerified"],
    isProfileComplete: json["isProfileComplete"],
    isBlocked: json["isBlocked"],
    companyProfileStatus: json["companyProfileStatus"],
    referredBy: json["referredBy"],
    profileImage: json["profileImage"],
    bio: json["bio"],
    profession: json["profession"],
    education: json["education"],
    city: json["city"],
    state: json["state"],
    country: json["country"],
    school: json["school"],
    college: json["college"],
    villageTown: json["villageTown"],
    pincode: json["pincode"],
    companyVerifiedStatus: json["companyVerifiedStatus"],
    parentPhone: json["parentPhone"],
    permanentCity: json["permanentCity"],
    permanentState: json["permanentState"],
    permanentPincode: json["permanentPincode"],
    permanentCountry: json["permanentCountry"],
    createdAt: json["createdAt"] == null
        ? null
        : DateTime.tryParse(json["createdAt"].toString()),
    updatedAt: json["updatedAt"] == null
        ? null
        : DateTime.tryParse(json["updatedAt"].toString()),
    requiresAdultReconsent: json["requiresAdultReconsent"] is bool
        ? json["requiresAdultReconsent"] as bool
        : (json["requiresAdultReconsent"]?.toString() == "true"),
    isOver18: json["isOver18"] is bool ? json["isOver18"] as bool : null,
    adult: json["adult"] is bool ? json["adult"] as bool : null,
    consents: json["consents"] == null
        ? null
        : UserConsents.fromJson(json["consents"]),
  );

  Map<String, dynamic> toJson() => {
    "location": location?.toJson(),
    "role": role,
    "currentAddress": currentAddress,
    "permanentAddress": permanentAddress,
    "permanentCity": permanentCity,
    "permanentState": permanentState,
    "permanentPincode": permanentPincode,
    "permanentCountry": permanentCountry,
    "campusLocation": campusLocation,
    "graduationYear": graduationYear,
    "_id": id,
    "name": name,
    "email": email,
    "phone": phone,
    "isVerified": isVerified,
    "isProfileComplete": isProfileComplete,
    "isBlocked": isBlocked,
    "companyProfileStatus": companyProfileStatus,
    "referredBy": referredBy,
    "profileImage": profileImage,
    "bio": bio,
    "profession": profession,
    "education": education,
    "city": city,
    "state": state,
    "country": country,
    "school": school,
    "college": college,
    "villageTown": villageTown,
    "pincode": pincode,
    "companyVerifiedStatus": companyVerifiedStatus,
    "parentPhone": parentPhone,
    "createdAt": createdAt?.toIso8601String(),
    "updatedAt": updatedAt?.toIso8601String(),
    if (requiresAdultReconsent != null)
      "requiresAdultReconsent": requiresAdultReconsent,
    if (isOver18 != null) "isOver18": isOver18,
    if (adult != null) "adult": adult,
  };
}

class Location {
  String? type;
  List<dynamic>? coordinates;

  Location({this.type, this.coordinates});

  factory Location.fromJson(Map<String, dynamic> json) => Location(
    type: json["type"],
    coordinates: json["coordinates"] == null
        ? []
        : List<dynamic>.from(json["coordinates"]!.map((x) => x)),
  );

  Map<String, dynamic> toJson() => {
    "type": type,
    "coordinates": coordinates == null
        ? []
        : List<dynamic>.from(coordinates!.map((x) => x)),
  };
}
