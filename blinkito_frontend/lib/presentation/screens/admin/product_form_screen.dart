import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/admin_provider.dart';
import '../../widgets/admin_shell.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/common_widgets.dart';

/// Add a product (productId == null) or edit an existing one.
/// Fields: Name, Category, Price, MRP, Unit/Weight, Stock, Image URL, description, highlights.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.productId});
  final int? productId;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _mrp = TextEditingController();
  final _unit = TextEditingController();
  final _stock = TextEditingController(text: '0');
  final _image = TextEditingController();
  final _description = TextEditingController();
  final _highlights = TextEditingController();
  final _eta = TextEditingController(text: '10');
  int? _categoryId;
  bool _available = true;
  bool _loading = true;
  bool _filled = false;

  bool get _isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    _image.addListener(() => setState(() {})); // live preview
    _price.addListener(() => setState(() {})); // live discount
    _mrp.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    final admin = context.read<AdminProvider>();
    if (admin.categories.isEmpty) await admin.loadCategories();
    if (_isEdit && admin.productById(widget.productId!) == null) {
      await admin.loadProducts(keepFilters: true);
    }
    if (!mounted) return;
    final p = _isEdit ? admin.productById(widget.productId!) : null;
    if (p != null) _fill(p);
    _categoryId ??= admin.categories.isNotEmpty ? admin.categories.first.id : null;
    setState(() => _loading = false);
  }

  void _fill(ProductModel p) {
    _filled = true;
    _name.text = p.name;
    _price.text = _num(p.price);
    _mrp.text = _num(p.mrp);
    _unit.text = p.unit;
    _stock.text = '${p.stock}';
    _image.text = p.imageUrl ?? '';
    _description.text = p.description ?? '';
    _highlights.text = p.highlights.join('\n');
    _eta.text = '${p.etaMinutes}';
    _categoryId = p.categoryId;
    _available = p.isAvailable;
  }

  String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    for (final c in [_name, _price, _mrp, _unit, _stock, _image, _description, _highlights, _eta]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      showSnack(context, 'Please create a category first', error: true);
      return;
    }
    final product = ProductModel(
      id: widget.productId ?? 0,
      name: _name.text.trim(),
      categoryId: _categoryId!,
      price: double.parse(_price.text.trim()),
      mrp: double.parse(_mrp.text.trim()),
      unit: _unit.text.trim(),
      stock: int.parse(_stock.text.trim()),
      imageUrl: _image.text.trim().isEmpty ? null : _image.text.trim(),
      description: _description.text.trim().isEmpty ? null : _description.text.trim(),
      highlights: _highlights.text
          .split(RegExp(r'[\n,]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      isAvailable: _available,
      etaMinutes: int.tryParse(_eta.text.trim()) ?? 10,
    );
    final error = await context.read<AdminProvider>().saveProduct(product, id: widget.productId);
    if (!mounted) return;
    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }
    showSnack(context, _isEdit ? 'Product updated' : 'Product added');
    context.go(Routes.adminProducts);
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _money(String? v) {
    final d = double.tryParse(v?.trim() ?? '');
    if (d == null || d <= 0) return 'Enter an amount above 0';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final wide = Responsive.isWide(context);
    final pad = Responsive.value<double>(context, mobile: 12, tablet: 20, desktop: 24);

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_isEdit && !_filled) {
      body = EmptyState(
        icon: Icons.search_off_rounded,
        title: 'Product not found',
        actionLabel: 'Back to products',
        onAction: () => context.go(Routes.adminProducts),
      );
    } else {
      final fields = _buildFields(admin);
      final preview = _Preview(
        name: _name.text,
        unit: _unit.text,
        imageUrl: _image.text.trim(),
        price: double.tryParse(_price.text.trim()),
        mrp: double.tryParse(_mrp.text.trim()),
      );
      body = Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.all(pad),
          children: [
            ResponsiveWrapper(
              maxWidth: 1100,
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: fields),
                        const SizedBox(width: 20),
                        Expanded(flex: 2, child: preview),
                      ],
                    )
                  : Column(children: [preview, const SizedBox(height: 14), fields]),
            ),
          ],
        ),
      );
    }

    return AdminShell(
      section: AdminSection.products,
      title: _isEdit ? 'Edit product' : 'Add product',
      actions: [
        TextButton(onPressed: () => context.go(Routes.adminProducts), child: const Text('Cancel')),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          onPressed: admin.isSaving || _loading ? null : _save,
          icon: admin.isSaving
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.check_rounded),
          label: Text(_isEdit ? 'Save' : 'Add'),
        ),
      ],
      child: body,
    );
  }

  Widget _buildFields(AdminProvider admin) {
    final money = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))];
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return AdminCard(
      title: 'Product details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            validator: _required,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Product name *', hintText: 'e.g. Fresh Malai Paneer'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _categoryId,
            decoration: const InputDecoration(labelText: 'Category *'),
            items: [
              for (final c in admin.categories)
                DropdownMenuItem(value: c.id, child: Text(c.isActive ? c.name : '${c.name} (inactive)')),
            ],
            validator: (v) => v == null ? 'Choose a category' : null,
            onChanged: (v) => setState(() => _categoryId = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _price,
                  validator: _money,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: money,
                  decoration: const InputDecoration(labelText: 'Selling price (₹) *'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _mrp,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: money,
                  validator: (v) {
                    final err = _money(v);
                    if (err != null) return err;
                    final price = double.tryParse(_price.text.trim()) ?? 0;
                    return double.parse(v!.trim()) < price ? 'MRP must be ≥ price' : null;
                  },
                  decoration: const InputDecoration(labelText: 'MRP (₹) *'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _unit,
                  validator: _required,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Unit / Weight *', hintText: '500 g, 1 L, 6 pcs'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _stock,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  validator: (v) => int.tryParse(v?.trim() ?? '') == null ? 'Enter stock' : null,
                  decoration: const InputDecoration(labelText: 'Stock *'),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 110,
                child: TextFormField(
                  controller: _eta,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(labelText: 'ETA (min)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _image,
            keyboardType: TextInputType.url,
            validator: (v) {
              final t = v?.trim() ?? '';
              if (t.isEmpty) return null;
              final uri = Uri.tryParse(t);
              return (uri == null || !uri.hasScheme || !uri.scheme.startsWith('http')) ? 'Enter a valid http(s) URL' : null;
            },
            decoration: const InputDecoration(
              labelText: 'Image URL',
              hintText: 'https://...',
              prefixIcon: Icon(Icons.image_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _description,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Description', alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _highlights,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Highlights (one per line)',
              hintText: 'Farm fresh\nRich in protein',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _available,
            onChanged: (v) => setState(() => _available = v),
            title: const Text('Available in store'),
            subtitle: const Text('Turn off to hide the product without deleting it'),
          ),
        ],
      ),
    );
  }
}

/// Live preview of how the product card will look.
class _Preview extends StatelessWidget {
  const _Preview({required this.name, required this.unit, required this.imageUrl, this.price, this.mrp});

  final String name;
  final String unit;
  final String imageUrl;
  final double? price;
  final double? mrp;

  @override
  Widget build(BuildContext context) {
    final discount = (price != null && mrp != null && mrp! > price!) ? ((mrp! - price!) * 100 / mrp!).round() : 0;
    return AdminCard(
      title: 'Preview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.3,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AppNetworkImage(url: imageUrl.isEmpty ? null : imageUrl, borderRadius: AppRadius.md),
                ),
                if (discount > 0)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(6)),
                      child: Text('$discount% OFF',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(name.isEmpty ? 'Product name' : name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          Text(unit.isEmpty ? 'Unit' : unit, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(price != null ? Fmt.rupees(price!) : '₹ --',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              if (discount > 0) ...[
                const SizedBox(width: 8),
                Text(Fmt.rupees(mrp!),
                    style: const TextStyle(color: AppColors.textSecondary, decoration: TextDecoration.lineThrough)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
