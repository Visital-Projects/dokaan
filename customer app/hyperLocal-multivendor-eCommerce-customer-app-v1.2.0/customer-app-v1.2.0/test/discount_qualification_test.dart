import 'package:flutter_test/flutter_test.dart';
import 'package:hyper_local/screens/product_detail_page/model/product_detail_model.dart';
import 'package:hyper_local/screens/product_listing_page/bloc/product_listing/product_listing_bloc.dart';

void main() {
  group('Discount Qualification and Sorting Tests', () {
    late ProductListingBloc bloc;

    setUp(() {
      bloc = ProductListingBloc();
    });

    tearDown(() {
      bloc.close();
    });

    test('Single-variant product with 50% discount qualifies', () {
      final product = ProductData(
        id: 1,
        title: 'Single Variant 50% Off',
        variants: [
          ProductVariants(
            id: 101,
            title: '1L',
            isDefault: true,
            price: 200.0,
            specialPrice: 100.0,
          ),
        ],
      );

      expect(bloc.qualifiesForFiftyPercent(product), isTrue);
    });

    test(
        'Multi-variant product where default variant has 0% but second variant has 50% qualifies',
        () {
      // Models Real Alphonso Mango 1ltr (ID 8739) or Real Masala Mixed Fruit (ID 8738)
      final product = ProductData(
        id: 8739,
        title: 'Real Alphonso Mango Juice',
        variants: [
          ProductVariants(
            id: 87391,
            title: '200ml',
            isDefault: true,
            price: 40.0,
            specialPrice: 40.0, // 0% discount
          ),
          ProductVariants(
            id: 87392,
            title: '1Ltr',
            isDefault: false,
            price: 200.0,
            specialPrice: 100.0, // 50% discount
          ),
        ],
      );

      expect(bloc.qualifiesForFiftyPercent(product), isTrue);
    });

    test('Product with boundary 49.9% discount qualifies', () {
      final product = ProductData(
        id: 2,
        title: 'Boundary Item',
        variants: [
          ProductVariants(
            id: 102,
            title: 'Std',
            isDefault: true,
            price: 1000.0,
            specialPrice: 501.0, // (1000 - 501) / 1000 = 49.9%
          ),
        ],
      );

      expect(bloc.qualifiesForFiftyPercent(product), isTrue);
    });

    test('Product with 40% discount does not qualify', () {
      final product = ProductData(
        id: 3,
        title: '40% Off Item',
        variants: [
          ProductVariants(
            id: 103,
            title: 'Std',
            isDefault: true,
            price: 100.0,
            specialPrice: 60.0, // 40% discount
          ),
        ],
      );

      expect(bloc.qualifiesForFiftyPercent(product), isFalse);
    });

    test(
        'Default sort prioritizes highest discount first then featured items',
        () {
      final p1 = ProductData(
        id: 1,
        title: '50% Non-Featured',
        featured: '0',
        variants: [
          ProductVariants(
              id: 11, price: 100.0, specialPrice: 50.0, isDefault: true),
        ],
      );
      final p2 = ProductData(
        id: 2,
        title: '60% Non-Featured',
        featured: '0',
        variants: [
          ProductVariants(
              id: 12, price: 100.0, specialPrice: 40.0, isDefault: true),
        ],
      );
      final p3 = ProductData(
        id: 3,
        title: '50% Featured',
        featured: '1',
        variants: [
          ProductVariants(
              id: 13, price: 100.0, specialPrice: 50.0, isDefault: true),
        ],
      );

      final sorted = bloc.sortProducts([p1, p2, p3], 'default');
      // Order should be: p2 (60%), then p3 (50% featured), then p1 (50% non-featured)
      expect(sorted.map((p) => p.id).toList(), equals([2, 3, 1]));
    });

    test('Price asc and desc sorts use qualifying variant price', () {
      final cheap = ProductData(
        id: 1,
        title: 'Cheap Juice',
        variants: [
          ProductVariants(
              id: 11, price: 150.0, specialPrice: 75.0, isDefault: true),
        ],
      );
      final expensive = ProductData(
        id: 2,
        title: 'Expensive Juice',
        variants: [
          ProductVariants(
              id: 12, price: 300.0, specialPrice: 150.0, isDefault: true),
        ],
      );

      final sortedAsc = bloc.sortProducts([expensive, cheap], 'price_asc');
      expect(sortedAsc.first.id, equals(1));
      expect(sortedAsc.last.id, equals(2));

      final sortedDesc = bloc.sortProducts([cheap, expensive], 'price_desc');
      expect(sortedDesc.first.id, equals(2));
      expect(sortedDesc.last.id, equals(1));
    });
  });
}
