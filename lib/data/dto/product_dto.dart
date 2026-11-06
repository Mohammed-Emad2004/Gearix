import '../../core/network/api_exception.dart';
import '../../models/product.dart';

class ProductDto {
  const ProductDto({
    required this.id,
    required this.name,
    required this.price,
    required this.description,
    required this.stockQuantity,
    required this.categoryId,
  });

  final int id;
  final String name;
  final double price;
  final String? description;
  final int stockQuantity;
  final int categoryId;

  factory ProductDto.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const ApiContractException('A product must be a JSON object.');
    }

    final id = _requiredInt(json, 'id', minimum: 1);
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const ApiContractException(
        'Product field "name" must be a non-empty string.',
      );
    }
    final priceValue = json['price'];
    if (priceValue is! num ||
        !priceValue.toDouble().isFinite ||
        priceValue < 0) {
      throw const ApiContractException(
        'Product field "price" must be a non-negative number.',
      );
    }
    final description = json['description'];
    if (description != null && description is! String) {
      throw const ApiContractException(
        'Product field "description" must be a string or null.',
      );
    }

    return ProductDto(
      id: id,
      name: name.trim(),
      price: priceValue.toDouble(),
      description: description as String?,
      stockQuantity: _requiredInt(json, 'stockQuantity', minimum: 0),
      categoryId: _requiredInt(json, 'categoryId', minimum: 1),
    );
  }

  Product toProduct() {
    final category = switch (categoryId) {
      >= 1 && <= 7 => ProductCategory.components,
      8 => ProductCategory.laptops,
      _ => ProductCategory.unclassified,
    };
    final visual = switch (categoryId) {
      1 => ProductVisual.processor,
      2 => ProductVisual.graphicsCard,
      3 => ProductVisual.memory,
      4 => ProductVisual.motherboard,
      5 => ProductVisual.storage,
      6 => ProductVisual.powerSupply,
      7 => ProductVisual.cooling,
      8 => ProductVisual.gamingLaptop,
      _ => ProductVisual.genericHardware,
    };

    return Product(
      id: id.toString(),
      name: name,
      brand: '',
      category: category,
      price: price,
      description: description ?? '',
      visual: visual,
      stockCount: stockQuantity,
      originalPrice: null,
      rating: 0,
      reviewCount: 0,
      featured: false,
      visualVariant: 0,
      specifications: const {},
      searchTags: const [],
      backendCategoryId: categoryId,
    );
  }

  static int _requiredInt(
    Map<String, dynamic> json,
    String field, {
    required int minimum,
  }) {
    final value = json[field];
    if (value is! int || value < minimum) {
      throw ApiContractException(
        'Product field "$field" must be an integer greater than or equal to $minimum.',
      );
    }
    return value;
  }
}
