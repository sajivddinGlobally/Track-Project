class ValidateAddressResModel {
  final bool? success;
  final int? statusCode;
  final String? message;
  final ValidateAddressData? data;

  ValidateAddressResModel({
    this.success,
    this.statusCode,
    this.message,
    this.data,
  });

  factory ValidateAddressResModel.fromJson(Map<String, dynamic> json) =>
      ValidateAddressResModel(
        success: json['success'] == true,
        statusCode: json['statusCode'] is int
            ? json['statusCode'] as int
            : int.tryParse(json['statusCode']?.toString() ?? ''),
        message: json['message']?.toString(),
        data: json['data'] is Map
            ? ValidateAddressData.fromJson(
                Map<String, dynamic>.from(json['data']),
              )
            : null,
      );
}

class ValidateAddressData {
  final String? city;
  final String? state;
  final String? pincode;
  final bool? validAddress;

  ValidateAddressData({
    this.city,
    this.state,
    this.pincode,
    this.validAddress,
  });

  factory ValidateAddressData.fromJson(Map<String, dynamic> json) =>
      ValidateAddressData(
        city: json['city']?.toString(),
        state: json['state']?.toString(),
        pincode: json['pincode']?.toString(),
        validAddress: json['validAddress'] == true,
      );
}
