import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/features/inventory/domain/inventory_item.dart';
import 'package:smartomni_mobile/features/products/domain/product.dart';

void main() {
  group('Product', () {
    test('minPrice lấy giá thấp nhất trong SKU', () {
      const p = Product(
        id: 1,
        name: 'X',
        skus: [
          Sku(id: 1, skuCode: 'A', basePrice: 200),
          Sku(id: 2, skuCode: 'B', basePrice: 150),
        ],
      );
      expect(p.minPrice, 150);
      expect(const Product(id: 2, name: 'Y').minPrice, isNull);
    });
  });

  group('InventoryItem', () {
    test('tính có thể bán và cảnh báo sắp hết', () {
      const item = InventoryItem(
        skuId: 1,
        skuCode: 'A',
        productName: 'X',
        quantityOnHand: 7,
        reservedQuantity: 3,
      );
      expect(item.available, 4);
      expect(item.isLow, isTrue);
      expect(item.copyWith(quantityOnHand: 3).isOutOfStock, isTrue);
      expect(item.copyWith(quantityOnHand: 50).isLow, isFalse);
    });
  });
}
