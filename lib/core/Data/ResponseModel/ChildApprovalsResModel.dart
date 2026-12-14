import 'dart:convert';

ChildApprovalsResModel childApprovalsResModelFromJson(String str) =>
    ChildApprovalsResModel.fromJson(json.decode(str));

String childApprovalsResModelToJson(ChildApprovalsResModel data) =>
    json.encode(data.toJson());

class ChildApprovalsResModel {
  bool? success;
  String? message;
  int? count;
  List<ChildApprovalItem>? data;

  ChildApprovalsResModel({
    this.success,
    this.message,
    this.count,
    this.data,
  });

  factory ChildApprovalsResModel.fromJson(Map<String, dynamic> json) {
    final rawList = json["data"];
    final items = rawList is List
        ? rawList
              .whereType<Map>()
              .map(
                (e) => ChildApprovalItem.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList()
        : <ChildApprovalItem>[];
    final parsedCount = json["count"] is int
        ? json["count"] as int
        : int.tryParse(json["count"]?.toString() ?? '') ?? items.length;
    return ChildApprovalsResModel(
      success: json["success"] == true,
      message: json["message"]?.toString(),
      count: parsedCount,
      data: items,
    );
  }

  Map<String, dynamic> toJson() => {
        "success": success,
        if (message != null) "message": message,
        if (count != null) "count": count,
        "data": data?.map((e) => e.toJson()).toList(),
      };
}

class ChildApprovalUserRef {
  String? id;
  String? name;
  String? phone;
  String? email;
  String? profileImage;

  ChildApprovalUserRef({
    this.id,
    this.name,
    this.phone,
    this.email,
    this.profileImage,
  });

  factory ChildApprovalUserRef.fromDynamic(dynamic raw) {
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      return ChildApprovalUserRef(
        id: (map["_id"] ?? map["id"])?.toString(),
        name: map["name"]?.toString(),
        phone: map["phone"]?.toString(),
        email: map["email"]?.toString(),
        profileImage: map["profileImage"]?.toString(),
      );
    }
    if (raw != null) {
      return ChildApprovalUserRef(id: raw.toString());
    }
    return ChildApprovalUserRef();
  }

  Map<String, dynamic> toJson() => {
        if (id != null) "_id": id,
        if (name != null) "name": name,
        if (phone != null) "phone": phone,
        if (email != null) "email": email,
        if (profileImage != null) "profileImage": profileImage,
      };
}

class ChildApprovalItem {
  String? id;
  ChildApprovalUserRef? child;
  ChildApprovalUserRef? targetUser;
  String? childName;
  String? targetName;
  String? actionType;
  String? status;
  String? message;
  DateTime? createdAt;

  ChildApprovalItem({
    this.id,
    this.child,
    this.targetUser,
    this.childName,
    this.targetName,
    this.actionType,
    this.status,
    this.message,
    this.createdAt,
  });

  String get displayChildName {
    final direct = childName?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    final refName = child?.name?.trim() ?? '';
    if (refName.isNotEmpty) return refName;
    final refPhone = child?.phone?.trim() ?? '';
    if (refPhone.isNotEmpty) return refPhone;
    return 'Your child';
  }

  String get displayTargetName {
    final direct = targetName?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    final refName = targetUser?.name?.trim() ?? '';
    if (refName.isNotEmpty) return refName;
    final refPhone = targetUser?.phone?.trim() ?? '';
    if (refPhone.isNotEmpty) return refPhone;
    return 'this contact';
  }

  String describeAction({bool isHindi = false}) {
    final c = displayChildName;
    final t = displayTargetName;
    switch (actionType?.trim()) {
      case 'send_invite':
        return isHindi
            ? '$c, $t को कनेक्शन आमंत्रण भेजना चाहते हैं।'
            : '$c wants to send invite to $t';
      case 'accept_invite':
        return isHindi
            ? '$c, $t का कनेक्शन अनुरोध स्वीकार करना चाहते हैं।'
            : '$c wants to accept request from $t';
      case 'location_share_on':
        return isHindi
            ? '$c, $t के साथ लोकेशन शेयरिंग चालू करना चाहते हैं।'
            : '$c wants to turn ON location sharing with $t';
      case 'location_share_off':
        return isHindi
            ? '$c, $t के साथ लोकेशन शेयरिंग बंद करना चाहते हैं।'
            : '$c wants to turn OFF location sharing with $t';
      default:
        if (message != null && message!.trim().isNotEmpty) {
          return message!.trim();
        }
        return isHindi
            ? '$c एक नेटवर्क कार्रवाई की अनुमति चाहते हैं ($t)।'
            : '$c requested approval for ${actionType ?? 'network action'} ($t)';
    }
  }

  factory ChildApprovalItem.fromJson(Map<String, dynamic> json) =>
      ChildApprovalItem(
        id: (json["_id"] ?? json["id"] ?? json["approvalId"])?.toString(),
        child: json["childId"] != null
            ? ChildApprovalUserRef.fromDynamic(json["childId"])
            : (json["child"] != null
                  ? ChildApprovalUserRef.fromDynamic(json["child"])
                  : null),
        targetUser: json["targetUserId"] != null
            ? ChildApprovalUserRef.fromDynamic(json["targetUserId"])
            : (json["targetUser"] != null
                  ? ChildApprovalUserRef.fromDynamic(json["targetUser"])
                  : null),
        childName: json["childName"]?.toString(),
        targetName: json["targetName"]?.toString(),
        actionType: json["actionType"]?.toString(),
        status: json["status"]?.toString(),
        message: json["message"]?.toString(),
        createdAt: json["createdAt"] == null
            ? null
            : DateTime.tryParse(json["createdAt"].toString()),
      );

  Map<String, dynamic> toJson() => {
        if (id != null) "_id": id,
        if (child != null) "childId": child?.toJson(),
        if (targetUser != null) "targetUserId": targetUser?.toJson(),
        if (childName != null) "childName": childName,
        if (targetName != null) "targetName": targetName,
        if (actionType != null) "actionType": actionType,
        if (status != null) "status": status,
        if (message != null) "message": message,
        if (createdAt != null) "createdAt": createdAt?.toIso8601String(),
      };
}
