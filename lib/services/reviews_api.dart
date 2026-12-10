import 'package:dio/dio.dart';

import 'api_client.dart';

/// Whether this customer may review a product — decided by the server:
/// only someone whose order with this product was delivered.
enum ReviewEligibility {
  /// Delivered order with the product, no review yet → the form.
  allowed,

  /// Never ordered it.
  notPurchased,

  /// Ordered, not delivered yet.
  notDelivered,

  /// One review per product per customer.
  alreadyReviewed,

  /// Unknown (offline, older server) — no form: only buyers may review.
  unknown;

  static ReviewEligibility fromJson(Map<String, dynamic> j) {
    if (j['can_review'] == true) return allowed;
    return switch (j['reason']) {
      'not_purchased' => notPurchased,
      'not_delivered' => notDelivered,
      'already_reviewed' => alreadyReviewed,
      _ => unknown,
    };
  }
}

/// The server refused a review (`403 not_purchased` / `not_delivered`,
/// `401` guest).
class ReviewRefused implements Exception {
  const ReviewRefused(this.reason);
  final ReviewEligibility reason;
}

/// Product reviews (`/products/{id}/reviews`).
class ReviewsApi {
  ReviewsApi({Dio? dio}) : _dio = dio ?? ApiClient.create();

  final Dio _dio;

  Future<List<Map<String, dynamic>>> list(String productId) async {
    final resp = await _dio.get<dynamic>('/products/$productId/reviews');
    final raw = resp.data;
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().toList();
  }

  /// `GET /products/{id}/reviews/eligibility` — may this customer review?
  /// Never throws: any failure → [ReviewEligibility.unknown].
  Future<ReviewEligibility> eligibility(String productId, String token) async {
    try {
      final resp = await _dio.get<dynamic>(
        '/products/$productId/reviews/eligibility',
        options: ApiClient.bearer(token),
      );
      final data = resp.data;
      if (data is Map<String, dynamic>) {
        return ReviewEligibility.fromJson(data);
      }
    } catch (_) {}
    return ReviewEligibility.unknown;
  }

  /// Posts a review of a delivered purchase. Returns true when the backend
  /// says the user had already reviewed. Throws [ReviewRefused] when the
  /// server says this customer may not review the product.
  Future<bool> submit(
    String productId, {
    required int rating,
    String? text,
    required String token,
  }) async {
    try {
      final resp = await _dio.post<dynamic>(
        '/products/$productId/reviews',
        data: {
          'rating': rating,
          if (text != null && text.isNotEmpty) 'text': text,
        },
        options: ApiClient.bearer(token),
      );
      final data = resp.data;
      return data is Map && data['already_reviewed'] == true;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final d = e.response?.data;
      if (status == 403 || status == 401) {
        final reason = ReviewEligibility.fromJson({
          'reason': d is Map ? d['detail'] : null,
        });
        throw ReviewRefused(
          reason == ReviewEligibility.unknown
              ? ReviewEligibility.notPurchased
              : reason,
        );
      }
      if (status == 409) return true;
      rethrow;
    }
  }
}
