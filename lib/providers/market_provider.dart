import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/banner_item.dart';
import '../models/cart_item.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/catalog_api.dart';
import '../utils/dio_error.dart';
import '../services/loyalty_api.dart';

typedef HomeInfo = ({int? maxCashbackPercent, int? freeDeliveryFrom});
typedef HomeInfoLoader = Future<HomeInfo> Function();

class MarketProvider with ChangeNotifier {
  MarketProvider({
    CatalogDataSource? catalogDataSource,
    HomeInfoLoader? homeInfoLoader,
  }) : _catalogDataSource = catalogDataSource ?? CatalogApi(),
       _homeInfoLoader = homeInfoLoader ?? _defaultHomeInfo {
    _loadCart();
    _loadLastSeen();
  }

  final CatalogDataSource _catalogDataSource;
  final HomeInfoLoader _homeInfoLoader;

  // ── Home info tiles (loyalty rules + delivery settings) ─────────────────────
  int? _maxCashbackPercent;
  int? _freeDeliveryFrom;

  /// «Кэшбэк до N%» — null until loaded (the tile then hides the number).
  int? get maxCashbackPercent => _maxCashbackPercent;

  /// «Бесплатная доставка от N ₸» — null until loaded.
  int? get freeDeliveryFrom => _freeDeliveryFrom;

  Future<void> loadHomeInfo() async {
    final info = await _homeInfoLoader();
    _maxCashbackPercent = info.maxCashbackPercent ?? _maxCashbackPercent;
    _freeDeliveryFrom = info.freeDeliveryFrom ?? _freeDeliveryFrom;
    notifyListeners();
  }

  /// Production source of the Home info cards.
  ///
  /// - Cashback: the programme maximum = the highest tier percent of the
  ///   **real** `GET /loyalty/rules` (independent of `MOCK_LOYALTY`, which
  ///   only drives the not-yet-shipped monthly-cashback screens).
  /// - Free delivery: no number. The backend has three different thresholds
  ///   (`/settings/delivery`, `app_settings.delivery_free_threshold` used by
  ///   checkout, and per-tier values), so none is confirmed for a given
  ///   shopper; the card links to the delivery terms instead.
  static Future<HomeInfo> _defaultHomeInfo() async {
    int? pct;
    try {
      pct = (await HttpLoyaltyApi().getRules()).maxPercent;
    } catch (_) {}
    return (maxCashbackPercent: pct, freeDeliveryFrom: null);
  }

  static const int _pageSize = 50;
  static const String _cartKey = 'cart_v1';
  static const String _lastSeenKey = 'last_seen_v1';
  static const int _lastSeenMax = 10;

  List<Product> _products = const [];
  List<ProductCategory> _catalogCategories = const [];
  bool _catalogLoading = false;
  String? _catalogError;
  int _requestVersion = 0;

  int _loadedOffset = 0;
  bool _hasMore = false;
  bool _isLoadingMore = false;

  List<Product> get products => List.unmodifiable(_products);
  bool get catalogLoading => _catalogLoading;
  String? get catalogError => _catalogError;
  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;

  List<String> get categories => [
    'All',
    ..._catalogCategories.map((category) => category.name).toSet(),
  ];

  List<ProductCategory> get categoryObjects =>
      List.unmodifiable(_catalogCategories);

  List<ProductCategory> get homeCategoryObjects =>
      List.unmodifiable(_catalogCategories.where((c) => c.setHome).toList());

  String _selectedCategory = 'All';
  String get selectedCategory => _selectedCategory;

  void setSelectedCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  List<Product> get filteredProducts => _products;

  List<Product> _featuredProducts = const [];
  bool _featuredLoading = false;
  List<Product> get featuredProducts => List.unmodifiable(_featuredProducts);
  bool get featuredLoading => _featuredLoading;

  List<Product> _bestSellerProducts = const [];
  bool _bestSellersLoading = false;
  List<Product> get bestSellerProducts =>
      List.unmodifiable(_bestSellerProducts);
  bool get bestSellersLoading => _bestSellersLoading;

  List<Product> _newArrivalProducts = const [];
  bool _newArrivalsLoading = false;
  List<Product> get newArrivalProducts =>
      List.unmodifiable(_newArrivalProducts);
  bool get newArrivalsLoading => _newArrivalsLoading;

  List<BannerItem> _banners = const [];
  bool _bannersLoading = false;
  List<BannerItem> get banners => List.unmodifiable(_banners);
  bool get bannersLoading => _bannersLoading;

  // ── Last seen ─────────────────────────────────────────────────────────────
  final List<Product> _lastSeenProducts = [];
  List<Product> get lastSeenProducts => List.unmodifiable(_lastSeenProducts);

  Future<void> loadFeatured() async {
    _featuredLoading = true;
    notifyListeners();
    try {
      _featuredProducts = await _catalogDataSource.getProducts(
        limit: homeRowLimit,
      );
    } catch (_) {}
    _featuredLoading = false;
    notifyListeners();
  }

