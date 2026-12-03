import 'package:blinkito/core/utils/formatters.dart';
import 'package:blinkito/data/models/product_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rupee formatting', () {
    expect(Fmt.rupees(42), '₹42');
    expect(Fmt.rupees(42.5), '₹42.50');
  });

  test('product parses backend JSON', () {
    final p = ProductModel.fromJson({
      'id': 1, 'name': 'Banana', 'category_id': 1, 'price': 42, 'mrp': 52.0,
      'unit': '6 pcs', 'stock': 80, 'discount_percent': 19, 'in_stock': true,
    });
    expect(p.price, 42.0);
    expect(p.hasDiscount, isTrue);
    expect(p.discountPercent, 19);
  });
}
