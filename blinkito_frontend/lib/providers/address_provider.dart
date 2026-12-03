import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../core/storage/local_storage.dart';
import '../data/models/user_model.dart';
import '../data/repositories/auth_repository.dart';

/// Saved addresses + the address currently chosen for delivery.
class AddressProvider extends ChangeNotifier {
  AddressProvider({required AuthRepository repository, required LocalStorage storage})
      : _repo = repository,
        _storage = storage;

  final AuthRepository _repo;
  final LocalStorage _storage;

  List<AddressModel> _addresses = [];
  int? _selectedId;
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  List<AddressModel> get addresses => List.unmodifiable(_addresses);
  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  bool get hasAddresses => _addresses.isNotEmpty;
  String? get error => _error;

  /// Chosen address, else the default one, else the first.
  AddressModel? get selected {
    if (_addresses.isEmpty) return null;
    for (final a in _addresses) {
      if (a.id == _selectedId) return a;
    }
    for (final a in _addresses) {
      if (a.isDefault) return a;
    }
    return _addresses.first;
  }

  /// Text for the header: "Delivering in 10 mins to Home".
  String get selectedLabel => selected?.label ?? 'Select address';

  Future<void> load({bool force = false}) async {
    if (_loading || (_loaded && !force)) return;
    _loading = true;
    _selectedId = _storage.selectedAddressId;
    notifyListeners();
    try {
      _addresses = await _repo.addresses();
      _loaded = true;
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void select(AddressModel address) {
    _selectedId = address.id;
    _storage.saveSelectedAddressId(address.id);
    notifyListeners();
  }

  Future<AddressModel?> add(AddressModel address, {bool selectIt = true}) async {
    try {
      final created = await _repo.addAddress(address);
      if (created.isDefault) _addresses = _addresses.map(_withoutDefault).toList();
      _addresses = [created, ..._addresses];
      if (selectIt) {
        _selectedId = created.id;
        await _storage.saveSelectedAddressId(created.id);
      }
      _error = null;
      notifyListeners();
      return created;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<bool> update(int id, AddressModel address) async {
    try {
      final updated = await _repo.updateAddress(id, address);
      _addresses = _addresses
          .map((a) => a.id == id ? updated : (updated.isDefault ? _withoutDefault(a) : a))
          .toList();
      _error = null;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> makeDefault(int id) async {
    try {
      await _repo.setDefaultAddress(id);
      await load(force: true);
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> remove(int id) async {
    try {
      await _repo.deleteAddress(id);
      if (_selectedId == id) {
        _selectedId = null;
        await _storage.saveSelectedAddressId(null);
      }
      await load(force: true); // server may promote a new default
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  /// Called on logout.
  void clear() {
    _addresses = [];
    _selectedId = null;
    _loaded = false;
    _error = null;
    notifyListeners();
  }

  AddressModel _withoutDefault(AddressModel a) => AddressModel(
        id: a.id,
        label: a.label,
        receiverName: a.receiverName,
        receiverPhone: a.receiverPhone,
        line1: a.line1,
        line2: a.line2,
        landmark: a.landmark,
        city: a.city,
        pincode: a.pincode,
        isDefault: false,
      );
}
