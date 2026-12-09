import 'package:dio/dio.dart';

import '../models/cart_item.dart';
import '../models/checkout_estimate.dart';
import 'api_client.dart';

class CheckoutApi {
  CheckoutApi({Dio? dio})
      : _dio = dio ?? ApiClient.create(timeout: const Duration(seconds: 15));

  final Dio _dio;

  /// GET /settings/delivery — public; returns orders_enabled flag.
  /// Throws on network error so Checkout shows an error+retry instead of opening.
  Future<bool> getOrdersEnabled() async {
    final resp = await _dio.get<dynamic>('/settings/delivery');
    return (resp.data as Map<String, dynamic>)['orders_enabled'] as bool? ?? false;
  }

  /// GET /settings/delivery — public; full payload for the delivery info
  /// screen (cities, payment methods, free-delivery threshold, …).
  Future<Map<String, dynamic>> getDeliverySettings() async {
    final resp = await _dio.get<dynamic>('/settings/delivery');
    return resp.data as Map<String, dynamic>;
  }

  /// GET /settings/delivery — what Checkout needs before the first estimate:
  /// whether orders are open and which payment methods exist.
  /// Throws on network error (Checkout shows an error + retry).
  Future<CheckoutSettings> getCheckoutSettings() async {
    final resp = await _dio.get<dynamic>('/settings/delivery');
    return CheckoutSettings.fromJson(resp.data as Map<String, dynamic>);
  }

  /// GET /checkout/cities — public; returns serviced cities for city picker.
  Future<List<BranchCity>> getCities() async {
    final resp = await _dio.get<dynamic>('/checkout/cities');
    return (resp.data as List<dynamic>)
        .map((e) => BranchCity.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // POST /checkout — creates the order.
  // Throws [PendingOrderException] on 409 (active pending order exists).
  // Throws [PriceChangedException] on 422 price_changed (server total differs from confirmed).
  // Throws [DioException] for 400 (stock/product errors), 401, network errors.
  Future<PlaceOrderResult> placeOrder({
    required String token,
    required List<CartItem> items,
    String? address,
    String? idempotencyKey,
    int? confirmedTotal,
    int bonusUsed = 0,
    String? promoCode,
    String? paymentMethod,
  }) async {
    final body = <String, dynamic>{
      'items': items
          .map((e) => {
                'product_id': e.product.id,
                'name': e.product.title,
                'qty': e.quantity,
                'price': e.product.price.round(),
              })
          .toList(),
      if (address != null && address.isNotEmpty) 'address': address,
      // `kaspi` | `freedompay` — see waiting-backend-endpoints/order-payment.md.
      if (paymentMethod != null && paymentMethod.isNotEmpty)
        'payment_method': paymentMethod,
      // ignore: use_null_aware_elements
      if (confirmedTotal != null) 'confirmed_total': confirmedTotal,
      if (bonusUsed > 0) 'bonus_used': bonusUsed,
      if (promoCode != null && promoCode.isNotEmpty) 'promo_code': promoCode,
      // Django reads the key from the body; the header is kept for FastAPI.
      // ignore: use_null_aware_elements
      if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
    };

    final headers = <String, dynamic>{'Authorization': 'Bearer $token'};
    if (idempotencyKey != null) headers['Idempotency-Key'] = idempotencyKey;

    try {
      final resp = await _dio.post<dynamic>(
        '/checkout',
        data: body,
        options: Options(headers: headers),
      );
      final result =
          PlaceOrderResult.fromJson(resp.data as Map<String, dynamic>);
      // 201 — a new order. 200 is either a replay of this same request
      // (idempotency key) or, on Django, the customer's earlier unpaid order
      // returned instead of creating a new one. The lines tell them apart.
      if (resp.statusCode == 200 && !_sameLines(result.items, items)) {
        throw PendingOrderException(
          orderNumber: result.orderNumber,
          total: result.total,
          order: result,
        );
      }
      return result;
    } on DioException catch (e) {
      final data = e.response?.data;
      final detail = data is Map ? data['detail'] : null;
      if (e.response?.statusCode == 409) {
        if (detail is Map<String, dynamic> &&
            detail['code'] == 'pending_order_exists') {
          throw PendingOrderException(
            orderNumber: detail['order_number'] as String? ?? '',
            total: (detail['total'] as num?)?.toInt() ?? 0,
          );
        }
        // Django: {"detail": "pending_order_exists"} — no number/total.
        if (detail == 'pending_order_exists') {
          throw const PendingOrderException(orderNumber: '', total: 0);
        }
      }
      if (e.response?.statusCode == 422) {
        if (detail is Map<String, dynamic> &&
            detail['code'] == 'price_changed') {
          throw PriceChangedException(
            newEstimate: CheckoutEstimate.fromJson(detail),
            confirmedTotal: (detail['confirmed_total'] as num?)?.toInt() ?? 0,
          );
        }
        // Django: {"detail": "price_changed", "server_total": N} — no
        // estimate inside; the screen asks for a fresh one.
        if (detail == 'price_changed') {
          throw PriceChangedException(
            newEstimate: null,
            confirmedTotal: confirmedTotal ?? 0,
          );
        }
      }
      rethrow;
    }
  }

  /// GET /my-orders/{orderId} — returns current order status string.
  Future<String> getOrderStatus({
    required String token,
    required String orderId,
  }) async {
    final resp = await _dio.get<dynamic>(
      '/my-orders/$orderId',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = resp.data as Map<String, dynamic>;
    return data['status'] as String? ?? '';
  }

  static bool _sameLines(List<(String, int)> got, List<CartItem> sent) {
    if (got.isEmpty) return true; // nothing to compare — trust the server
    final a = {for (final (id, q) in got) id: q};
    final b = {for (final c in sent) c.product.id: c.quantity};
    return a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
  }

  /// DELETE /checkout/pending — cancels the customer's unpaid order so a new
  /// one can be placed. Returns whether an order was cancelled.
  Future<bool> cancelPendingOrder({required String token}) async {
    final resp = await _dio.delete<dynamic>(
      '/checkout/pending',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = resp.data;
    return data is Map && data['cancelled'] == true;
  }

  /// POST /payment/init — creates a FreedomPay hosted payment page.
  /// Returns the redirect URL for the hosted payment page.
  Future<String> paymentInit({
    required String token,
    required String orderId,
  }) async {
    final resp = await _dio.post<dynamic>(
      '/payment/init',
      data: {'order_id': orderId},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = resp.data as Map<String, dynamic>;
    return data['payment_url'] as String;
  }

  Future<CheckoutEstimate> estimate({
    required String token,
    required List<CartItem> items,
    String? address,
    int bonusUsed = 0,
    String? promoCode,
  }) async {
    final body = <String, dynamic>{
      'items': items
          .map((e) => {
                'product_id': e.product.id,
                'name': e.product.title,
                'qty': e.quantity,
                'price': e.product.price.round(),
              })
          .toList(),
      if (address != null && address.isNotEmpty) 'address': address,
      if (bonusUsed > 0) 'bonus_used': bonusUsed,
      if (promoCode != null && promoCode.isNotEmpty) 'promo_code': promoCode,
    };

    final resp = await _dio.post<dynamic>(
      '/checkout/estimate',
      data: body,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    return CheckoutEstimate.fromJson(resp.data as Map<String, dynamic>);
  }
}
