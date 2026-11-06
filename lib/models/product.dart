enum ProductCategory {
  laptops('Laptops'),
  desktops('Desktop PCs'),
  components('Components'),
  accessories('Accessories'),
  unclassified('Unclassified');

  const ProductCategory(this.label);

  final String label;
}

/// Categories exposed by the catalog UI. `unclassified` remains available as
/// a model fallback but is intentionally not presented as a selectable facet.
const catalogCategories = <ProductCategory>[
  ProductCategory.laptops,
  ProductCategory.desktops,
  ProductCategory.components,
  ProductCategory.accessories,
];

enum ProductVisual {
  gamingLaptop,
  slimLaptop,
  desktopTower,
  graphicsCard,
  processor,
  memory,
  storage,
  motherboard,
  powerSupply,
  cooling,
  genericHardware,
  keyboard,
  mouse,
  headset,
}

enum ProductSort {
  featured('Featured'),
  priceLowToHigh('Price: low to high'),
  priceHighToLow('Price: high to low'),
  rating('Top rated');

  const ProductSort(this.label);

  final String label;
}

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.brand,
    required this.category,
    required this.price,
    required this.description,
    required this.visual,
    this.originalPrice,
    this.rating = 0,
    this.reviewCount = 0,
    this.stockCount = 0,
    this.featured = false,
    this.visualVariant = 0,
    this.specifications = const {},
    this.searchTags = const [],
    this.backendCategoryId,
  });

  final String id;
  final String name;
  final String brand;
  final ProductCategory category;
  final double price;
  final double? originalPrice;
  final double rating;
  final int reviewCount;
  final int stockCount;
  final bool featured;
  final String description;
  final ProductVisual visual;
  final int visualVariant;
  final Map<String, String> specifications;
  final List<String> searchTags;

  /// Numeric ASP.NET category, retained for accurate hardware classification.
  final int? backendCategoryId;

  bool get isInStock => stockCount > 0;

  int get discountPercent {
    final previousPrice = originalPrice;
    if (previousPrice == null || previousPrice <= price) return 0;
    return ((previousPrice - price) / previousPrice * 100).round();
  }

  String get searchableText => [
    name,
    brand,
    description,
    category.label,
    ...specifications.values,
    ...searchTags,
  ].join(' ').toLowerCase();
}
