import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/services/reviews_api.dart';
import 'package:yokomarket/theme/app_theme.dart';
import 'package:yokomarket/widgets/product/product_reviews.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

class _FakeReviews extends ReviewsApi {
  _FakeReviews(this.can, {this.refuse});
  ReviewEligibility can;
  final ReviewEligibility? refuse;
  int posts = 0;

  @override
  Future<List<Map<String, dynamic>>> list(String productId) async => [
    {
      'id': '1',
      'author_name': 'Асель',
      'rating': 5,
      'text': 'Отлично',
      'created_at': '2026-12-01T10:00:00Z',
      'is_verified': true,
    },
  ];

  @override
  Future<ReviewEligibility> eligibility(String productId, String token) async =>
      can;

  @override
  Future<bool> submit(
    String productId, {
    required int rating,
    String? text,
    required String token,
  }) async {
    posts++;
    if (refuse != null) throw ReviewRefused(refuse!);
    return false;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(
    WidgetTester tester,
    ReviewsApi api, {
    bool guest = false,
  }) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) =>
            AuthProvider(authService: guest ? _Guest() : PreviewAuthService())
              ..init(),
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProductReviews(productId: 'p1', api: api),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('guest: reviews visible, no form, «отзывы оставляют '
      'покупатели»', (tester) async {
    await pump(tester, _FakeReviews(ReviewEligibility.allowed), guest: true);
    expect(find.text('Отлично'), findsOneWidget);
    expect(find.byKey(const Key('review-hint-guest')), findsOneWidget);
    expect(find.byKey(const Key('review-submit')), findsNothing);
  });

  testWidgets('signed in, never bought → no form, explains why', (
    tester,
  ) async {
    await pump(tester, _FakeReviews(ReviewEligibility.notPurchased));
    expect(find.byKey(const Key('review-hint-notPurchased')), findsOneWidget);
    expect(find.byKey(const Key('review-submit')), findsNothing);
  });

  testWidgets('ordered, not delivered yet → wait for delivery', (tester) async {
    await pump(tester, _FakeReviews(ReviewEligibility.notDelivered));
    expect(find.byKey(const Key('review-hint-notDelivered')), findsOneWidget);
    expect(find.byKey(const Key('review-submit')), findsNothing);
  });

  testWidgets('unknown (older server / offline) → no form', (tester) async {
    await pump(tester, _FakeReviews(ReviewEligibility.unknown));
    expect(find.byKey(const Key('review-submit')), findsNothing);
  });

  testWidgets('already reviewed → «Вы уже оставили отзыв»', (tester) async {
    await pump(tester, _FakeReviews(ReviewEligibility.alreadyReviewed));
    expect(find.text('Вы уже оставили отзыв'), findsOneWidget);
    expect(find.byKey(const Key('review-submit')), findsNothing);
  });

  testWidgets('delivered purchase → the form is shown', (tester) async {
    await pump(tester, _FakeReviews(ReviewEligibility.allowed));
    expect(find.byKey(const Key('review-submit')), findsOneWidget);
  });

  testWidgets('the server refuses on submit → the form turns into the '
      'reason', (tester) async {
    final api = _FakeReviews(
      ReviewEligibility.allowed,
      refuse: ReviewEligibility.notDelivered,
    );
    await pump(tester, api);
    expect(find.byKey(const Key('review-submit')), findsOneWidget);
    // Five stars: the last empty star of the form.
    await tester.tap(find.byIcon(Icons.star_outline_rounded).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('review-submit')));
    await tester.tap(find.byKey(const Key('review-submit')));
    await tester.pumpAndSettle();
    expect(api.posts, 1);
    expect(find.byKey(const Key('review-hint-notDelivered')), findsOneWidget);
    expect(find.byKey(const Key('review-submit')), findsNothing);
  });

  test('eligibility from the server', () {
    expect(
      ReviewEligibility.fromJson({'can_review': true}),
      ReviewEligibility.allowed,
    );
    expect(
      ReviewEligibility.fromJson({
        'can_review': false,
        'reason': 'not_delivered',
      }),
      ReviewEligibility.notDelivered,
    );
    expect(
      ReviewEligibility.fromJson({'can_review': false, 'reason': 'x'}),
      ReviewEligibility.unknown,
    );
  });
}
