import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/admin_provider.dart';
import '../../widgets/admin_shell.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/common_widgets.dart';

/// Product CRUD: search, filter by category, edit price/stock, toggle availability, delete.
class ManageProductsScreen extends StatefulWidget {
  const ManageProductsScreen({super.key});

  @override
  State<ManageProductsScreen> createState() => _ManageProductsScreenState();
}

class _ManageProductsScreenState extends State<ManageProductsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _lowStockOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final admin = context.read<AdminProvider>();
      _search.text = admin.productSearch;
      admin.loadCategories();
      admin.loadProducts(keepFilters: true);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final admin = context.read<AdminProvider>();
      admin.loadProducts(search: value.trim(), categoryId: admin.productCategoryFilter);
    });
  }

  Future<void> _delete(ProductModel p) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${p.name}?',
      message: 'This removes the product from the store. Past orders keep their copy of it.\n'
          'Tip: switch "Available" off instead if you only want to hide it.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final error = await context.read<AdminProvider>().deleteProduct(p.id);
    if (mounted) showSnack(context, error ?? '${p.name} deleted', error: error != null);
  }

  Future<void> _toggle(ProductModel p) async {
    final error = await context.read<AdminProvider>().toggleProduct(p.id);
    if (mounted && error != null) showSnack(context, error, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final wide = Responsive.isWide(context);
    final products = _lowStockOnly ? admin.products.where((p) => p.stock <= 10).toList() : admin.products;
    final pad = Responsive.value<double>(context, mobile: 12, tablet: 20, desktop: 24);

    final toolbar = Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: wide ? 300 : double.infinity,
          child: TextField(
            controller: _search,
            onChanged: (v) {
              setState(() {}); // show/hide the clear button
              _onSearch(v);
            },
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search products',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _search.clear();
                        _onSearch('');
                      },
                    ),
            ),
          ),
        ),
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int?>(
              value: admin.productCategoryFilter,
              hint: const Text('All categories'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('All categories')),
                for (final c in admin.categories) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
              ],
              onChanged: (id) => admin.loadProducts(search: _search.text.trim(), categoryId: id),
            ),
          ),
        ),
        FilterChip(
          label: const Text('Low stock only'),
          selected: _lowStockOnly,
          onSelected: (v) => setState(() => _lowStockOnly = v),
        ),
        Text('${products.length} products', style: const TextStyle(color: AppColors.textSecondary)),
      ],
    );

    Widget list;
    if (admin.isProductsLoading && admin.products.isEmpty) {
      list = const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
    } else if (products.isEmpty) {
      list = const EmptyState(icon: Icons.inventory_2_outlined, title: 'No products match your filters');
    } else if (wide) {
      list = AdminCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            const _TableHeader(),
            for (final p in products) ...[
              const Divider(),
              _ProductRow(
                product: p,
                categoryName: admin.categoryName(p.categoryId),
                onToggle: () => _toggle(p),
                onDelete: () => _delete(p),
              ),
            ],
          ],
        ),
      );
    } else {
      list = Column(
        children: [
          for (final p in products)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ProductCardMobile(
                product: p,
                categoryName: admin.categoryName(p.categoryId),
                onToggle: () => _toggle(p),
                onDelete: () => _delete(p),
              ),
            ),
        ],
      );
    }

    return AdminShell(
      section: AdminSection.products,
      title: 'Products',
      actions: [
        if (wide)
          ElevatedButton.icon(
            onPressed: () => context.go(Routes.adminNewProduct),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add product'),
          ),
      ],
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.action,
              foregroundColor: Colors.white,
              onPressed: () => context.go(Routes.adminNewProduct),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add product'),
            ),
      child: RefreshIndicator(
        onRefresh: () => admin.loadProducts(keepFilters: true),
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 96),
          children: [toolbar, const SizedBox(height: 16), list],
        ),
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.5);
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('PRODUCT', style: style)),
          Expanded(flex: 2, child: Text('CATEGORY', style: style)),
          Expanded(flex: 2, child: Text('PRICE / MRP', style: style)),
          Expanded(flex: 2, child: Text('STOCK', style: style)),
          SizedBox(width: 90, child: Text('AVAILABLE', style: style)),
          SizedBox(width: 100, child: Text('ACTIONS', style: style, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.categoryName,
    required this.onToggle,
    required this.onDelete,
  });

  final ProductModel product;
  final String categoryName;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Opacity(
      opacity: p.isAvailable ? 1 : 0.55,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Row(
                children: [
                  ProductThumb(url: p.imageUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(p.unit, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(categoryName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13)),
            ),
            Expanded(
              flex: 2,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: Fmt.rupees(p.price), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (p.mrp > p.price)
                    TextSpan(
                      text: '  ${Fmt.rupees(p.mrp)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                ]),
              ),
            ),
            Expanded(
              flex: 2,
              child: Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showStockDialog(context, p),
                  child: StockBadge(stock: p.stock),
                ),
              ),
            ),
            SizedBox(
              width: 90,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Switch(value: p.isAvailable, onChanged: (_) => onToggle()),
              ),
            ),
            SizedBox(
              width: 100,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Edit',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => context.go(Routes.adminEditProduct(p.id)),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                    onPressed: onDelete,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCardMobile extends StatelessWidget {
  const _ProductCardMobile({
    required this.product,
    required this.categoryName,
    required this.onToggle,
    required this.onDelete,
  });

  final ProductModel product;
  final String categoryName;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return AdminCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Opacity(opacity: p.isAvailable ? 1 : 0.5, child: ProductThumb(url: p.imageUrl, size: 56)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${p.unit} · $categoryName',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Text(
                      '${Fmt.rupees(p.price)}${p.mrp > p.price ? '  (MRP ${Fmt.rupees(p.mrp)})' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Switch(value: p.isAvailable, onChanged: (_) => onToggle()),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => showStockDialog(context, p),
                child: StockBadge(stock: p.stock),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => context.go(Routes.adminEditProduct(p.id)),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
