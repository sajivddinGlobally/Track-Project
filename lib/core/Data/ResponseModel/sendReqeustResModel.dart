// To parse this JSON data, do
//
//     final sendRequest = sendRequestFromJson(jsonString);

import 'dart:convert';

SendRequest sendRequestFromJson(String str) => SendRequest.fromJson(json.decode(str));

String sendRequestToJson(SendRequest data) => json.encode(data.toJson());

class SendRequest {
    bool? success;
    bool? parentApprovalRequired;
    String? message;
    Data? data;

    SendRequest({
        this.success,
        this.parentApprovalRequired,
        this.message,
        this.data,
    });

    factory SendRequest.fromJson(Map<String, dynamic> json) => SendRequest(
        success: json["success"],
        parentApprovalRequired: json["parentApprovalRequired"] is bool
            ? json["parentApprovalRequired"] as bool
            : null,
        message: json["message"],
        data: json["data"] == null ? null : Data.fromJson(json["data"]),
    );

    Map<String, dynamic> toJson() => {
        "success": success,
        if (parentApprovalRequired != null)
          "parentApprovalRequired": parentApprovalRequired,
        "message": message,
        "data": data?.toJson(),
    };
}

class Data {
    String? senderId;
    String? receiverId;
    String? status;
    String? pairKey;
    dynamic respondedAt;
    dynamic blockedBy;
    String? id;
    String? approvalId;
    DateTime? createdAt;
    DateTime? updatedAt;

    Data({
        this.senderId,
        this.receiverId,
        this.status,
        this.pairKey,
        this.respondedAt,
        this.blockedBy,
        this.id,
        this.approvalId,
        this.createdAt,
        this.updatedAt,
    });

    factory Data.fromJson(Map<String, dynamic> json) => Data(
        senderId: json["senderId"]?.toString(),
        receiverId: json["receiverId"]?.toString(),
        status: json["status"]?.toString(),
        pairKey: json["pairKey"]?.toString(),
        respondedAt: json["respondedAt"],
        blockedBy: json["blockedBy"],
        id: json["_id"]?.toString(),
        approvalId: json["approvalId"]?.toString(),
        createdAt: json["createdAt"] == null ? null : DateTime.tryParse(json["createdAt"].toString()),
        updatedAt: json["updatedAt"] == null ? null : DateTime.tryParse(json["updatedAt"].toString()),
    );

    Map<String, dynamic> toJson() => {
        "senderId": senderId,
        "receiverId": receiverId,
        "status": status,
        "pairKey": pairKey,
        "respondedAt": respondedAt,
        "blockedBy": blockedBy,
        "_id": id,
        if (approvalId != null) "approvalId": approvalId,
        "createdAt": createdAt?.toIso8601String(),
        "updatedAt": updatedAt?.toIso8601String(),
    };
}
