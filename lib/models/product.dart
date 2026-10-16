enum ProductCategory {
  laptops('Laptops'),
  desktops('Desktop PCs'),
  components('Components'),
  accessories('Accessories');

  const ProductCategory(this.label);

  final String label;
}

enum ProductVisual {
  gamingLaptop,
  slimLaptop,
  desktopTower,
  graphicsCard,
  processor,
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

  bool get isInStock => stockCount > 0;

  int get discountPercent {
    final previousPrice = originalPrice;
    if (previousPrice == null || previousPrice <= price) return 0;
    return ((previousPrice - price) / previousPrice * 100).round();
  }

  String get searchableText => [
    name,
    brand,
    category.label,
    ...specifications.values,
    ...searchTags,
  ].join(' ').toLowerCase();
}
