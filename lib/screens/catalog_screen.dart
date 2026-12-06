import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/banner_item.dart';
import '../models/product.dart';
import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../providers/wishlist_provider.dart';
import '../theme/app_theme.dart';
import '../config/app_config.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/ios_search_field.dart';
import '../widgets/home/home_category_row.dart';
import '../widgets/home/home_city_chip.dart';
import '../widgets/home/home_header_actions.dart';
import '../widgets/home/home_hero_banner.dart';
import '../widgets/home/home_info_tiles.dart';
import '../widgets/home/special_offer_card.dart';
import '../widgets/yo_market_logo.dart';
import '../widgets/ui/app_product_card.dart';
import '../widgets/ui/error_state.dart';
import 'delivery_info_screen.dart';
import 'home_section_screen.dart';
import 'product_detail_screen.dart';
import 'promotion_detail_screen.dart';
import 'yocoin_screen.dart';
import 'gift_card_screen.dart';
import 'giveaway_screen.dart';
import '../widgets/ui/brand_chip.dart';
import '../widgets/connected_product_card.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({
    super.key,
    required this.onCategorySelected,
    required this.onSearchSubmitted,
    required this.onCartTapped,
    this.onAllCategories,
    this.onSectionSeeAll,
  });

  final ValueChanged<String> onCategorySelected;
  final VoidCallback onSearchSubmitted;
  final VoidCallback onCartTapped;

  /// «Все категории» tile → Catalog tab grid. Falls back to all products.
  final VoidCallback? onAllCategories;

  /// «Все» of a product row → that row's full list. Without it the list is
  /// pushed over Home.
  final ValueChanged<HomeSection>? onSectionSeeAll;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  /// Cards per Home row — a short shelf; «Все» opens the full list.
  static const _rowLimit = MarketProvider.homeRowLimit;

  /// Selected chip of the «Товары» shelf.
  HomeSection _productsTab = HomeSection.bestsellers;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();

  void _openSection(HomeSection section) {
    final open = widget.onSectionSeeAll;
    if (open != null) {
      open(section);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => HomeSectionScreen(section: section)),
    );
  }

  /// CTA of an illustration banner: only existing destinations.
  Future<void> _openBannerAction(BannerItem banner) async {
    final value = banner.actionValue;
    if (value == null || value.isEmpty) return;
    if (banner.actionType == 'category') {
      widget.onCategorySelected(value);
      return;
    }
    if (banner.actionType == 'product') {
      final messenger = ScaffoldMessenger.of(context);
      final product =
          await context.read<MarketProvider>().fetchProductById(value);
      if (!mounted) return;
      if (product == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Товар недоступен')),
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProductDetailScreen(product: product)),
      );
    }
  }

  /// A giveaway opens its own screen (tickets, countdown, results) once
  /// giveaways are live; other promotions — the promotion page.
  void _openBanner(BannerItem banner) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              banner.promoType == 'giveaway' && AppConfig.giveawaysVisible
                  ? GiveawayScreen(id: banner.id)
                  : PromotionDetailScreen(bannerId: banner.id),
        ),
      );

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MarketProvider>();
    final cartCount = provider.cartItemCount;

    final isInitialLoad =
        provider.catalogLoading && provider.categories.isEmpty;
    final hasError = !provider.catalogLoading &&
        provider.catalogError != null &&
        provider.categories.isEmpty;

    final heroBanners =
        provider.banners.where((b) => !b.isSpecialOffer).toList();
    final specialOffers =
        provider.banners.where((b) => b.isSpecialOffer).toList();

    // Each row only when it adds something: the live API may ignore
    // sort=sales / sort=new and return the popular list again.
    // Home is a shop window: products that can be bought come first. Stable
    // order inside each group; nothing is hidden and the backend order is
    // otherwise kept (no merchandising rule is changed).
    List<Product> inStockFirst(List<Product> l) => [
      ...l.where((p) => p.inStock),
      ...l.where((p) => !p.inStock),
    ];
    // One «Товары» shelf instead of «Популярные» + «Хиты продаж» (for a
    // shopper both mean «what people buy»): «Хиты продаж» from real sales
    // (`sort=sales`), the popular order as a fallback; «Новинки» only when
    // products are flagged `is_new`.
    final hits = provider.bestSellerProducts.isNotEmpty
        ? provider.bestSellerProducts
        : provider.featuredProducts;
    final productTabs = <HomeSection, List<Product>>{
      if (hits.isNotEmpty)
        HomeSection.bestsellers: inStockFirst(hits.take(_rowLimit).toList()),
      if (!provider.newArrivalsLoading)
        HomeSection.newArrivals: inStockFirst(
          provider.newArrivalProducts
              .where((p) => p.isNew)
              .take(_rowLimit)
              .toList(),
        ),
    }..removeWhere((_, list) => list.isEmpty);
    final tab = productTabs.containsKey(_productsTab)
        ? _productsTab
        : productTabs.keys.firstOrNull;
    final productsLoading = provider.featuredLoading && productTabs.isEmpty;

    // «Розыгрыш» tile: an active giveaway banner, if the server has one.
    final now = DateTime.now();
    final giveaway = provider.banners
        .where(
          (b) =>
              b.promoType == 'giveaway' &&
              (b.validUntil == null || b.validUntil!.isAfter(now)),
        )
        .firstOrNull;

    return Scaffold(
      // Below the decorative image the page continues in its bottom colour.
      backgroundColor: AppColors.peachBottom,
      body: Stack(
        children: [
          _HomeBackground(scroll: _scroll),
          SafeArea(
        bottom: false,
        child: Stack(
          children: [
            if (isInitialLoad)
              _HomeSkeleton(cartCount: cartCount)
            else if (hasError)
              Center(
                child: ErrorState(
                  message: provider.catalogError,
                  onRetry: () => provider.retryAll(),
                ),
              )
            else
              CustomScrollView(
                key: const Key('home-scroll'),
                controller: _scroll,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.xs,
                      AppSpacing.page,
                      0,
                    ),
                    sliver: SliverList.list(
                      children: [
                        const _Header(),
                        // Large text: YoCoin balance on its own row.
                        const HomeHeaderActions.secondRow(),
                        const SizedBox(height: AppSpacing.sm),
                        IosSearchField(
                          fieldKey: const Key('home-search'),
                          controller: _searchCtrl,
                          hint: 'Поиск товаров',
                          onSubmitted: (value) {
                            provider.setSearchQuery(value);
                            provider.loadProducts();
                            widget.onSearchSubmitted();
                          },
                        ),
                        // City (and later the delivery promise) under search;
                        // the whole row opens the city sheet. Hidden for
                        // guests — they pick a city at checkout.
                        const HomeCityChip(expanded: true),
                        const SizedBox(height: AppSpacing.xs),
                        if (provider.bannersLoading) ...[
                          const HomeHeroSkeleton(),
                          const SizedBox(height: AppSpacing.related),
                        ] else if (heroBanners.isNotEmpty) ...[
                          HomeHeroCarousel(
                            banners: heroBanners,
                            onOpen: (b) => b.isIllustration && b.hasAction
                                ? _openBannerAction(b)
                                : _openBanner(b),
                            onAction: _openBannerAction,
                          ),
                          const SizedBox(height: AppSpacing.related),
                        ],
                        // Accessible entry to the whole catalogue, also at
                        // the end of the list («Все категории»).
                        if (provider.homeCategoryObjects.isNotEmpty) ...[
                          _SectionHeader(
                            title: 'Категории',
                            onSeeAll: widget.onAllCategories ??
                                () => widget.onCategorySelected('All'),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        HomeCategoryRow(
                          categories: provider.homeCategoryObjects,
                          onSelected: widget.onCategorySelected,
                          onSeeAll: widget.onAllCategories ??
                              () => widget.onCategorySelected('All'),
                        ),
                        const SizedBox(height: AppSpacing.section),
                        const _SectionHeader(title: 'Полезное'),
                        const SizedBox(height: 10),
                        HomeInfoTiles(
                          maxCashbackPercent: provider.maxCashbackPercent,
                          freeDeliveryFrom: provider.freeDeliveryFrom,
                          onBonusTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const YoCoinScreen(),
                            ),
                          ),
                          onDeliveryTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeliveryInfoScreen(),
                            ),
                          ),
                          // Hidden where the wallet is not available yet
                          // (release, no API).
                          onGiftTap: AppConfig.walletVisible
                              ? () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const GiftCardScreen(),
                                    ),
                                  )
                              : null,
                          raffle: giveaway == null
                              ? null
                              : HomeRaffleTile(
                                  until: giveaway.validUntil,
                                  prize: giveaway.subtitle,
                                  onTap: () => _openBanner(giveaway),
                                ),
                        ),
                        if (specialOffers.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.section),
                          const _SectionHeader(
                            title: 'Специальные предложения',
                          ),
                          const SizedBox(height: 10),
                          _SpecialOffers(
                            offers: specialOffers,
                            onTap: (b) =>
                                b.hasAction ? _openBannerAction(b) : _openBanner(b),
                          ),
                        ],
                        if (productsLoading) ...[
                          const SizedBox(height: AppSpacing.section),
                          const _SkeletonBox(height: 18, width: 160, radius: 6),
                          const SizedBox(height: 10),
                          const _SkeletonHorizontalRow(),
                        ] else if (tab != null) ...[
                          const SizedBox(height: AppSpacing.section),
                          _ProductsHeader(
                            tabs: productTabs.keys.toList(),
                            selected: tab,
                            onSelect: (t) => setState(() => _productsTab = t),
                            onSeeAll: () => _openSection(tab),
                          ),
                          const SizedBox(height: 10),
                          _HorizontalProductRow(
                            key: const Key('home-row-products'),
                            products: productTabs[tab]!,
                            provider: provider,
                          ),
                        ],
                        if (provider.lastSeenProducts.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.section),
                          const _SectionHeader(title: 'Недавно просмотренные'),
                          const SizedBox(height: 10),
                          _CompactProductRow(
                            key: const Key('home-row-recent'),
                            products: provider.lastSeenProducts,
                          ),
                        ],
                        const SizedBox(height: 24),
                        // The whole catalogue lives in the Catalog tab; Home
                        // stays short (client mockup ends at «Популярные
                        // товары»).
                        BrandButton(
                          key: const Key('home-all-products'),
                          label: 'Смотреть все товары',
                          onPressed: () => widget.onCategorySelected('All'),
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              ),
          ],
        ),
          ),
        ],
      ),
    );
  }
}

