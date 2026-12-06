import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../providers/wishlist_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/connected_product_card.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import 'auth/phone_screen.dart';
import 'category_products_screen.dart' show productCardExtent;
import '../widgets/ui/motion.dart';

/// «Избранное» tab (YO market): large title with the count, the same
/// product cards as Home and the catalog (heart, price, stock, cart), and a
/// friendly empty state. Wishlist logic is unchanged ([WishlistProvider]).
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key, this.onGoToCatalog});
  final VoidCallback? onGoToCatalog;

  @override
  Widget build(BuildContext context) {
    final wishlist = context.watch<WishlistProvider>();
    final auth = context.watch<AuthProvider>();
    final market = context.watch<MarketProvider>();

    // Resolve placeholder items against the live catalog.
    final products = wishlist.products
        .map((p) {
          if (p.title.isNotEmpty) return p;
          return market.products.where((cp) => cp.id == p.id).firstOrNull ?? p;
        })
        .where((p) => p.title.isNotEmpty)
        .toList();

    Widget body;
    if (wishlist.loading) {
      body = GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisExtent: productCardExtent(context),
          crossAxisSpacing: AppSpacing.md,
          mainAxisSpacing: AppSpacing.md,
        ),
        itemCount: 4,
        itemBuilder: (_, _) =>
            const Skeleton(height: double.infinity, radius: AppRadii.card),
      );
    } else if (products.isEmpty) {
      final isGuest = !auth.isAuthenticated;
      body = SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptyFavorites,
          icon: const Icon(
            Icons.favorite_border_rounded,
            size: 56,
            color: AppColors.brandRed,
          ),
          headline: 'Сохраните любимые товары',
          body:
              'Нажмите на сердце в карточке товара, чтобы быстро найти его '
              'позже.',
          actionLabel: isGuest ? 'Войти' : 'Перейти в каталог',
          brandAction: true,
          onAction: isGuest
              ? () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PhoneScreen()),
                )
              : onGoToCatalog,
        ),
      );
    } else {
      body = StaggerScope(
        child: GridView.builder(
          key: const Key('favorites-grid'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: productCardExtent(context),
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) => StaggeredEntrance(
            index: index,
            child: ConnectedProductCard(
              product: products[index],
              imageKeyPrefix: 'favorites',
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              // Count beside the title; under it at large text so the
              // title is never split («Избран|ное»).
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: AppSpacing.md,
                runSpacing: 2,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Избранное',
                      key: const Key('favorites-title'),
                      style: AppType.largeTitle,
                    ),
                  ),
                  if (products.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${products.length} '
                        '${_goodsWord(products.length)}',
                        key: const Key('favorites-count'),
                        style: AppType.subhead.copyWith(
                          color: AppColors.navyMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

String _goodsWord(int n) {
  final n10 = n % 10;
  final n100 = n % 100;
  if (n10 == 1 && n100 != 11) return 'товар';
  if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return 'товара';
  return 'товаров';
}
