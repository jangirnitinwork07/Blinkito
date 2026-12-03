import 'json_utils.dart';
import 'product_model.dart';

/// A cart line. Keeps a product snapshot so the cart renders instantly (and offline);
/// real prices always come back from POST /orders/quote.
class CartItemModel {
  CartItemModel({
    required this.productId,
    required this.name,
    required this.unit,
    required this.price,
    required this.mrp,
    required this.stock,
    required this.quantity,
    this.imageUrl,
  });

  final int productId;
  String name;
  String unit;
  double price;
  double mrp;
  int stock;
  String? imageUrl;
  int quantity;

  double get lineTotal => price * quantity;
  double get lineMrp => mrp * quantity;

  factory CartItemModel.fromProduct(ProductModel p, {int quantity = 1}) => CartItemModel(
        productId: p.id,
        name: p.name,
        unit: p.unit,
        price: p.price,
        mrp: p.mrp,
        stock: p.stock,
        imageUrl: p.imageUrl,
        quantity: quantity,
      );

  /// Refreshes the snapshot when we see newer product data.
  void updateFrom(ProductModel p) {
    name = p.name;
    unit = p.unit;
    price = p.price;
    mrp = p.mrp;
    stock = p.stock;
    imageUrl = p.imageUrl;
  }

  factory CartItemModel.fromJson(Map<String, dynamic> j) => CartItemModel(
        productId: toInt(j['product_id']),
        name: j['name'] as String? ?? '',
        unit: j['unit'] as String? ?? '',
        price: toDouble(j['price']),
        mrp: toDouble(j['mrp']),
        stock: toInt(j['stock'], 99),
        imageUrl: j['image_url'] as String?,
        quantity: toInt(j['quantity'], 1),
      );

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'name': name,
        'unit': unit,
        'price': price,
        'mrp': mrp,
        'stock': stock,
        'image_url': imageUrl,
        'quantity': quantity,
      };

  /// What the backend needs: only id + quantity.
  Map<String, dynamic> toRequest() => {'product_id': productId, 'quantity': quantity};
}
