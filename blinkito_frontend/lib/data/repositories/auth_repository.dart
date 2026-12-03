import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../models/user_model.dart';

class LoginResult {
  const LoginResult({required this.token, required this.user, required this.isNewUser});
  final String token;
  final UserModel user;
  final bool isNewUser;
}

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  /// Sends the OTP. Returns the dummy OTP when the backend runs with DEBUG=true.
  Future<String?> sendOtp(String phone) async {
    final data = await _api.post(ApiConstants.login, data: {'phone': phone});
    return (data as Map<String, dynamic>)['dev_otp'] as String?;
  }

  Future<LoginResult> verifyOtp(String phone, String otp, {String? name}) async {
    final data = await _api.post(
      ApiConstants.verifyOtp,
      data: {'phone': phone, 'otp': otp, if (name != null && name.isNotEmpty) 'name': name},
    ) as Map<String, dynamic>;
    return LoginResult(
      token: data['access_token'] as String,
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
      isNewUser: data['is_new_user'] as bool? ?? false,
    );
  }

  Future<UserModel> me() async =>
      UserModel.fromJson(await _api.get(ApiConstants.me) as Map<String, dynamic>);

  Future<UserModel> updateProfile({String? name, String? email}) async {
    final data = await _api.put(ApiConstants.me, data: {
      if (name != null) 'name': name,
      if (email != null) 'email': email,
    });
    return UserModel.fromJson(data as Map<String, dynamic>);
  }

  // ---- addresses
  Future<List<AddressModel>> addresses() async {
    final data = await _api.get(ApiConstants.addresses) as List;
    return data.map((e) => AddressModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<AddressModel> addAddress(AddressModel address) async {
    final data = await _api.post(ApiConstants.addresses, data: address.toRequest());
    return AddressModel.fromJson(data as Map<String, dynamic>);
  }

  Future<AddressModel> updateAddress(int id, AddressModel address) async {
    final data = await _api.put('${ApiConstants.addresses}/$id', data: address.toRequest());
    return AddressModel.fromJson(data as Map<String, dynamic>);
  }

  Future<AddressModel> setDefaultAddress(int id) async {
    final data = await _api.patch('${ApiConstants.addresses}/$id/default');
    return AddressModel.fromJson(data as Map<String, dynamic>);
  }

  Future<void> deleteAddress(int id) => _api.delete('${ApiConstants.addresses}/$id');
}
