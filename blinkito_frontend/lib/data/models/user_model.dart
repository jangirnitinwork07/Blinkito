import 'json_utils.dart';

class UserModel {
  const UserModel({
    required this.id,
    required this.phone,
    required this.role,
    this.name,
    this.email,
    this.createdAt,
  });

  final int id;
  final String phone;
  final String? name;
  final String? email;
  final String role; // "customer" | "admin"
  final DateTime? createdAt;

  bool get isAdmin => role == 'admin';
  String get displayName => (name != null && name!.trim().isNotEmpty) ? name! : 'Blinkito User';

  factory UserModel.fromJson(Map<String, dynamic> j) => UserModel(
        id: toInt(j['id']),
        phone: j['phone'] as String? ?? '',
        name: j['name'] as String?,
        email: j['email'] as String?,
        role: j['role'] as String? ?? 'customer',
        createdAt: toDate(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'name': name,
        'email': email,
        'role': role,
        'created_at': createdAt?.toIso8601String(),
      };
}

class AddressModel {
  const AddressModel({
    this.id,
    this.label = 'Home',
    this.receiverName,
    this.receiverPhone,
    required this.line1,
    this.line2,
    this.landmark,
    required this.city,
    required this.pincode,
    this.isDefault = false,
  });

  final int? id;
  final String label; // Home / Work / Other
  final String? receiverName;
  final String? receiverPhone;
  final String line1;
  final String? line2;
  final String? landmark;
  final String city;
  final String pincode;
  final bool isDefault;

  /// One line for cards: "Flat 12, Sunrise Apts, MI Road, Jaipur - 302001"
  String get fullAddress {
    final parts = [line1, line2, landmark, city]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    return '${parts.join(', ')} - $pincode';
  }

  String get shortAddress => [line1, line2].whereType<String>().where((s) => s.isNotEmpty).join(', ');

  factory AddressModel.fromJson(Map<String, dynamic> j) => AddressModel(
        id: j['id'] == null ? null : toInt(j['id']),
        label: j['label'] as String? ?? 'Home',
        receiverName: j['receiver_name'] as String?,
        receiverPhone: j['receiver_phone'] as String?,
        line1: j['line1'] as String? ?? '',
        line2: j['line2'] as String?,
        landmark: j['landmark'] as String?,
        city: j['city'] as String? ?? '',
        pincode: j['pincode'] as String? ?? '',
        isDefault: j['is_default'] as bool? ?? false,
      );

  /// Body for POST/PUT /auth/addresses (and inline order addresses).
  Map<String, dynamic> toRequest({bool includeDefault = true}) => {
        'label': label,
        'receiver_name': receiverName,
        'receiver_phone': receiverPhone,
        'line1': line1,
        'line2': line2,
        'landmark': landmark,
        'city': city,
        'pincode': pincode,
        if (includeDefault) 'is_default': isDefault,
      };
}
