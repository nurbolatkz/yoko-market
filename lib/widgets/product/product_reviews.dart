import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/reviews_api.dart';
import '../../theme/app_theme.dart';
import '../ui/brand_button.dart';

/// Product reviews: rating summary, list (first three, then «Показать все»),
/// and the review form — only for customers whose order with this product
/// was delivered (the server decides: `GET …/reviews/eligibility`). Others
/// see why they can't review yet. Data from `ReviewsApi`.

// ── Review data ────────────────────────────────────────────────────────────────

class _ReviewItem {
  _ReviewItem({
    required this.id,
    required this.authorName,
    required this.rating,
    this.text,
    required this.createdAt,
    required this.isVerified,
  });

  final String id;
  final String authorName;
  final int rating;
  final String? text;
  final DateTime createdAt;
  final bool isVerified;

  static _ReviewItem fromJson(Map<String, dynamic> j) => _ReviewItem(
    id: j['id'] as String? ?? '',
    authorName: j['author_name'] as String? ?? 'Покупатель',
    rating: (j['rating'] as num?)?.toInt() ?? 5,
    text: j['text'] as String?,
    createdAt:
        DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
    isVerified: j['is_verified'] as bool? ?? false,
  );
}

// ── Stars widget (display) ─────────────────────────────────────────────────────

class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.rating, this.size = 16});
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = rating >= i + 1;
        final half = !filled && rating >= i + 0.5;
        return Icon(
          filled
              ? Icons.star_rounded
              : half
              ? Icons.star_half_rounded
              : Icons.star_outline_rounded,
          size: size,
          color: AppColors.brandAmber,
        );
      }),
    );
  }
}

// ── Reviews section ────────────────────────────────────────────────────────────

class ProductReviews extends StatefulWidget {
  const ProductReviews({super.key, required this.productId, this.api});
  final String productId;

  /// Injected in tests.
  final ReviewsApi? api;

  @override
  State<ProductReviews> createState() => _ProductReviewsState();
}

class _ProductReviewsState extends State<ProductReviews> {
  late final ReviewsApi _api = widget.api ?? ReviewsApi();
  ReviewEligibility? _eligibility;
  AuthProvider? _auth;
  bool _wasSignedIn = false;

