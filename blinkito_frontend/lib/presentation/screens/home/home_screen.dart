import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/product_provider.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/category_chip.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/floating_cart_bar.dart';
import '../../widgets/product_card.dart';

/// Horizontal padding that keeps slivers inside the max content width on web.
EdgeInsets contentPadding(BuildContext context, {double vertical = 0}) {
  final w = Responsive.width(context);
  final base = Responsive.value<double>(context, mobile: 12, tablet: 20, desktop: 24);
  final side = math.max(base, (w - Responsive.maxContentWidth) / 2 + base);
  return EdgeInsets.symmetric(horizontal: side, vertical: vertical);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<ProductProvider>().loadHome());
  }

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.isWide(context);
    final products = context.watch<ProductProvider>();
    final pad = contentPadding(context);

    final slivers = <Widget>[
      if (!wide) const _MobileHeader(),
      if (products.isSearchActive)
        ..._searchSlivers(products, pad)
      else
        ..._homeSlivers(context, products, pad, wide),
      const SliverToBoxAdapter(child: SizedBox(height: kFloatingCartBarSpace + 16)),
    ];

    return CustomerScaffold(
      tab: CustomerTab.home,
      webSearch: const HomeSearchField(),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: products.refresh,
        child: CustomScrollView(slivers: slivers),
      ),
    );
  }

  List<Widget> _searchSlivers(ProductProvider p, EdgeInsets pad) {
    final results = p.searchResults;
    return [
      SliverPadding(
        padding: pad,
        sliver: SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Results for "${p.query.trim()}"',
            subtitle: p.isSearching ? 'Searching...' : '${results.length} items found',
          ),
        ),
      ),
      if (results.isEmpty && p.isSearching)
        SliverPadding(padding: pad, sliver: const SliverProductGridSkeleton(count: 6))
      else if (results.isEmpty)
        const SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No products found',
            message: 'Try searching for milk, bread, chips or atta',
          ),
        )
      else
        SliverPadding(padding: pad, sliver: SliverProductGrid(products: results)),
    ];
  }

  List<Widget> _homeSlivers(BuildContext context, ProductProvider p, EdgeInsets pad, bool wide) {
    if (p.error != null && !p.hasHomeData) {
      return [SliverFillRemaining(hasScrollBody: false, child: ErrorRetry(message: p.error!, onRetry: p.refresh))];
    }
    if (p.isHomeLoading && !p.hasHomeData) {
      return [
        SliverPadding(
          padding: pad.copyWith(top: 12, bottom: 12),
          sliver: const SliverToBoxAdapter(child: ShimmerBox(height: 150, radius: AppRadius.lg)),
        ),
        SliverPadding(padding: pad, sliver: const SliverProductGridSkeleton()),
      ];
    }

    return [
      if (p.banners.isNotEmpty)
        SliverPadding(
          padding: pad.copyWith(top: 12),
          sliver: SliverToBoxAdapter(child: BannerCarousel(banners: p.banners)),
        ),
      SliverPadding(
        padding: pad,
        sliver: const SliverToBoxAdapter(
          child: SectionHeader(title: 'Shop by category', subtitle: 'Everything you need, in minutes'),
        ),
      ),
      SliverPadding(
        padding: pad,
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: wide ? 140 : 96,
            childAspectRatio: 0.68,
            crossAxisSpacing: 10,
            mainAxisSpacing: 8,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final c = p.categories[i];
              return CategoryTile(category: c, onTap: () => context.push(Routes.category(c.id)));
            },
            childCount: p.categories.length,
          ),
        ),
      ),
      SliverPadding(
        padding: pad,
        sliver: SliverToBoxAdapter(
          child: SectionHeader(
            title: p.selectedCategory?.name ?? 'Fresh picks for you',
            subtitle: '${p.products.length} items · delivered in 10 minutes',
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 40,
          child: ListView(
            padding: pad,
            scrollDirection: Axis.horizontal,
            children: [
              CategoryChip(
                label: 'All',
                selected: p.selectedCategoryId == null,
                onTap: () => p.selectCategory(null),
              ),
              for (final c in p.categories)
                CategoryChip(
                  label: c.name,
                  selected: p.selectedCategoryId == c.id,
                  onTap: () => p.selectCategory(c.id),
                ),
            ],
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
      if (p.isProductsLoading)
        SliverPadding(padding: pad, sliver: const SliverProductGridSkeleton(count: 6))
      else if (p.products.isEmpty)
        const SliverToBoxAdapter(
          child: EmptyState(icon: Icons.inventory_2_outlined, title: 'Nothing here yet'),
        )
      else
        SliverPadding(padding: pad, sliver: SliverProductGrid(products: p.products)),
    ];
  }
}

/// Sticky mobile header: delivery location, profile avatar and search bar.
class _MobileHeader extends StatelessWidget {
  const _MobileHeader();

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      toolbarHeight: 70,
      backgroundColor: AppColors.lilac,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: Container(decoration: const BoxDecoration(gradient: AppColors.softGradient)),
      titleSpacing: 16,
      title: const LocationSelector(),
      actions: const [ProfileAvatarButton(), SizedBox(width: 16)],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: HomeSearchField(),
        ),
      ),
    );
  }
}

