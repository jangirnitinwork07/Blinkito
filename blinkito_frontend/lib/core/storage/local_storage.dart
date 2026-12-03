import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small wrapper over SharedPreferences (works on mobile and web).
/// Values are cached in memory so reads are synchronous.
class LocalStorage {
  LocalStorage._(this._prefs);

  final SharedPreferences _prefs;

  static const _kToken = 'auth_token';
  static const _kUser = 'auth_user';
  static const _kCart = 'cart_items';
  static const _kCoupon = 'cart_coupon';
  static const _kAddressId = 'selected_address_id';

  static Future<LocalStorage> init() async =>
      LocalStorage._(await SharedPreferences.getInstance());

  // ---- auth
  String? get token => _prefs.getString(_kToken);

  Map<String, dynamic>? get user => _readJson(_kUser) as Map<String, dynamic>?;

  Future<void> saveSession(String token, Map<String, dynamic> user) async {
    await _prefs.setString(_kToken, token);
    await _prefs.setString(_kUser, jsonEncode(user));
  }

  Future<void> saveUser(Map<String, dynamic> user) => _prefs.setString(_kUser, jsonEncode(user));

  Future<void> clearSession() async {
    await _prefs.remove(_kToken);
    await _prefs.remove(_kUser);
    await _prefs.remove(_kAddressId);
  }

  // ---- cart
  List<dynamic> get cart => (_readJson(_kCart) as List<dynamic>?) ?? const [];

  Future<void> saveCart(List<Map<String, dynamic>> items) =>
      _prefs.setString(_kCart, jsonEncode(items));

  String? get coupon => _prefs.getString(_kCoupon);

  Future<void> saveCoupon(String? code) =>
      code == null ? _prefs.remove(_kCoupon) : _prefs.setString(_kCoupon, code);

  // ---- address
  int? get selectedAddressId => _prefs.getInt(_kAddressId);

  Future<void> saveSelectedAddressId(int? id) =>
      id == null ? _prefs.remove(_kAddressId) : _prefs.setInt(_kAddressId, id);

  dynamic _readJson(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }
}
