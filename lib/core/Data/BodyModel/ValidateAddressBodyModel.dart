class ValidateAddressBodyModel {
  final String city;
  final String state;
  final String pincode;

  ValidateAddressBodyModel({
    required this.city,
    required this.state,
    required this.pincode,
  });

  Map<String, dynamic> toJson() => {
        'city': city,
        'state': state,
        'pincode': pincode,
      };
}
