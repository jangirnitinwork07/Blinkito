import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/responsive.dart';
import '../../data/models/user_model.dart';
import '../../providers/address_provider.dart';
import '../../providers/auth_provider.dart';
import 'common_widgets.dart';

/// Opens the "Select delivery address" picker (bottom sheet on phones, dialog on wide screens).
/// Sends guests to login first.
Future<void> showAddressPicker(BuildContext context) async {
  if (!context.read<AuthProvider>().isLoggedIn) {
    context.push('${Routes.login}?from=${Uri.encodeComponent(GoRouterState.of(context).uri.toString())}');
    return;
  }
  final addresses = context.read<AddressProvider>();
  if (!addresses.isLoaded) addresses.load();
  await _showAdaptive(context, (ctx) => const _AddressPickerBody());
}

/// Add (existing == null) or edit an address. Returns the saved address.
Future<AddressModel?> showAddressForm(BuildContext context, {AddressModel? existing}) {
  return _showAdaptive<AddressModel>(context, (ctx) => _AddressForm(existing: existing));
}

Future<T?> _showAdaptive<T>(BuildContext context, WidgetBuilder builder) {
  if (Responsive.isWide(context)) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
          child: Padding(padding: const EdgeInsets.only(top: 12), child: builder(ctx)),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
        child: builder(ctx),
      ),
    ),
  );
}

IconData addressIcon(String label) {
  switch (label.toLowerCase()) {
    case 'home':
      return Icons.home_rounded;
    case 'work':
      return Icons.work_rounded;
    default:
      return Icons.location_on_rounded;
  }
}

class _AddressPickerBody extends StatelessWidget {
  const _AddressPickerBody();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AddressProvider>();
    final selectedId = provider.selected?.id;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Select delivery address', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a new address'),
            onPressed: () async {
              final created = await showAddressForm(context);
              if (created != null && context.mounted) Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: 12),
          if (provider.isLoading && provider.addresses.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (provider.addresses.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No saved addresses yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: provider.addresses.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final a = provider.addresses[i];
                  final selected = a.id == selectedId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    onTap: () {
                      provider.select(a);
                      Navigator.of(context).pop();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.lilac : AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: selected ? AppColors.primary : AppColors.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(addressIcon(a.label), color: AppColors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    if (a.isDefault) ...[
                                      const SizedBox(width: 6),
                                      const _Pill('Default'),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  a.fullAddress,
                                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () => showAddressForm(context, existing: a),
                          ),
                          if (selected) const Icon(Icons.check_circle_rounded, color: AppColors.primary),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: AppColors.lilacDark, borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.action)),
      );
}

class _AddressForm extends StatefulWidget {
  const _AddressForm({this.existing});
  final AddressModel? existing;

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _line1;
  late final TextEditingController _line2;
  late final TextEditingController _landmark;
  late final TextEditingController _city;
  late final TextEditingController _pincode;
  late final TextEditingController _name;
  late String _label;
  late bool _isDefault;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final user = context.read<AuthProvider>().user;
    _line1 = TextEditingController(text: e?.line1 ?? '');
    _line2 = TextEditingController(text: e?.line2 ?? '');
    _landmark = TextEditingController(text: e?.landmark ?? '');
    _city = TextEditingController(text: e?.city ?? '');
    _pincode = TextEditingController(text: e?.pincode ?? '');
    _name = TextEditingController(text: e?.receiverName ?? user?.name ?? '');
    _label = e?.label ?? 'Home';
    _isDefault = e?.isDefault ?? false;
  }

  @override
  void dispose() {
    for (final c in [_line1, _line2, _landmark, _city, _pincode, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) => (v == null || v.trim().length < 2) ? 'Required' : null;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final provider = context.read<AddressProvider>();
    final address = AddressModel(
      id: widget.existing?.id,
      label: _label,
      receiverName: _name.text.trim().isEmpty ? null : _name.text.trim(),
      receiverPhone: context.read<AuthProvider>().user?.phone,
      line1: _line1.text.trim(),
      line2: _line2.text.trim().isEmpty ? null : _line2.text.trim(),
      landmark: _landmark.text.trim().isEmpty ? null : _landmark.text.trim(),
      city: _city.text.trim(),
      pincode: _pincode.text.trim(),
      isDefault: _isDefault,
    );
    AddressModel? saved;
    if (widget.existing?.id != null) {
      final ok = await provider.update(widget.existing!.id!, address);
      saved = ok ? address : null;
    } else {
      saved = await provider.add(address);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved != null) {
      Navigator.of(context).pop(saved);
    } else {
      showSnack(context, provider.error ?? 'Could not save address', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'Add delivery address' : 'Edit address',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final l in const ['Home', 'Work', 'Other'])
                  ChoiceChip(
                    avatar: Icon(addressIcon(l), size: 16, color: _label == l ? Colors.white : AppColors.primary),
                    label: Text(l),
                    selected: _label == l,
                    showCheckmark: false,
                    labelStyle: TextStyle(color: _label == l ? Colors.white : AppColors.textPrimary),
                    onSelected: (_) => setState(() => _label = l),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _line1,
              validator: _required,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Flat / House no. / Floor / Building *'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _line2,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Area / Street / Sector'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _landmark,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nearby landmark (optional)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    validator: _required,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'City *'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _pincode,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '') ? null : '6-digit pincode',
                    decoration: const InputDecoration(labelText: 'Pincode *', counterText: ''),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: "Receiver's name"),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _isDefault,
              onChanged: (v) => setState(() => _isDefault = v ?? false),
              title: const Text('Make this my default address'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const SizedBox(height: 4),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Save address'),
            ),
          ],
        ),
      ),
    );
  }
}
