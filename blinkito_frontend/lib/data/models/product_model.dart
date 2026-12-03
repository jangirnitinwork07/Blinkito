import 'json_utils.dart';

class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.name,
    required this.slug,
    this.imageUrl,
    this.sortOrder = 0,
    this.isActive = true,
    this.productCount,
  });

  final int id;
  final String name;
  final String slug;
  final String? imageUrl;
  final int sortOrder;
  final bool isActive;
  final int? productCount;

  factory CategoryModel.fromJson(Map<String, dynamic> j) => CategoryModel(
        id: toInt(j['id']),
        name: j['name'] as String? ?? '',
        slug: j['slug'] as String? ?? '',
        imageUrl: j['image_url'] as String?,
        sortOrder: toInt(j['sort_order']),
        isActive: j['is_active'] as bool? ?? true,
        productCount: j['product_count'] == null ? null : toInt(j['product_count']),
      );

  /// Body for POST/PUT /admin/categories
  Map<String, dynamic> toRequest() => {
        'name': name,
        'image_url': imageUrl,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
}

class ProductModel {
  const ProductModel({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.price,
    required this.mrp,
    required this.unit,
    required this.stock,
    this.description,
    this.highlights = const [],
    this.imageUrl,
    this.isAvailable = true,
    this.etaMinutes = 10,
    this.categoryName,
    this.discountPercent = 0,
    this.inStock = true,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String name;
  final String? description;
  final List<String> highlights;
  final int categoryId;
  final String? categoryName;
  final double price;
  final double mrp;
  final String unit;
  final int stock;
  final String? imageUrl;
  final bool isAvailable;
  final int etaMinutes;
  final int discountPercent;
  final bool inStock;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get hasDiscount => mrp > price;
  double get savings => hasDiscount ? mrp - price : 0;

  factory ProductModel.fromJson(Map<String, dynamic> j) => ProductModel(
        id: toInt(j['id']),
        name: j['name'] as String? ?? '',
        description: j['description'] as String?,
        highlights: (j['highlights'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        categoryId: toInt(j['category_id']),
        categoryName: j['category_name'] as String?,
        price: toDouble(j['price']),
        mrp: toDouble(j['mrp']),
        unit: j['unit'] as String? ?? '',
        stock: toInt(j['stock']),
        imageUrl: j['image_url'] as String?,
        isAvailable: j['is_available'] as bool? ?? true,
        etaMinutes: toInt(j['eta_minutes'], 10),
        discountPercent: toInt(j['discount_percent']),
        inStock: j['in_stock'] as bool? ?? (toInt(j['stock']) > 0),
        createdAt: toDate(j['created_at']),
        updatedAt: toDate(j['updated_at']),
      );

  /// Body for POST/PUT /admin/products
  Map<String, dynamic> toRequest() => {
        'name': name,
        'description': description,
        'highlights': highlights,
        'category_id': categoryId,
        'price': price,
        'mrp': mrp,
        'unit': unit,
        'stock': stock,
        'image_url': imageUrl,
        'is_available': isAvailable,
        'eta_minutes': etaMinutes,
      };

  ProductModel copyWith({
    String? name,
    String? description,
    List<String>? highlights,
    int? categoryId,
    double? price,
    double? mrp,
    String? unit,
    int? stock,
    String? imageUrl,
    bool? isAvailable,
    int? etaMinutes,
  }) {
    final newPrice = price ?? this.price;
    final newMrp = mrp ?? this.mrp;
    final newStock = stock ?? this.stock;
    final newAvailable = isAvailable ?? this.isAvailable;
    return ProductModel(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      highlights: highlights ?? this.highlights,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName,
      price: newPrice,
      mrp: newMrp,
      unit: unit ?? this.unit,
      stock: newStock,
      imageUrl: imageUrl ?? this.imageUrl,
      isAvailable: newAvailable,
      etaMinutes: etaMinutes ?? this.etaMinutes,
      discountPercent: newMrp > newPrice ? ((newMrp - newPrice) * 100 / newMrp).round() : 0,
      inStock: newAvailable && newStock > 0,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) => other is ProductModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class ProductPage {
  const ProductPage({required this.items, required this.total, required this.skip, required this.limit});

  final List<ProductModel> items;
  final int total;
  final int skip;
  final int limit;

  bool get hasMore => skip + items.length < total;

  factory ProductPage.fromJson(Map<String, dynamic> j) => ProductPage(
        items: toList(j['items'], ProductModel.fromJson),
        total: toInt(j['total']),
        skip: toInt(j['skip']),
        limit: toInt(j['limit'], 50),
      );
}

class BannerModel {
  const BannerModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.bgColor,
    this.imageUrl,
    this.categoryId,
  });

  final int id;
  final String title;
  final String subtitle;
  final String cta;
  final String bgColor; // "#EDE9FE"
  final String? imageUrl;
  final int? categoryId;

  /// Parses "#RRGGBB" into an ARGB int usable with Color(...).
  int get bgColorValue {
    final hex = bgColor.replaceFirst('#', '');
    return int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16) ?? 0xFFEDE9FE;
  }

  factory BannerModel.fromJson(Map<String, dynamic> j) => BannerModel(
        id: toInt(j['id']),
        title: j['title'] as String? ?? '',
        subtitle: j['subtitle'] as String? ?? '',
        cta: j['cta'] as String? ?? 'Shop now',
        bgColor: j['bg_color'] as String? ?? '#EDE9FE',
        imageUrl: j['image_url'] as String?,
        categoryId: j['category_id'] == null ? null : toInt(j['category_id']),
      );
}