/// Live search bar (instant local filtering + server search).
class HomeSearchField extends StatefulWidget {
  const HomeSearchField({super.key});

  @override
  State<HomeSearchField> createState() => _HomeSearchFieldState();
}

class _HomeSearchFieldState extends State<HomeSearchField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: context.read<ProductProvider>().query);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // keep the field in sync if the query is cleared elsewhere
    final query = context.select<ProductProvider, String>((p) => p.query);
    if (query.isEmpty && _controller.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.read<ProductProvider>().query.isEmpty) _controller.clear();
      });
    }

    return SizedBox(
      height: 48,
      child: TextField(
        controller: _controller,
        onChanged: (v) => context.read<ProductProvider>().search(v),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search "milk", "chips", "atta"...',
          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
          suffixIcon: query.isEmpty
              ? const Icon(Icons.mic_none_rounded, color: AppColors.textSecondary)
              : IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _controller.clear();
                    context.read<ProductProvider>().clearSearch();
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
        ),
      ),
    );
  }
}

/// Auto-scrolling banner carousel (phones) / row of banners (wide screens).
class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key, required this.banners});
  final List<BannerModel> banners;

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final _controller = PageController(viewportFraction: 0.92);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_controller.hasClients || widget.banners.length < 2) return;
      final next = (_page + 1) % widget.banners.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Responsive.isWide(context)) {
      return SizedBox(
        height: 180,
        child: Row(
          children: [
            for (var i = 0; i < widget.banners.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: _BannerCard(banner: widget.banners[i])),
            ],
          ],
        ),
      );
    }
    return Column(
      children: [
        SizedBox(
          height: 150,
          child: PageView.builder(
            controller: _controller,
            padEnds: false,
            itemCount: widget.banners.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _BannerCard(banner: widget.banners[i]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.banners.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _page ? AppColors.primary : AppColors.lilacDark,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.banner});
  final BannerModel banner;

  void _onTap(BuildContext context) {
    if (banner.categoryId != null) {
      context.push(Routes.category(banner.categoryId!));
    } else {
      showSnack(context, 'Apply code BLINKITO50 in your cart to save ₹50');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Color(banner.bgColorValue),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onTap(context),
        child: Row(
          children: [
            Expanded(
              flex: 6,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      banner.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.action, height: 1.15),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      banner.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.action,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        banner.cta,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 4,
              child: AppNetworkImage(url: banner.imageUrl, height: double.infinity, fit: BoxFit.cover),
            ),
          ],
        ),
      ),
    );
  }
}