// ── Skeleton / Error states ──────────────────────────────────────────────────

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    required this.height,
    this.width,
    this.radius = 12,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _SkeletonHorizontalRow extends StatelessWidget {
  const _SkeletonHorizontalRow();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 220,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, _) =>
            const _SkeletonBox(height: 220, width: 140),
      ),
    );
  }
}

class _SkeletonProductGrid extends StatelessWidget {
  const _SkeletonProductGrid();

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid.builder(
        itemCount: 4,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.62,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemBuilder: (_, _) =>
            const _SkeletonBox(height: double.infinity, radius: 16),
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton({required this.cartCount});

  final int cartCount;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const NeverScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          sliver: SliverList.list(
            children: [
              const _Header(),
              const SizedBox(height: 8),
              const _SkeletonBox(height: 44, radius: 22),
              const SizedBox(height: 12),
              const HomeHeroSkeleton(),
              const SizedBox(height: AppSpacing.related),
              // Horizontal circle skeletons for category strip
              SizedBox(
                height: 86,
                child: Row(
                  children: List.generate(5, (i) => Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(
                      children: [
                        const _SkeletonBox(height: 60, width: 60, radius: AppRadii.image),
                        const SizedBox(height: 6),
                        Container(
                          height: 10,
                          width: 46,
                          decoration: BoxDecoration(
                            color: AppColors.peachSoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  )),
                ),
              ),
              const SizedBox(height: AppSpacing.section),
              const _SkeletonBox(height: 18, width: 160, radius: 6),
              const SizedBox(height: AppSpacing.related),
              const _SkeletonHorizontalRow(),
              const SizedBox(height: AppSpacing.section),
              const _SkeletonBox(height: 18, width: 180, radius: 6),
              const SizedBox(height: AppSpacing.related),
            ],
          ),
        ),
        const _SkeletonProductGrid(),
        SliverToBoxAdapter(
          child: SizedBox(height: cartCount > 0 ? 120 : 96),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    // 44 pt row: logo, YoCoin and the bell share one vertical centre line.
    return const SizedBox(
      height: AppSpacing.minTouch,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Client's horizontal logo, used as delivered (image), 32 pt high.
          // Takes the free space; shrinks only if the row is too narrow.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: YoMarketLogo(height: 34),
            ),
          ),
          SizedBox(width: AppSpacing.sm),
          if (AppConfig.uiPreview) _PreviewBadge(),
          // YoCoin (or «Войти») + notifications bell.
          HomeHeaderActions(),
        ],
      ),
    );
  }
}

