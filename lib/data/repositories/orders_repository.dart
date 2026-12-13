import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../models/order_summary.dart';

class OrdersRepository {
  const OrdersRepository(this._api);
  final ApiClient _api;

  Future<OrdersPage> getPage({int page = 1, int pageSize = 20}) async {
    final data = await _api.getJson(
      '/api/orders?page=$page&pageSize=$pageSize',
      authenticated: true,
    );
    final result = OrdersPage.fromJson(data);
    if (result.page != page || result.pageSize != pageSize) {
      throw const ApiContractException('Unexpected order page.');
    }
    return result;
  }

  // The API has no status aggregates. Publish only a complete history so all
  // filters and counts refer to the same set of orders.
  Future<List<OrderSummary>> loadAll({
    required bool Function() currentSession,
  }) async {
    final orders = <OrderSummary>[];
    final ids = <int>{};
    int? total;
    for (var page = 1; ; page++) {
      if (!currentSession()) {
        throw const ApiContractException('Session changed.');
      }
      final result = await getPage(page: page);
      total ??= result.totalCount;
      if (!currentSession() ||
          total != result.totalCount ||
          result.items.any((o) => !ids.add(o.id))) {
        throw const ApiContractException(
          'Order history changed. Refresh to retry.',
        );
      }
      orders.addAll(result.items);
      if (orders.length == total) return List.unmodifiable(orders);
    }
  }
}
