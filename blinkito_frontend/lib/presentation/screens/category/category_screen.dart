import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/product_provider.dart';
import '../../widgets/category_chip.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/floating_cart_bar.dart';
import '../../widgets/product_card.dart';

/// Blinkit-style category browser: category rail on the left, products on the right.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({super.key, required this.categoryId});
  final int categoryId;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  late int _selectedId = widget.categoryId;
  String _sort = 'relevance';
  List<ProductModel> _products = [];
  bool _loading = true;
  String? _error;

  static const _sorts = {
    'relevance': 'Relevance',
    'price_asc': 'Price: Low to High',
    'price_desc': 'Price: High to Low',
    'discount': 'Discount',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProductProvider>().loadHome();
      _load();
    });
  }

  @override
  void didUpdateWidget(CategoryScreen old) {
    super.didUpdateWidget(old);
    if (old.categoryId != widget.categoryId) {
      _selectedId = widget.categoryId;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<ProductProvider>().fetchCategoryProducts(_selectedId, sort: _sort);
      if (!mounted) return;
      setState(() => _products = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _select(int id) {
    if (id == _selectedId) return;
    _selectedId = id;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductProvider>();
    final category = provider.categoryById(_selectedId);
    final wide = Responsive.isWide(context);

    return CustomerScaffold(
      tab: CustomerTab.categories,
      mobileAppBar: simpleAppBar(context, category?.name ?? 'Categories'),
      body: ResponsiveWrapper(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: wide ? 230 : 86,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(right: BorderSide(color: AppColors.border)),
              ),
              child: ListView(
                padding: const EdgeInsets.only(bottom: kFloatingCartBarSpace),
                children: [
                  for (final c in provider.categories)
                    CategoryRailItem(
                      category: c,
                      compact: !wide,
                      selected: c.id == _selectedId,
                      onTap: () => _select(c.id),
                    ),
                ],
              ),
            ),
            Expanded(child: _buildProducts(category, wide)),
          ],
        ),
      ),
    );
  }

  Widget _buildProducts(CategoryModel? category, bool wide) {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: SectionHeader(
                      title: category?.name ?? 'Products',
                      subtitle: _loading ? 'Loading...' : '${_products.length} items',
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: PopupMenuButton<String>(
                      tooltip: 'Sort',
                      initialValue: _sort,
                      onSelected: (v) {
                        _sort = v;
                        _load();
                      },
                      itemBuilder: (_) => [
                        for (final e in _sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          color: AppColors.surface,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.sort_rounded, size: 18),
                            if (wide) ...[
                              const SizedBox(width: 6),
                              Text(_sorts[_sort]!, style: const TextStyle(fontSize: 13)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            SliverFillRemaining(hasScrollBody: false, child: ErrorRetry(message: _error!, onRetry: _load))
          else if (_loading)
            const SliverPadding(padding: EdgeInsets.all(12), sliver: SliverProductGridSkeleton(count: 6))
          else if (_products.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(icon: Icons.inventory_2_outlined, title: 'No products in this category yet'),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              sliver: SliverProductGrid(products: _products),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: kFloatingCartBarSpace + 16)),
        ],
      ),
    );
  }
}