/// Marks UI_PREVIEW builds: Home shows fixture data, not the live API.
class _PreviewBadge extends StatelessWidget {
  const _PreviewBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: AppSpacing.xs),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: const BoxDecoration(
        color: AppColors.warnSoft,
        borderRadius: AppRadii.chipBorder,
      ),
      child: const Text(
        'Превью',
        style: TextStyle(
          color: AppColors.warn,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Client's decorative background, pinned to the top of the scroll content:
/// it scrolls away with the page, is never repeated or stretched to the
/// scroll height; below it the page continues in [AppColors.peachBottom]
/// (the image's bottom-edge colour).
class _HomeBackground extends StatelessWidget {
  const _HomeBackground({required this.scroll});

  final ScrollController scroll;

  static const asset = 'assets/images/home/home_background.webp';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: scroll,
      builder: (context, child) {
        final offset = scroll.hasClients ? scroll.offset.clamp(0.0, 4000.0) : 0.0;
        return Positioned(
          top: -offset,
          left: 0,
          right: 0,
          child: child!,
        );
      },
      child: const IgnorePointer(
        child: Image(
          image: AssetImage(asset),
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          excludeFromSemantics: true,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

// ── Categories ─────────────────────────────────────────────────────────────────

// ── Section header ─────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onSeeAll, this.seeAllKey});

  final String title;
  final VoidCallback? onSeeAll;
  final Key? seeAllKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              // Two lines at large text sizes instead of cutting the heading.
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.title2,
            ),
          ),
        ),
        if (onSeeAll != null) ...[
          const SizedBox(width: AppSpacing.sm),
          Semantics(
            button: true,
            label: 'Все: $title',
            excludeSemantics: true,
            child: InkWell(
              key: seeAllKey,
              onTap: onSeeAll,
              borderRadius: BorderRadius.circular(AppRadii.field),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTouch,
                  minWidth: AppSpacing.minTouch,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Все',
                        style: AppType.subhead.copyWith(
                          color: AppColors.brandRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppColors.brandRed,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── Horizontal product row (Best sellers / Last seen) ─────────────────────────

class _HorizontalProductRow extends StatelessWidget {
  const _HorizontalProductRow({
    super.key,
    required this.products,
    required this.provider,
  });

  final List<Product> products;
  final MarketProvider provider;

  /// Card width for this screen and text size: about 2.2 cards visible on
  /// a standard phone (the next card peeks in to show the row scrolls),
  /// fewer and wider ones on narrow screens or at large text.
  static double cardWidth(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    final available = screen - 2 * AppSpacing.page;
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final visible = scale >= 1.6
        ? 1.4
        : scale >= 1.25
            ? 1.8
            : (screen < 360 ? 2.1 : 2.25);
    return ((available + AppSpacing.md) / visible - AppSpacing.md)
        .clamp(128.0, 260.0);
  }

  @override
  Widget build(BuildContext context) {
    final wishlist = context.watch<WishlistProvider>();
    final width = cardWidth(context);
    // Exactly the height the card content needs at this width and text size.
    final height = AppProductCard.heightFor(context, width);
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.zero,
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final product = products[index];
          final cartQty = provider.cartQuantityFor(product.id);
          final canAdd = product.inStock && cartQty < product.stockQuantity;
          return SizedBox(
            width: width,
            child: AppProductCard(
              product: product,
              cartQty: cartQty,
              isFavorite: wishlist.isFavorite(product.id),
              imageKeyPrefix: 'home-row',
              heroTag: 'home-row-${product.id}',
              onTap: () {
                provider.recordView(product);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductDetailScreen(
                      product: product,
                      heroTag: 'home-row-${product.id}',
                    ),
                  ),
                );
              },
              onFavorite: () async {
                final token =
                    await context.read<AuthProvider>().getAccessToken();
                wishlist.toggle(product, accessToken: token);
              },
              onAdd: canAdd ? () => provider.addToCart(product) : null,
              onDecrement: () {
                if (cartQty > 1) {
                  provider.updateQuantity(product.id, cartQty - 1);
                } else {
                  provider.removeFromCart(product.id);
                }
              },
              onIncrement: canAdd ? () => provider.addToCart(product) : null,
            ),
          );
        },
      ),
    );
  }
}

// ── «Товары» header with chips ────────────────────────────────────────────────

class _ProductsHeader extends StatelessWidget {
  const _ProductsHeader({
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.onSeeAll,
  });

  final List<HomeSection> tabs;
  final HomeSection selected;
  final ValueChanged<HomeSection> onSelect;
  final VoidCallback onSeeAll;

  static String _label(HomeSection s) => switch (s) {
    HomeSection.newArrivals => 'Новинки',
    _ => 'Хиты продаж',
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: 'Товары',
          seeAllKey: const Key('home-all-products-tab'),
          onSeeAll: onSeeAll,
        ),
        if (tabs.length > 1) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final t in tabs)
                BrandChip(
                  key: Key('home-chip-${t.name}'),
                  label: _label(t),
                  selected: t == selected,
                  onTap: () => onSelect(t),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Recently viewed: compact cards ────────────────────────────────────────────

class _CompactProductRow extends StatelessWidget {
  const _CompactProductRow({super.key, required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    // ~1.4 cards visible; wider at large text so the name still fits.
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final width = ((screen - 2 * AppSpacing.page) * (scale > 1.3 ? 0.9 : 0.72))
        .clamp(230.0, 360.0);
    return SizedBox(
      height: AppProductCard.compactHeightFor(context),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.zero,
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (_, i) => SizedBox(
          width: width,
          child: ConnectedProductCard(
            product: products[i],
            imageKeyPrefix: 'home-recent',
            compact: true,
          ),
        ),
      ),
    );
  }
}

// ── Special offers (banners with placement: special) ──────────────────────────

class _SpecialOffers extends StatelessWidget {
  const _SpecialOffers({required this.offers, required this.onTap});

  final List<BannerItem> offers;
  final ValueChanged<BannerItem> onTap;

  @override
  Widget build(BuildContext context) {
    // Two per row while the copy fits; one per row at large text sizes.
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    final cardWidth =
        (MediaQuery.sizeOf(context).width - 2 * 16 - AppSpacing.md) / 2;
    final perRow = cardWidth >= 165 * scale ? 2 : 1;
    final rows = <Widget>[];
    for (var i = 0; i < offers.length; i += perRow) {
      final pair = offers.skip(i).take(perRow).toList();
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppSpacing.md));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var k = 0; k < pair.length; k++) ...[
                if (k > 0) const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 168),
                    child: SpecialOfferCard(
                      banner: pair[k],
                      onTap: () => onTap(pair[k]),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}
