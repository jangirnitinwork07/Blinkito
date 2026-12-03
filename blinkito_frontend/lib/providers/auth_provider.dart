import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../core/storage/local_storage.dart';
import '../data/models/user_model.dart';
import '../data/repositories/auth_repository.dart';

/// Phone + OTP login, session persistence, profile.
class AuthProvider extends ChangeNotifier {
  AuthProvider({required AuthRepository repository, required LocalStorage storage, required ApiClient api})
      : _repo = repository,
        _storage = storage {
    api.onUnauthorized = () => logout(expired: true);
  }

  final AuthRepository _repo;
  final LocalStorage _storage;

  UserModel? _user;
  String? _token;
  bool _loading = false;
  String? _error;
  String? _pendingPhone; // phone waiting for OTP
  String? _devOtp; // shown in dev builds to make testing easy
  bool _sessionExpired = false;

  /// Runs before a normal logout while the token is still valid (e.g. unregister push token).
  Future<void> Function()? beforeLogout;

  UserModel? get user => _user;
  String? get token => _token;
  bool get isLoggedIn => _token != null && _user != null;
  bool get isAdmin => _user?.isAdmin ?? false;
  bool get isLoading => _loading;
  String? get error => _error;
  String? get pendingPhone => _pendingPhone;
  String? get devOtp => _devOtp;
  bool get otpSent => _pendingPhone != null;

  /// True once after the server rejected a stored token (UI can show "Session expired").
  bool consumeSessionExpired() {
    final value = _sessionExpired;
    _sessionExpired = false;
    return value;
  }

  /// Restores a saved session (call before runApp) and refreshes the profile in the background.
  void init() {
    _token = _storage.token;
    final saved = _storage.user;
    if (_token != null && saved != null) {
      _user = UserModel.fromJson(saved);
      refreshProfile();
    } else {
      _token = null;
    }
  }

  Future<bool> sendOtp(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(cleaned)) {
      _setError('Enter a valid 10-digit mobile number');
      return false;
    }
    _setLoading(true);
    try {
      _devOtp = await _repo.sendOtp(cleaned);
      _pendingPhone = cleaned;
      _error = null;
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> verifyOtp(String otp, {String? name}) async {
    final phone = _pendingPhone;
    if (phone == null) {
      _setError('Please request an OTP first');
      return false;
    }
    if (otp.trim().length < 4) {
      _setError('Enter the OTP sent to your phone');
      return false;
    }
    _setLoading(true);
    try {
      final result = await _repo.verifyOtp(phone, otp.trim(), name: name?.trim());
      _token = result.token;
      _user = result.user;
      await _storage.saveSession(result.token, result.user.toJson());
      _pendingPhone = null;
      _devOtp = null;
      _error = null;
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Back to the phone step of the login form.
  void changePhone() {
    _pendingPhone = null;
    _devOtp = null;
    _error = null;
    notifyListeners();
  }

  Future<void> refreshProfile() async {
    if (_token == null) return;
    try {
      _user = await _repo.me();
      await _storage.saveUser(_user!.toJson());
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isUnauthorized) await logout(expired: true);
      // other errors (offline): keep the cached user
    }
  }

  Future<bool> updateProfile({String? name, String? email}) async {
    _setLoading(true);
    try {
      _user = await _repo.updateProfile(name: name, email: email);
      await _storage.saveUser(_user!.toJson());
      _error = null;
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> logout({bool expired = false}) async {
    if (_token == null && _user == null) return;
    if (!expired && beforeLogout != null) {
      try {
        await beforeLogout!().timeout(const Duration(seconds: 5));
      } catch (_) {
        // never block logout on this
      }
    }
    _token = null;
    _user = null;
    _pendingPhone = null;
    _devOtp = null;
    _sessionExpired = expired;
    await _storage.clearSession();
    notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _loading = value;
    notifyListeners();
  }

  void _setError(String message) {
    _error = message;
    notifyListeners();
  }
}