  Future<void> loadBestSellers() async {
    _bestSellersLoading = true;
    notifyListeners();
    try {
      _bestSellerProducts = await _catalogDataSource.getProducts(
        limit: homeRowLimit,
        sort: 'sales',
      );
    } catch (_) {
      _bestSellerProducts = const [];
    }
    _bestSellersLoading = false;
    notifyListeners();
  }

  Future<void> loadNewArrivals() async {
    _newArrivalsLoading = true;
    notifyListeners();
    try {
      _newArrivalProducts = await _catalogDataSource.getProducts(
        limit: homeRowLimit,
        sort: 'new',
      );
    } catch (_) {
      _newArrivalProducts = const [];
    }
    _newArrivalsLoading = false;
    notifyListeners();
  }

  void recordView(Product product) {
    _lastSeenProducts.removeWhere((p) => p.id == product.id);
    _lastSeenProducts.insert(0, product);
    if (_lastSeenProducts.length > _lastSeenMax) {
      _lastSeenProducts.removeRange(_lastSeenMax, _lastSeenProducts.length);
    }
    notifyListeners();
    _saveLastSeen();
  }

  Future<void> _loadLastSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastSeenKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List<dynamic>;
      _lastSeenProducts.addAll(
        list.map((e) => Product.fromCartJson(e as Map<String, dynamic>)),
      );
      notifyListeners();
    } catch (_) {}
  }

  void _saveLastSeen() {
    SharedPreferences.getInstance()
        .then(
          (prefs) => prefs.setString(
            _lastSeenKey,
            jsonEncode(_lastSeenProducts.map((p) => p.toJson()).toList()),
          ),
        )
        .catchError((_) => false);
  }

  Future<Map<String, dynamic>> getBannerById(String id) =>
      _catalogDataSource.getBannerById(id);

  Future<({Product product, List<ProductVariant> variants})> getProductById(
    String id,
  ) => _catalogDataSource.getProductById(id);

  /// Products per Home row («Популярные», «Хиты продаж», «Новинки»).
  static const homeRowLimit = 10;

  /// Full list behind a Home row's «Все»: the same request as the row, in
  /// the backend's order for [sort] (`popular` / `sales` / `new`), without
  /// the row's limit. Throws on network error.
  Future<List<Product>> fetchSectionProducts(String sort) =>
      _catalogDataSource.getProducts(limit: 500, sort: sort);

  /// All active products of one category for the category screen, in the
  /// backend's popularity order. Sorting/filtering happens on the client
  /// (see CatalogQuery) until the API supports it. Throws on network error.
  Future<List<Product>> fetchCategoryProducts(String category) =>
      _catalogDataSource.getProducts(
        category: category,
        limit: 500,
        sort: 'popular',
      );

  /// Product for a banner CTA (`action_type: product`); null if unavailable.
  Future<Product?> fetchProductById(String id) async {
    try {
      return (await _catalogDataSource.getProductById(id)).product;
    } catch (_) {
      return null;
    }
  }

  Future<void> loadBanners() async {
    _bannersLoading = true;
    notifyListeners();
    try {
      _banners = await _catalogDataSource.getBanners();
    } catch (_) {
      _banners = const [];
    }
    _bannersLoading = false;
    notifyListeners();
  }

  Future<void> loadCatalog() async {
    final requestVersion = ++_requestVersion;
    _catalogLoading = true;
    _catalogError = null;
    _loadedOffset = 0;
    _hasMore = false;
    notifyListeners();

    try {
      final results = await Future.wait<dynamic>([
        _catalogDataSource.getCategories(),
        _catalogDataSource.getProducts(
          category: _apiCategory,
          search: _searchQuery,
          limit: _pageSize,
          offset: 0,
        ),
      ]);
      if (requestVersion != _requestVersion) return;
      _catalogCategories = results[0] as List<ProductCategory>;
      final page = results[1] as List<Product>;
      _products = page;
      _loadedOffset = page.length;
      _hasMore = page.length == _pageSize;
    } catch (e) {
      if (requestVersion != _requestVersion) return;
      _products = const [];
      _catalogError = networkErrorMessage(e);
      _hasMore = false;
    } finally {
      if (requestVersion == _requestVersion) {
        _catalogLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadProducts() async {
    final requestVersion = ++_requestVersion;
    _catalogLoading = true;
    _catalogError = null;
    _loadedOffset = 0;
    _hasMore = false;
    notifyListeners();

    try {
      final page = await _catalogDataSource.getProducts(
        category: _apiCategory,
        search: _searchQuery,
        limit: _pageSize,
        offset: 0,
      );
      if (requestVersion != _requestVersion) return;
      _products = page;
      _loadedOffset = page.length;
      _hasMore = page.length == _pageSize;
    } catch (e) {
      if (requestVersion != _requestVersion) return;
      _products = const [];
      _catalogError = networkErrorMessage(e);
      _hasMore = false;
    } finally {
      if (requestVersion == _requestVersion) {
        _catalogLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreProducts() async {
    if (_isLoadingMore || !_hasMore || _catalogLoading) return;
    _isLoadingMore = true;
    final requestVersion = _requestVersion;
    notifyListeners();

    try {
      final more = await _catalogDataSource.getProducts(
        category: _apiCategory,
        search: _searchQuery,
        limit: _pageSize,
        offset: _loadedOffset,
      );
      if (_requestVersion != requestVersion) return;
      // Deduplicate: discard any product_id already present in the current list.
      final existingIds = {for (final p in _products) p.id};
      final fresh = more.where((p) => !existingIds.contains(p.id)).toList();
      _products = [..._products, ...fresh];
      _loadedOffset += more.length;
      _hasMore = more.length == _pageSize;
    } catch (_) {
      // Existing products remain visible; user can scroll up and retry.
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  String? get _apiCategory =>
      _selectedCategory == 'All' ? null : _selectedCategory;

  Future<void> resetCatalogFilters() async {
    _searchQuery = '';
    _selectedCategory = 'All';
    await loadProducts();
  }

  Future<void> retryAll() async {
    await Future.wait([
      loadCatalog(),
      loadFeatured(),
      loadBanners(),
      loadBestSellers(),
      loadNewArrivals(),
    ]);
  }

  // ── Cart ──────────────────────────────────────────────────────────────────

  final Map<String, CartItem> _cartItems = {};

  List<CartItem> get cartItems => _cartItems.values.toList();

  int get cartItemCount =>
      _cartItems.values.fold(0, (sum, item) => sum + item.quantity);

  double get cartTotalAmount =>
      _cartItems.values.fold(0.0, (sum, item) => sum + item.totalPrice);

  /// Returns how many units of [product] the cart already holds.
  int cartQuantityFor(String productId) => _cartItems[productId]?.quantity ?? 0;

  void addToCart(Product product) {
    if (!product.inStock) return;
    final current = cartQuantityFor(product.id);
    if (current >= product.stockQuantity) return;
    if (_cartItems.containsKey(product.id)) {
      _cartItems[product.id]!.quantity += 1;
    } else {
      _cartItems[product.id] = CartItem(product: product);
    }
    notifyListeners();
    _saveCart();
  }

  void addToCartWithQty(Product product, int qty) {
    if (!product.inStock || qty <= 0) return;
    final current = cartQuantityFor(product.id);
    final allowed = (product.stockQuantity - current).clamp(0, qty);
    if (allowed <= 0) return;
    if (_cartItems.containsKey(product.id)) {
      _cartItems[product.id]!.quantity += allowed;
    } else {
      _cartItems[product.id] = CartItem(product: product, quantity: allowed);
    }
    notifyListeners();
    _saveCart();
  }

  void removeFromCart(String productId) {
    _cartItems.remove(productId);
    notifyListeners();
    _saveCart();
  }

  void updateQuantity(String productId, int quantity) {
    if (!_cartItems.containsKey(productId)) return;
    final item = _cartItems[productId]!;
    if (quantity <= 0) {
      _cartItems.remove(productId);
    } else {
      item.quantity = quantity.clamp(1, item.product.stockQuantity);
    }
    notifyListeners();
    _saveCart();
  }

  void clearCart() {
    _cartItems.clear();
    notifyListeners();
    _saveCart();
  }

  // Subtracts exactly the ordered quantities from the cart.
  // Items added to the cart during the request are preserved with the
  // remaining quantity (currentQty - orderedQty), keeping anything > 0.
  void clearOrderedItems(List<MapEntry<String, int>> snapshot) {
    var changed = false;
    for (final entry in snapshot) {
      final item = _cartItems[entry.key];
      if (item == null) continue;
      if (item.quantity <= entry.value) {
        _cartItems.remove(entry.key);
      } else {
        item.quantity -= entry.value;
      }
      changed = true;
    }
    if (changed) {
      notifyListeners();
      _saveCart();
    }
  }

  Future<void> _loadCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cartKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List<dynamic>;
      final loaded = <String, CartItem>{};
      for (final entry in list) {
        final item = CartItem.fromJson(entry as Map<String, dynamic>);
        if (item.product.id.isNotEmpty) {
          loaded[item.product.id] = item;
        }
      }
      if (loaded.isNotEmpty) {
        _cartItems.addAll(loaded);
        notifyListeners();
      }
    } catch (_) {
      // SharedPreferences unavailable (test env) or data corrupted — start fresh
    }
  }

  void _saveCart() {
    SharedPreferences.getInstance()
        .then(
          (prefs) => prefs.setString(
            _cartKey,
            jsonEncode(_cartItems.values.map((i) => i.toJson()).toList()),
          ),
        )
        .catchError((_) => false);
  }

  // ── Favourites ────────────────────────────────────────────────────────────

  final Set<String> _wishlistIds = {};

  Set<String> get wishlistIds => _wishlistIds;
  bool isFavorite(String productId) => _wishlistIds.contains(productId);

  void toggleFavorite(String productId) {
    if (_wishlistIds.contains(productId)) {
      _wishlistIds.remove(productId);
    } else {
      _wishlistIds.add(productId);
    }
    notifyListeners();
  }

  List<Product> get favoriteProducts =>
      _products.where((product) => _wishlistIds.contains(product.id)).toList();
}
