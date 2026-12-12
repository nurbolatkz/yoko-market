import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/order.dart';
import '../models/wallet.dart';
import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/orders_provider.dart';
import '../services/push_service.dart';
import '../widgets/push/push_prompt.dart';
import '../services/pending_gift.dart';
import '../services/pending_invite.dart';
import '../widgets/referral/reward_celebration.dart';
import 'referral/invite_welcome_screen.dart';
import 'received_gift_screen.dart';
import '../services/wallet_api.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/pending_promo.dart';
import '../theme/app_theme.dart';
import '../providers/wishlist_provider.dart';
import 'catalog_screen.dart';
import 'cart_screen.dart';
import 'favorites_screen.dart';
import 'gift_card_screen.dart';
import 'giveaway_screen.dart';
import 'notifications_screen.dart';
import 'order_detail_screen.dart';
import 'orders_screen.dart';
import 'wallet_screen.dart';
import 'promotion_detail_screen.dart';
import 'home_section_screen.dart';
import 'categories_screen.dart';
import 'category_products_screen.dart';
import 'product_catalog_screen.dart';
import 'profile_screen.dart';
import '../services/tab_requests.dart';
import '../widgets/yo_bottom_nav.dart';
import '../widgets/ui/cart_flight.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  static const _catalogTab = 1;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    PendingGift.incoming.addListener(_onGiftLink);
    PendingInvite.incoming.addListener(_onInviteLink);
    PendingPromo.incoming.addListener(_onPromoLink);
    PushService.incoming.addListener(_onPushTap);
    TabRequests.catalog.addListener(_onCatalogRequest);
    _pushSub = PushService.instance?.foreground.listen(_onForegroundPush);
    _auth = context.read<AuthProvider>()..addListener(_onAuthChanged);
    _wasSignedIn = _auth!.isAuthenticated;
    // Cold start from a /gift/<code> or /promo/<id> link.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Cold start from a friend's /invite/<code> link.
      final invite = await PendingInvite.peek();
      if (invite != null) _openInvite(invite);
      final code = await PendingGift.consume();
      if (code != null) _openGift(code);
      final promo = await PendingPromo.consume();
      if (promo != null) _openPromo(promo);
      final push = PushService.instance?.takeInitial();
      if (push != null) _openPushTarget(push);
      _syncPushToken();
      _checkReceivedGifts();
    });
  }

  @override
  void dispose() {
    PendingGift.incoming.removeListener(_onGiftLink);
    PendingInvite.incoming.removeListener(_onInviteLink);
    _auth?.removeListener(_onAuthChanged);
    PendingPromo.incoming.removeListener(_onPromoLink);
    PushService.incoming.removeListener(_onPushTap);
    TabRequests.catalog.removeListener(_onCatalogRequest);
    _pushSub?.cancel();
    _catalogHeroes.dispose();
    super.dispose();
  }

  void _onGiftLink() {
    final code = PendingGift.incoming.value;
    if (code == null) return;
    PendingGift.incoming.value = null;
    PendingGift.consume();
    _openGift(code);
  }

  void _onInviteLink() {
    final code = PendingInvite.incoming.value;
    if (code == null) return;
    PendingInvite.incoming.value = null;
    _openInvite(code);
  }

  bool _inviteOpen = false;

  AuthProvider? _auth;
  bool _wasSignedIn = false;

  /// Just signed in (or registered): a gift bought for this number shows up
  /// even if the SMS link was lost.
  void _onAuthChanged() {
    final now = _auth?.isAuthenticated ?? false;
    if (now && !_wasSignedIn) _checkReceivedGifts();
    _wasSignedIn = now;
  }

  static const _seenGiftsPref = 'received_gifts_seen';
  bool _checkingGifts = false;

  /// Shows «Вам подарок» once for each certificate not seen yet; unclaimed
  /// ones stay under «Вам подарили» on the certificate screen.
  Future<void> _checkReceivedGifts() async {
    if (_checkingGifts || !AppConfig.walletVisible) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) return;
    _checkingGifts = true;
    try {
      final token = await auth.getAccessToken();
      if (token == null || !mounted) return;
      final gifts = await WalletApi().getReceivedGifts(token);
      if (gifts.isEmpty || !mounted) return;
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getStringList(_seenGiftsPref) ?? const [];
      final fresh = gifts.where((g) => !seen.contains(g.id)).firstOrNull;
      if (fresh == null || !mounted) return;
      await prefs.setStringList(_seenGiftsPref, [...seen, fresh.id]);
      if (!mounted) return;
      _push(ReceivedGiftScreen(gift: fresh));
    } catch (_) {
      // A gift is never lost: it waits under «Вам подарили».
    } finally {
      _checkingGifts = false;
    }
  }

  /// `gift_received` push: that gift (or the first unclaimed one); already
  /// claimed or not found → the certificate screen.
  Future<void> _openReceivedGift(String? id) async {
    if (!AppConfig.walletVisible) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) {
      _push(const GiftCardScreen());
      return;
    }
    List<ReceivedGift> gifts = const [];
    try {
      final token = await auth.getAccessToken();
      if (token != null) gifts = await WalletApi().getReceivedGifts(token);
    } catch (_) {}
    if (!mounted) return;
    final gift =
        gifts.where((g) => id == null || g.id == id).firstOrNull;
    _push(
      gift != null ? ReceivedGiftScreen(gift: gift) : const GiftCardScreen(),
    );
  }

  /// `/invite/<code>`: a newcomer sees the welcome and signs up (the code is
  /// applied after OTP). A signed-in customer is told the invite is for new
  /// customers.
  Future<void> _openInvite(String code) async {
    final auth = context.read<AuthProvider>();
    // The session may still be restoring on a cold start.
    for (var i = 0; i < 50 && auth.state == AuthState.unknown; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
    }
    if (!mounted || _inviteOpen) return;
    if (auth.isAuthenticated) {
      await PendingInvite.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Приглашение — для новых покупателей. Вы уже с нами: '
            'приглашайте друзей в профиле.',
          ),
        ),
      );
      return;
    }
    _inviteOpen = true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => InviteWelcomeScreen(code: code)),
    );
    _inviteOpen = false;
  }

  void _onPromoLink() {
    final id = PendingPromo.incoming.value;
    if (id == null) return;
    PendingPromo.incoming.value = null;
    PendingPromo.consume();
    _openPromo(id);
  }

  StreamSubscription<PushMessage>? _pushSub;

  /// Signed in from an earlier launch: make sure the server has this
  /// phone's push token (it rotates, and the server keeps it 90 days).
  Future<void> _syncPushToken() async {
    final push = PushService.instance;
    if (push == null || !mounted) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) return;
    final token = await auth.getAccessToken();
    if (token != null) await push.signedIn(token);
  }

  void _onPushTap() {
    final target = PushService.incoming.value;
    if (target == null) return;
    PushService.incoming.value = null;
    _openPushTarget(target);
  }

  /// A push while the app is open: banner + fresh notification feed.
  Future<void> _onForegroundPush(PushMessage m) async {
    if (!mounted) return;
    final target = m.target;
    if (target is ReferralBonusTarget) {
      _openPushTarget(target);
    } else {
      showPushBanner(context, m, onOpen: () => _openPushTarget(target));
    }
    final auth = context.read<AuthProvider>();
    final feed = context.read<NotificationsProvider>();
    final token = await auth.getAccessToken();
    if (token != null) await feed.load(token);
  }

  /// A tapped push: the order, certificate, giveaway / promotion, wallet,
  /// or else the notifications feed.
  void _openPushTarget(PushTarget target) {
    if (!mounted) return;
    switch (target) {
      case GiftTarget(:final code):
        _openGift(code);
      case PromoTarget(:final id):
        _openPromo(id);
      case OrderTarget():
        _openOrder(target);
      case ReceivedGiftTarget(:final id):
        _openReceivedGift(id);
      case ReferralBonusTarget(:final amount, :final friendName):
        showRewardCelebration(
          context,
          amount: amount,
          title: 'Бонус за друга',
          subtitle:
              '${friendName ?? 'Ваш друг'}: первый заказ оплачен. YoCoin уже '
              'на вашем счёте — спасибо, что делитесь заботой!',
        );
      case WalletTarget() when AppConfig.walletVisible:
        _push(const WalletScreen());
      case WalletTarget():
      case FeedTarget():
        _push(const NotificationsScreen());
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _openOrder(OrderTarget t) async {
    final auth = context.read<AuthProvider>();
    final orders = context.read<OrdersProvider>();
    if (auth.isAuthenticated && orders.orders.isEmpty && !orders.loading) {
      await orders.fetchOrders(auth);
      if (!mounted) return;
    }
    OrderSummary? found;
    for (final o in orders.orders) {
      if ((t.id != null && o.id == t.id) ||
          (t.number != null && o.orderNumber == t.number)) {
        found = o;
      }
    }
    final order = found;
    _push(order != null ? OrderDetailScreen(order: order) : const OrdersScreen());
  }

  /// `/promo/<id>`: a giveaway opens the giveaway screen (tickets,
  /// countdown), anything else the promotion page — which also shows
  /// «не найдено» / retry when the banner can't be loaded.
  Future<void> _openPromo(String id) async {
    var giveaway = false;
    if (AppConfig.giveawaysVisible) {
      try {
        final banner = await context.read<MarketProvider>().getBannerById(id);
        giveaway = banner['promo_type'] == 'giveaway';
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => giveaway
            ? GiveawayScreen(id: id)
            : PromotionDetailScreen(bannerId: id),
      ),
    );
  }

  /// `/gift/<code>`: the certificate screen with the activation sheet open.
  void _openGift(String code) {
    if (!mounted || !AppConfig.walletVisible) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GiftCardScreen(initialCode: code)),
    );
  }

  /// The Catalog tab has its own Navigator, so a category or search opened
  /// in it keeps the bottom bar visible and supports swipe/back to the grid.
  final _catalogNav = GlobalKey<NavigatorState>();

  /// Nested navigators need their own controller for photo Hero flights.
  final _catalogHeroes = HeroController();

  /// A pushed page (the giveaway's «Выбрать товары») asked for the Catalog.
  void _onCatalogRequest() {
    if (mounted) _openInCatalog();
  }

  /// Switch to the Catalog tab at its root, then optionally push [page].
  void _openInCatalog([Widget? page]) {
    setState(() => _currentIndex = _catalogTab);
    final nav = _catalogNav.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    if (page != null) nav.push(MaterialPageRoute(builder: (_) => page));
  }

  /// Home category tile / section «Все»: a category opens its own screen;
  /// 'All' opens every product.
  void _openCategoryByName(MarketProvider market, String name) {
    if (name == 'All') {
      market
        ..setSelectedCategory('All')
        ..setSearchQuery('')
        ..loadProducts();
      _openInCatalog(const ProductCatalogScreen());
      return;
    }
    final category = market.categoryObjects
        .where((c) => c.name == name)
        .firstOrNull;
    if (category != null) {
      _openInCatalog(CategoryProductsScreen(category: category));
    } else {
      market
        ..setSelectedCategory(name)
        ..loadProducts();
      _openInCatalog(const ProductCatalogScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final marketProvider = Provider.of<MarketProvider>(context);
    final cartCount = marketProvider.cartItemCount;
    final favCount = context.watch<WishlistProvider>().count;
    // Tab order from the client's YO market design:
    // Главная · Каталог · Избранное · Корзина · Профиль.
    const cartTab = 3;
    final screens = [
      CatalogScreen(
        onCategorySelected: (category) =>
            _openCategoryByName(marketProvider, category),
        onAllCategories: () => _openInCatalog(),
        onSectionSeeAll: (section) =>
            _openInCatalog(HomeSectionScreen(section: section)),
        // Home already put the query into MarketProvider.
        onSearchSubmitted: () => _openInCatalog(const ProductCatalogScreen()),
        onCartTapped: () => setState(() => _currentIndex = cartTab),
      ),
      NavigatorPopHandler(
        // System back pops inside the Catalog tab only while it is visible.
        enabled: _currentIndex == _catalogTab,
        onPopWithResult: (_) => _catalogNav.currentState?.maybePop(),
        child: Navigator(
          key: _catalogNav,
          observers: [_catalogHeroes],
          onGenerateRoute: (settings) => MaterialPageRoute(
            settings: settings,
            builder: (_) => const CategoriesScreen(),
          ),
        ),
      ),
      FavoritesScreen(onGoToCatalog: () => _openInCatalog()),
      CartScreen(onGoToCatalog: () => _openInCatalog()),
      const ProfileScreen(),
    ];

    // Not extendBody: every tab keeps its full height; the floating bar sits
    // on the warm page colour below the content.
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: IndexedStack(index: _currentIndex, children: screens),
      bottomNavigationBar: YoBottomNav(
        currentIndex: _currentIndex,
        onSelected: (index) {
          // Tapping the active Catalog tab returns to the category grid.
          if (index == _catalogTab && _currentIndex == _catalogTab) {
            _catalogNav.currentState?.popUntil((r) => r.isFirst);
          }
          setState(() => _currentIndex = index);
        },
        items: [
          const YoNavItem(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: 'Главная',
          ),
          const YoNavItem(
            icon: Icons.grid_view_outlined,
            selectedIcon: Icons.grid_view_rounded,
            label: 'Каталог',
          ),
          YoNavItem(
            icon: Icons.favorite_border_rounded,
            selectedIcon: Icons.favorite_rounded,
            label: 'Избранное',
            badgeCount: favCount,
          ),
          YoNavItem(
            icon: Icons.shopping_cart_outlined,
            selectedIcon: Icons.shopping_cart_rounded,
            label: 'Корзина',
            badgeCount: cartCount,
            anchorKey: CartFlight.target,
            bounceBadge: true,
          ),
          const YoNavItem(
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: 'Профиль',
          ),
        ],
      ),
    );
  }
}
