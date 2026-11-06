import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../models/product.dart';
import '../dto/product_dto.dart';

abstract interface class ProductRepository {
  Future<List<Product>> getProducts();

  Future<Product> getProductById(int id);
}

class ApiProductRepository implements ProductRepository {
  ApiProductRepository(this._apiClient);

  final ApiClient _apiClient;
  final Map<int, Future<Product>> _inFlightDetails = {};

  @override
  Future<List<Product>> getProducts() async {
    final response = await _apiClient.getJson('/api/Product');
    if (response is! List<Object?>) {
      throw const ApiContractException(
        'The product endpoint must return a JSON array.',
      );
    }
    return response
        .map((item) => ProductDto.fromJson(item).toProduct())
        .toList(growable: false);
  }

  @override
  Future<Product> getProductById(int id) {
    if (id <= 0) {
      throw const ApiContractException(
        'A product detail ID must be a positive integer.',
      );
    }
    final existing = _inFlightDetails[id];
    if (existing != null) return existing;

    final request = _fetchProductById(id);
    _inFlightDetails[id] = request;
    return request.whenComplete(() => _inFlightDetails.remove(id));
  }

  Future<Product> _fetchProductById(int id) async {
    final response = await _apiClient.getJson('/api/Product/$id');
    final dto = ProductDto.fromJson(response);
    if (dto.id != id) {
      throw ApiContractException(
        'Product detail response ID ${dto.id} did not match requested ID $id.',
      );
    }
    return dto.toProduct();
  }
}
