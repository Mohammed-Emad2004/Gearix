import '../core/network/api_exception.dart';

enum Fulfillment {
  pendingPayment('PendingPayment'),
  confirmed('Confirmed'),
  processing('Processing'),
  shipped('Shipped'),
  delivered('Delivered'),
  cancelled('Cancelled'),
  expired('Expired');

  const Fulfillment(this.code);
  final String code;
  bool get active => switch (this) {
    pendingPayment || confirmed || processing || shipped => true,
    delivered || cancelled || expired => false,
  };
}

enum OrderPayment {
  unpaid('Unpaid'),
  partiallyPaid('PartiallyPaid'),
  paid('Paid'),
  partiallyRefunded('PartiallyRefunded'),
  refunded('Refunded'),
  requiresReview('RequiresReview');

  const OrderPayment(this.code);
  final String code;
}

const _invalid = ApiContractException('Invalid order history response.');
typedef _Json = Map<String, dynamic>;

_Json _object(Object? value) => value is _Json ? value : throw _invalid;
T _field<T>(_Json o, String key) => o[key] is T ? o[key] as T : throw _invalid;
int _positive(_Json o, String key) {
  final value = _field<int>(o, key);
  return value > 0 ? value : throw _invalid;
}

num _money(_Json o, String key) {
  final value = _field<num>(o, key);
  return value.isFinite && value >= 0 ? value : throw _invalid;
}

num? _optionalMoney(_Json o, String key) =>
    o[key] == null ? null : _money(o, key);
DateTime _utc(_Json o, String key) {
  final date = DateTime.tryParse(_field<String>(o, key));
  return date != null && date.isUtc ? date : throw _invalid;
}

class OrderItemModel {
  OrderItemModel._(_Json o)
    : productId = _positive(o, 'productId'),
      productName = _field<String>(o, 'productName'),
      quantity = _positive(o, 'quantity'),
      availableQuantity = _field<int?>(o, 'availableQuantity'),
      unitPrice = _money(o, 'unitPrice'),
      lineTotal = _money(o, 'lineTotal');
  final int productId, quantity;
  final String productName;
  final int? availableQuantity;
  final num unitPrice, lineTotal;
}

class OrderSummary {
  OrderSummary._(_Json o)
    : id = _positive(o, 'orderId'),
      createdAtUtc = _utc(o, 'createdAtUtc'),
      status = Fulfillment.values.firstWhere(
        (v) => v.code == o['status'],
        orElse: () => throw _invalid,
      ),
      paymentStatus = o['paymentStatus'] == null
          ? null
          : OrderPayment.values.firstWhere(
              (v) => v.code == o['paymentStatus'],
              orElse: () => throw _invalid,
            ),
      paymentMode = o['paymentMode'] is String
          ? o['paymentMode'] as String
          : null,
      currency = _field<String?>(o, 'currency'),
      subtotal = _optionalMoney(o, 'subtotal'),
      discount = _optionalMoney(o, 'discount'),
      shipping = _optionalMoney(o, 'shipping'),
      tax = _optionalMoney(o, 'tax'),
      total = _money(o, 'total'),
      confirmedPaidAmount = _optionalMoney(o, 'confirmedPaidAmount'),
      remainingAmount = _optionalMoney(o, 'remainingAmount'),
      reservationExpiresAtUtc = o['reservationExpiresAtUtc'] == null
          ? null
          : _utc(o, 'reservationExpiresAtUtc'),
      customerName = _field<String>(o, 'customerName'),
      customerEmail = _field<String>(o, 'customerEmail'),
      customerPhone = _field<String>(o, 'customerPhone'),
      shippingStreet = _field<String>(o, 'shippingStreet'),
      shippingBuilding = _field<String?>(o, 'shippingBuilding'),
      shippingCity = _field<String>(o, 'shippingCity'),
      shippingGovernorate = _field<String>(o, 'shippingGovernorate'),
      items = List.unmodifiable(
        _field<List>(o, 'items').map((line) => OrderItemModel._(_object(line))),
      ) {
    if (currency != null && !RegExp(r'^[A-Za-z]{3}$').hasMatch(currency!)) {
      throw _invalid;
    }
  }
  final int id;
  final DateTime createdAtUtc;
  final Fulfillment status;
  final OrderPayment? paymentStatus;
  final String? paymentMode;
  final String? currency;
  final num? subtotal,
      discount,
      shipping,
      tax,
      confirmedPaidAmount,
      remainingAmount;
  final num total;
  final DateTime? reservationExpiresAtUtc;
  final String customerName,
      customerEmail,
      customerPhone,
      shippingStreet,
      shippingCity,
      shippingGovernorate;
  final String? shippingBuilding;
  final List<OrderItemModel> items;
  String get orderNumber => '#$id';
  int get quantity => items.fold(0, (sum, item) => sum + item.quantity);
  String get address => [
    shippingStreet,
    ?shippingBuilding,
    shippingCity,
    shippingGovernorate,
  ].where((s) => s.trim().isNotEmpty).join(', ');
}

class OrdersPage {
  factory OrdersPage.fromJson(Object? data) => OrdersPage._(_object(data));
  OrdersPage._(_Json o)
    : page = _positive(o, 'page'),
      pageSize = _positive(o, 'pageSize'),
      totalCount = _field<int>(o, 'totalCount'),
      items = List.unmodifiable(
        _field<List>(o, 'items').map((item) => OrderSummary._(_object(item))),
      ) {
    final remaining = totalCount - (page - 1) * pageSize;
    if (remaining < 0 || items.length != remaining.clamp(0, pageSize)) {
      throw _invalid;
    }
  }
  final int page, pageSize, totalCount;
  final List<OrderSummary> items;
}