  List<_ReviewItem> _reviews = [];
  bool _loading = true;
  bool _showAll = false;
  bool _hasReviewed = false;
  bool _submitting = false;
  bool _success = false;
  int _selectedRating = 0;
  final _textCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>()..addListener(_onAuth);
    _wasSignedIn = _auth!.isAuthenticated;
    _load();
  }

  /// Signed in from the hint → ask the server again.
  void _onAuth() {
    final now = _auth?.isAuthenticated ?? false;
    if (now != _wasSignedIn) {
      _wasSignedIn = now;
      _loadEligibility();
    }
  }

  Future<void> _loadEligibility() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) {
      if (mounted) setState(() => _eligibility = null);
      return;
    }
    final token = await auth.getAccessToken();
    if (token == null || !mounted) return;
    final e = await _api.eligibility(widget.productId, token);
    if (mounted) setState(() => _eligibility = e);
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuth);
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _loadEligibility();
    try {
      final list = await _api.list(widget.productId);
      if (!mounted) return;
      setState(() {
        _reviews = list.map(_ReviewItem.fromJson).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_selectedRating == 0 || _submitting) return;
    setState(() => _submitting = true);
    try {
      final token = await context.read<AuthProvider>().getAccessToken();
      if (token == null) {
        if (mounted) setState(() => _submitting = false);
        return;
      }
      final alreadyReviewed = await _api.submit(
        widget.productId,
        rating: _selectedRating,
        text: _textCtrl.text.trim(),
        token: token,
      );
      if (!mounted) return;
      setState(() {
        _hasReviewed = true;
        _eligibility = ReviewEligibility.alreadyReviewed;
        _success = !alreadyReviewed;
        _submitting = false;
      });
      if (!alreadyReviewed) _load();
    } on ReviewRefused catch (e) {
      if (!mounted) return;
      setState(() {
        _eligibility = e.reason;
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось отправить отзыв')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final signedIn = auth.isAuthenticated;
    final eligibility = _eligibility;
    final reviewed =
        _hasReviewed || eligibility == ReviewEligibility.alreadyReviewed;
    final visibleReviews = _showAll ? _reviews : _reviews.take(3).toList();
    final hasMore = _reviews.length > 3;

    // Compute average from loaded reviews
    final avgRating = _reviews.isEmpty
        ? 0.0
        : _reviews.map((r) => r.rating).reduce((a, b) => a + b) /
              _reviews.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          children: [
            const Text(
              'Отзывы',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (_reviews.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.peachSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_reviews.length}',
                  style: const TextStyle(
                    color: AppColors.brandRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),

        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.brandRed,
                ),
              ),
            ),
          )
        else ...[
          // Rating summary
          if (_reviews.isNotEmpty) ...[
            const SizedBox(height: 14),
            _RatingSummary(avg: avgRating, count: _reviews.length),
            const SizedBox(height: 16),
          ] else ...[
            const SizedBox(height: 10),
            const Text(
              'Пока нет отзывов.',
              style: TextStyle(color: AppColors.navyMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
          ],

          // Review list
          for (final r in visibleReviews) ...[
            _ReviewCard(review: r),
            const SizedBox(height: 10),
          ],
          if (hasMore && !_showAll)
            GestureDetector(
              onTap: () => setState(() => _showAll = true),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    const Text(
                      'Показать все отзывы',
                      style: TextStyle(
                        color: AppColors.brandRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.brandRed,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),

          // Review form — only for a delivered purchase.
          if (!signedIn) ...[
            const Divider(color: AppColors.border),
            const SizedBox(height: 12),
            const _ReviewHint(
              key: Key('review-hint-guest'),
              text: 'Отзывы оставляют покупатели: войдите, и после доставки '
                  'заказа здесь появится форма.',
            ),
          ] else if (!reviewed &&
              eligibility != null &&
              eligibility != ReviewEligibility.allowed) ...[
            const Divider(color: AppColors.border),
            const SizedBox(height: 12),
            _ReviewHint(
              key: Key('review-hint-${eligibility.name}'),
              text: switch (eligibility) {
                ReviewEligibility.notDelivered =>
                  'Оставите отзыв, когда заказ с этим товаром будет '
                      'доставлен.',
                ReviewEligibility.notPurchased =>
                  'Отзыв можно оставить после покупки этого товара.',
                _ => 'Отзыв можно оставить после доставки заказа с этим '
                    'товаром.',
              },
            ),
          ] else if (reviewed || eligibility == ReviewEligibility.allowed) ...[
            const Divider(color: AppColors.border),
            const SizedBox(height: 16),
            if (reviewed)
              _success
                  ? _SuccessState()
                  : Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.peachSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline_rounded,
                            color: AppColors.brandRed,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Вы уже оставили отзыв',
                            style: TextStyle(
                              color: AppColors.brandRed,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
            else
              _ReviewForm(
                selectedRating: _selectedRating,
                textCtrl: _textCtrl,
                submitting: _submitting,
                onRatingChanged: (r) => setState(() => _selectedRating = r),
                onSubmit: _submit,
              ),
          ],
        ],
      ],
    );
  }
}

/// Why there is no form: a guest, not bought, not delivered yet.
class _ReviewHint extends StatelessWidget {
  const _ReviewHint({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.verified_user_outlined,
          color: AppColors.navyMuted,
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.navyMuted,
              fontSize: 13,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Rating summary ─────────────────────────────────────────────────────────────

class _RatingSummary extends StatelessWidget {
  const _RatingSummary({required this.avg, required this.count});
  final double avg;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Text(
            avg.toStringAsFixed(1),
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 36,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RatingStars(rating: avg, size: 18),
              const SizedBox(height: 4),
              Text(
                '$count ${_pluralReview(count)}',
                style: const TextStyle(
                  color: AppColors.navyMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _pluralReview(int n) {
    if (n % 10 == 1 && n % 100 != 11) return 'отзыв';
    if (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20)) {
      return 'отзыва';
    }
    return 'отзывов';
  }
}

// ── Review card ────────────────────────────────────────────────────────────────

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});
  final _ReviewItem review;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              RatingStars(rating: review.rating.toDouble(), size: 14),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  review.authorName,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (review.isVerified)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.successSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Верифицирован',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (review.text != null && review.text!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              review.text!,
              style: const TextStyle(
                color: AppColors.navyMuted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            _formatDate(review.createdAt),
            style: const TextStyle(color: AppColors.navyMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) {
    const months = [
      '',
      'янв',
      'фев',
      'мар',
      'апр',
      'май',
      'июн',
      'июл',
      'авг',
      'сен',
      'окт',
      'ноя',
      'дек',
    ];
    return '${d.day} ${months[d.month]} ${d.year}';
  }
}

// ── Review form ────────────────────────────────────────────────────────────────

class _ReviewForm extends StatelessWidget {
  const _ReviewForm({
    required this.selectedRating,
    required this.textCtrl,
    required this.submitting,
    required this.onRatingChanged,
    required this.onSubmit,
  });

  final int selectedRating;
  final TextEditingController textCtrl;
  final bool submitting;
  final ValueChanged<int> onRatingChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Оставить отзыв',
          style: TextStyle(
            color: AppColors.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: List.generate(5, (i) {
            final filled = selectedRating > i;
            return GestureDetector(
              onTap: () => onRatingChanged(i + 1),
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  filled ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 36,
                  color: filled ? AppColors.brandAmber : AppColors.border,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: textCtrl,
          maxLines: 3,
          minLines: 2,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          decoration: InputDecoration(
            hintText: 'Расскажите о товаре (необязательно)',
            hintStyle: const TextStyle(
              color: AppColors.navyMuted,
              fontSize: 13,
            ),
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.brandRed,
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.all(12),
          ),
        ),
        const SizedBox(height: 12),
        BrandButton(
          key: const Key('review-submit'),
          label: 'Отправить отзыв',
          loading: submitting,
          onPressed: selectedRating > 0 ? onSubmit : null,
        ),
      ],
    );
  }
}

// ── Success state after review ─────────────────────────────────────────────────

class _SuccessState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
          SizedBox(width: 10),
          Text(
            'Спасибо за отзыв!',
            style: TextStyle(
              color: AppColors.success,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
