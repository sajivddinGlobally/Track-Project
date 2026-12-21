import 'dart:convert';

PincodeResModel pincodeResModelFromJson(String str) =>
    PincodeResModel.fromJson(json.decode(str));

String pincodeResModelToJson(PincodeResModel data) =>
    json.encode(data.toJson());

class PincodeResModel {
  final bool? success;
  final String? message;
  final PincodeData? data;

  const PincodeResModel({
    this.success,
    this.message,
    this.data,
  });

  bool get isValid => success == true && data != null;

  factory PincodeResModel.fromJson(Map<String, dynamic> json) =>
      PincodeResModel(
        success: json['success'] is bool
            ? json['success'] as bool
            : json['success']?.toString().toLowerCase() == 'true',
        message: json['message']?.toString(),
        data: json['data'] is Map
            ? PincodeData.fromJson(Map<String, dynamic>.from(json['data']))
            : null,
      );

  Map<String, dynamic> toJson() => {
    if (success != null) 'success': success,
    if (message != null) 'message': message,
    if (data != null) 'data': data!.toJson(),
  };
}

class PincodeData {
  final String? pincode;
  final String? state;
  final String? district;
  final String? city;
  final List<PostOfficeItem> postOffices;

  const PincodeData({
    this.pincode,
    this.state,
    this.district,
    this.city,
    this.postOffices = const [],
  });

  factory PincodeData.fromJson(Map<String, dynamic> json) => PincodeData(
    pincode: json['pincode']?.toString(),
    state: json['state']?.toString(),
    district: json['district']?.toString(),
    city: json['city']?.toString(),
    postOffices: json['postOffices'] is List
        ? (json['postOffices'] as List)
              .whereType<Map>()
              .map(
                (x) => PostOfficeItem.fromJson(Map<String, dynamic>.from(x)),
              )
              .toList()
        : const [],
  );

  Map<String, dynamic> toJson() => {
    if (pincode != null) 'pincode': pincode,
    if (state != null) 'state': state,
    if (district != null) 'district': district,
    if (city != null) 'city': city,
    'postOffices': postOffices.map((x) => x.toJson()).toList(),
  };

  /// Resolves [state] against a canonical list of Indian state names.
  String? matchIndianState(List<String> indianStates) {
    final target = _normalize(state);
    if (target.isEmpty) return null;
    for (final s in indianStates) {
      if (_normalize(s) == target) return s;
    }
    return null;
  }

  /// Best human-readable city name (e.g. `"JAIPUR"` -> `"Jaipur"`).
  String get displayCity {
    final raw = (city?.trim().isNotEmpty == true)
        ? city!.trim()
        : (district?.trim().isNotEmpty == true
              ? district!.trim()
              : (postOffices.isNotEmpty
                    ? (postOffices.first.city ??
                          postOffices.first.district ??
                          '')
                    : ''));
    return _toTitleCase(raw);
  }

  bool matchesState(String? selectedState) {
    final input = _normalize(selectedState);
    if (input.isEmpty) return false;
    final apiState = _normalize(state);
    if (apiState.isNotEmpty && apiState == input) return true;
    return postOffices.any((po) => _normalize(po.state) == input);
  }

  bool matchesCity(String? enteredCity) {
    final input = _normalize(enteredCity);
    if (input.isEmpty) return false;
    final candidates = <String?>[
      city,
      district,
      for (final po in postOffices) ...[
        po.city,
        po.district,
        po.village,
        po.office,
      ],
    ];
    for (final c in candidates) {
      final norm = _normalize(c);
      if (norm.isNotEmpty && (norm == input || norm.contains(input))) {
        return true;
      }
    }
    return false;
  }

  static String _normalize(String? value) =>
      (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String _toTitleCase(String input) {
    final trimmed = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return '';
    return trimmed
        .split(' ')
        .map((w) {
          if (w.isEmpty) return '';
          if (w.length == 1) return w.toUpperCase();
          return '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';
        })
        .join(' ');
  }
}

class PostOfficeItem {
  final String? office;
  final String? city;
  final String? district;
  final String? state;
  final String? village;

  const PostOfficeItem({
    this.office,
    this.city,
    this.district,
    this.state,
    this.village,
  });

  factory PostOfficeItem.fromJson(Map<String, dynamic> json) => PostOfficeItem(
    office: json['office']?.toString(),
    city: json['city']?.toString(),
    district: json['district']?.toString(),
    state: json['state']?.toString(),
    village: json['village']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    if (office != null) 'office': office,
    if (city != null) 'city': city,
    if (district != null) 'district': district,
    if (state != null) 'state': state,
    if (village != null) 'village': village,
  };
}
