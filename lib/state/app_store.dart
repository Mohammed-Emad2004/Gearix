import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_exception.dart';
import '../data/repositories/checkout_repository.dart';
import '../data/repositories/orders_repository.dart';
import '../data/repositories/refunds_repository.dart';
import '../data/repositories/admin_dashboard_repository.dart';
import '../data/mock_products.dart';
import '../data/mock_reviews.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/recommendation_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/dto/auth_dto.dart';
import '../models/address.dart';
import '../models/cart_line.dart';
import '../models/product.dart';
import '../models/product_recommendation.dart';
import '../models/review.dart';
import '../l10n/generated/app_localizations_ar.dart';

class AppStore extends ChangeNotifier {
  AppStore({
    List<Product> products = mockProducts,
    this.checkout,
    this.orders,
    this.refunds,
    this.adminDashboard,
    ProductRepository? productRepository,
    RecommendationRepository? recommendationRepository,
    AuthRepository? authRepository,
    ExternalCredentialProvider? externalCredentialProvider,
    ProductCategory? initialCategory,
    bool enablePersistence = true,
  }) : _products = List<Product>.of(products),
       _productRepository = productRepository,
       // Keep the public named constructor argument available to callers.
       // ignore: prefer_initializing_formals
       _recommendationRepository = recommendationRepository,
       // Keep dependency constructor parameter names stable for composition/tests.
       // ignore: prefer_initializing_formals
       _authRepository = authRepository,
       // ignore: prefer_initializing_formals
       _externalCredentialProvider = externalCredentialProvider,
       // Keep the public constructor name stable for existing callers.
       // ignore: prefer_initializing_formals
       _enablePersistence = enablePersistence,
       _selectedCategory = initialCategory {
    _reviews.addAll(getInitialMockReviews());
    _isHydrated = !_enablePersistence;
    _productsLoaded = productRepository == null;
    _hydration = _enablePersistence ? _loadPersistedData() : Future.value();
  }

  static const String _prefCartKey = 'gearix_cart_v1';
  static const String _prefFavoritesKey = 'gearix_favorites_v1';
  static const String _prefThemeKey = 'gearix_theme_mode_v1';
  static const String _prefOnboardingKey = 'gearix_onboarding_completed_v1';
  static const String _prefAddressesKey = 'gearix_addresses_v1';
  static const String _prefLocaleKey = 'gearix_locale_v1';

  final CheckoutRepository? checkout;
  final OrdersRepository? orders;
  final RefundsRepository? refunds;
  final AdminDashboardRepository? adminDashboard;

  // Invalidate screens and in-flight history loads even on same-account re-login.
  Object _orderScope = Object();
  Object? get orderScope => isAuthenticated ? _orderScope : null;

  final List<Product> _products;
  final ProductRepository? _productRepository;
  final RecommendationRepository? _recommendationRepository;
  final AuthRepository? _authRepository;
  final ExternalCredentialProvider? _externalCredentialProvider;
  final Map<_RecommendationKey, RecommendationState> _recommendationStates = {};
  final Map<_RecommendationKey, Future<void>> _recommendationRequests = {};
  final Map<_RecommendationKey, DateTime> _recommendationLoadedAt = {};
  final bool _enablePersistence;
  final Set<String> _favoriteIds = <String>{};
  final Map<String, int> _cartQuantities = <String, int>{};
  final Map<String, int> _unresolvedPersistedCart = <String, int>{};
  final List<Review> _reviews = <Review>[];
  final List<AddressItem> _addresses = [
    AddressItem(
      id: 'addr-1',
      label: 'Home',
      recipientName: 'Gearix Customer',
      phone: '+20 100 000 0000',
      street: '12 Technology Street, Apt 4B',
      city: 'New Cairo',
      governorate: 'Cairo',
      isDefault: true,
    ),
    AddressItem(
      id: 'addr-2',
      label: 'Office',
      recipientName: 'Gearix Customer (Work)',
      phone: '+20 102 333 4444',
      street: 'Building 4, Smart Village',
      city: '6th of October',
      governorate: 'Giza',
    ),
  ];
  late final Future<void> _hydration;

  ThemeMode _themeMode = ThemeMode.system;
  Locale? _locale;
  bool _onboardingCompleted = false;
  bool _isHydrated = false;
  bool _isLoadingProducts = false;
  bool _productsLoaded = false;
  String? _productsError;
  Future<void>? _productsRequest;
  String _searchQuery = '';
  ProductCategory? _selectedCategory;
  ProductSort _selectedSort = ProductSort.featured;
  RangeValues? _priceRange;
  bool _onlyInStock = false;
  bool _storeDisposed = false;
  AuthenticationStatus _authenticationStatus =
      AuthenticationStatus.unauthenticated;
  AuthSession? _session;
  AuthSession? get _authSession => _session;
  set _authSession(AuthSession? value) {
    _session = value;
    _orderScope = Object();
  }

  String? _authenticationError;
  Future<void>? _authenticationRequest;
  AuthIdentity? _adminIdentity;

  String? _appliedPromoCode;
  double _promoDiscountAmount = 0.0;

  ThemeMode get themeMode => _themeMode;
  Locale? get locale => _locale;
  bool get isLoadingProducts => _isLoadingProducts;
  bool get productsLoaded => _productsLoaded;
  String? get productsError => _productsError;
  AuthenticationStatus get authenticationStatus => _authenticationStatus;
  bool get isAuthenticated =>
      _authenticationStatus == AuthenticationStatus.authenticated;
  bool get isAuthenticating =>
      _authenticationStatus == AuthenticationStatus.authenticating;
  String? get authenticationError => _authenticationError;
  String? get authenticatedEmail => _authSession?.email;
  AuthIdentity? get adminIdentity => _adminIdentity;
  bool get canAccessAdminDashboard =>
      isAuthenticated && (_adminIdentity?.canAccessAdminDashboard ?? false);
  bool get canWriteRefunds =>
      isAuthenticated && (_adminIdentity?.canWriteRefunds ?? false);
  bool get canManageCatalog =>
      isAuthenticated && (_adminIdentity?.canManageCatalog ?? false);
  bool get isRemoteCatalog => _productRepository != null;

  RecommendationState recommendationsFor(
    int productId,
    RecommendationTrack track,
  ) =>
      _recommendationStates[_RecommendationKey(productId, track)] ??
      const RecommendationState();

  Future<void> loadRecommendations(int productId, RecommendationTrack track) =>
      _loadRecommendations(productId, track, force: false);

  Future<void> retryRecommendations(int productId, RecommendationTrack track) =>
      _loadRecommendations(productId, track, force: true);

  Future<void> _loadRecommendations(
    int productId,
    RecommendationTrack track, {
    required bool force,
  }) {
    if (_storeDisposed || productId <= 0 || _recommendationRepository == null) {
      return Future.value();
    }
    final key = _RecommendationKey(productId, track);
    final pending = _recommendationRequests[key];
    if (pending != null) return pending;
    final previous = _recommendationStates[key] ?? const RecommendationState();
    final loadedAt = _recommendationLoadedAt[key];
    if (previous.hasLoaded &&
        !force &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < const Duration(minutes: 5)) {
      return Future.value();
    }
    final completer = Completer<void>();
    final request = completer.future;
    _recommendationRequests[key] = request;
    _recommendationStates[key] = RecommendationState(
      isLoading: true,
      items: previous.items,
    );
    notifyListeners();
    _fetchRecommendations(key).whenComplete(() {
      if (identical(_recommendationRequests[key], request)) {
        _recommendationRequests.remove(key);
      }
      completer.complete();
    });
    return request;
  }

  Future<void> _fetchRecommendations(_RecommendationKey key) async {
    try {
      final items = await _recommendationRepository!.getRecommendations(
        productId: key.productId,
        track: key.track,
      );
      if (_storeDisposed) return;
      _recommendationStates[key] = RecommendationState(
        hasLoaded: true,
        items: items,
      );
      _recommendationLoadedAt[key] = DateTime.now();
    } on ApiException catch (error) {
      if (_storeDisposed) return;
      _recommendationLoadedAt.remove(key);
      _recommendationStates[key] = RecommendationState(
        hasLoaded: false,
        items: const [],
        error: error.message,
      );
    } catch (_) {
      if (_storeDisposed) return;
      _recommendationLoadedAt.remove(key);
      _recommendationStates[key] = const RecommendationState(
        error: 'Recommendations could not be loaded. Please retry.',
      );
    } finally {
      if (!_storeDisposed) notifyListeners();
    }
  }

  Future<void> loadProducts() => _loadProducts(force: false);

  Future<void> restoreAuthenticationSession() async {
    final repository = _authRepository;
    if (repository == null || _storeDisposed) return;
    try {
      _authSession = await repository.restoreSession();
      _authenticationStatus = _authSession == null
          ? AuthenticationStatus.unauthenticated
          : AuthenticationStatus.authenticated;
      if (_authSession != null) {
        await refreshIdentity();
      } else {
        _adminIdentity = null;
      }
    } catch (_) {
      _authSession = null;
      _adminIdentity = null;
      _authenticationStatus = AuthenticationStatus.unauthenticated;
    }
    if (!_storeDisposed) notifyListeners();
  }

  Future<void> refreshIdentity() async {
    final repo = _authRepository;
    if (repo is! AuthIdentityRepository ||
        _authSession == null ||
        _storeDisposed) {
      _adminIdentity = null;
      return;
    }
    try {
      _adminIdentity = await (repo as AuthIdentityRepository).getIdentity();
    } on ApiHttpException catch (e) {
        if (e.statusCode == 401) {
          await logout();
          return;
        }
        _adminIdentity = null;
    } catch (_) {
      _adminIdentity = null;
    }
    if (!_storeDisposed) notifyListeners();
  }

  Future<bool> login(String email, String password) =>
      _runAuthentication(() async {
        _authSession = await _requiredAuthRepository.login(email, password);
        _authenticationStatus = AuthenticationStatus.authenticated;
        await refreshIdentity();
      });

  Future<bool> register(RegisterRequest request) =>
      _runAuthentication(() async {
        await _requiredAuthRepository.register(request);
        _authenticationStatus = AuthenticationStatus.unauthenticated;
      }, keepUnauthenticated: true);

  Future<bool> signInWithProvider(ExternalAuthProvider provider) async {
    final credentialProvider = _externalCredentialProvider;
    if (credentialProvider == null) {
      _authenticationError = 'Social sign-in is not configured for this build.';
      notifyListeners();
      return false;
    }
    return _runAuthentication(() async {
      final credential = await credentialProvider.getCredential(provider);
      if (credential == null) throw const _AuthenticationCancelled();
      _authSession = await _requiredAuthRepository.externalLogin(
        provider,
        credential,
      );
      _authenticationStatus = AuthenticationStatus.authenticated;
      await refreshIdentity();
    });
  }

  AuthRepository get _requiredAuthRepository =>
      _authRepository ??
      (throw StateError('Authentication API is not configured.'));

  Future<bool> _runAuthentication(
    Future<void> Function() action, {
    bool keepUnauthenticated = false,
  }) async {
    if (_authenticationRequest != null || _storeDisposed) return false;
    final completer = Completer<bool>();
    final request = Completer<void>();
    _authenticationRequest = request.future;
    _authenticationError = null;
    _authenticationStatus = AuthenticationStatus.authenticating;
    notifyListeners();
    try {
      await action();
      if (!_storeDisposed && !keepUnauthenticated) {
        _authenticationStatus = AuthenticationStatus.authenticated;
      }
      completer.complete(true);
    } on _AuthenticationCancelled {
      _authenticationStatus = AuthenticationStatus.unauthenticated;
      completer.complete(false);
    } catch (error) {
      _authSession = null;
      _adminIdentity = null;
      _authenticationStatus = AuthenticationStatus.unauthenticated;
      _authenticationError = _safeAuthMessage(error);
      completer.complete(false);
    } finally {
      if (identical(_authenticationRequest, request.future)) {
        _authenticationRequest = null;
      }
      request.complete();
      if (!_storeDisposed) notifyListeners();
    }
    return completer.future;
  }

  String _safeAuthMessage(Object error) {
    if (error is ApiTimeoutException) return 'timeout';
    if (error is ApiNetworkException) return 'networkFailure';
    if (error is ApiHttpException) {
      if (error.statusCode == 401) return 'invalidCredentials';
      if (error.statusCode == 409) return 'duplicateAccount';
      if (error.statusCode == 400) {
        final message = error.message.toLowerCase();
        if (message.contains('already taken') ||
            message.contains('already exists')) {
          return 'duplicateAccount';
        }
        return 'serverValidation';
      }
      if (error.statusCode == 503 || error.statusCode == 404) {
        return 'providerUnavailable';
      }
      return 'requestFailure';
    }
    if (error is AuthProviderUnavailableException) {
      return 'providerUnavailable';
    }
    return 'requestFailure';
  }

  Future<void> logout() async {
    try {
      await _authRepository?.logout();
    } finally {
      _authSession = null;
      _adminIdentity = null;
      _authenticationError = null;
      _authenticationStatus = AuthenticationStatus.unauthenticated;
      if (!_storeDisposed) notifyListeners();
    }
  }

  Future<void> handleUnauthorizedSession() async {
    await logout();
  }

  Future<void> retryLoadProducts() => _loadProducts(force: true);

  Future<Product> getProductById(String rawId) async {
    final id = int.tryParse(rawId);
    if (id == null || id <= 0) {
      throw const ApiContractException(
        'The product ID must be a positive integer.',
      );
    }
    final repository = _productRepository;
    if (repository != null) {
      final product = await repository.getProductById(id);
      if (_storeDisposed) return product;
      final index = _products.indexWhere((item) => item.id == product.id);
      if (index < 0) {
        _products.add(product);
      } else {
        _products[index] = product;
      }
      _reconcilePersistedCart();
      notifyListeners();
      return product;
    }

    final product = _productById(id.toString());
    if (product == null) {
      throw const ApiContractException('The requested product was not found.');
    }
    return product;
  }

  Future<void> _loadProducts({required bool force}) {
    if (_storeDisposed) return Future.value();
    final repository = _productRepository;
    if (repository == null) return Future.value();
    if (_productsRequest != null) return _productsRequest!;
    if (_productsLoaded && !force) return Future.value();

    final request = _fetchProducts(repository);
    _productsRequest = request;
    return request.whenComplete(() {
      if (identical(_productsRequest, request)) _productsRequest = null;
    });
  }

  Future<void> _fetchProducts(ProductRepository repository) async {
    _isLoadingProducts = true;
    _productsError = null;
    notifyListeners();
    try {
      final loaded = await repository.getProducts();
      if (_storeDisposed) return;
      _products
        ..clear()
        ..addAll(loaded);
      _reconcilePersistedCart();
      _productsLoaded = true;
    } on ApiException catch (error) {
      _productsError = error.message;
    } catch (_) {
      _productsError = 'The catalog could not be loaded. Please retry.';
    } finally {
      _isLoadingProducts = false;
      if (!_storeDisposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _storeDisposed = true;
    super.dispose();
  }

  void _reconcilePersistedCart() {
    final resolvedKeys = <String>[];
    for (final entry in _unresolvedPersistedCart.entries) {
      final product = _productById(entry.key);
      if (product == null) continue;
      if (product.isInStock) {
        _cartQuantities[entry.key] = entry.value.clamp(1, product.stockCount);
      }
      resolvedKeys.add(entry.key);
    }
    for (final key in resolvedKeys) {
      _unresolvedPersistedCart.remove(key);
    }
  }

  Future<void> setLocale(Locale? locale) async {
    if (locale != null && !const ['ar', 'en'].contains(locale.languageCode)) {
      return;
    }
    final selected = locale == null ? null : Locale(locale.languageCode);
    if (_locale == selected) return;
    _locale = selected;
    notifyListeners();
    if (!_enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (selected == null) {
        await prefs.remove(_prefLocaleKey);
      } else {
        await prefs.setString(_prefLocaleKey, selected.languageCode);
      }
    } catch (_) {
      // Keep the selected language for this session when storage is unavailable.
    }
  }

  bool get onboardingCompleted => _onboardingCompleted;
  bool get isHydrated => _isHydrated;
  UnmodifiableListView<AddressItem> get addresses =>
      UnmodifiableListView(_addresses);
  AddressItem? get defaultAddress =>
      _addresses.where((address) => address.isDefault).firstOrNull;
  Future<void> get hydrated => _hydration;
  UnmodifiableListView<Product> get products => UnmodifiableListView(_products);
  String get searchQuery => _searchQuery;
  ProductCategory? get selectedCategory => _selectedCategory;
  ProductSort get selectedSort => _selectedSort;
  bool get onlyInStock => _onlyInStock;
  String? get appliedPromoCode => _appliedPromoCode;
  double get promoDiscountAmount => _promoDiscountAmount;

  double get catalogMinPrice => _products.isEmpty
      ? 0
      : _products
            .map((product) => product.price)
            .reduce((a, b) => a < b ? a : b);

  double get catalogMaxPrice => _products.isEmpty
      ? 0
      : _products
            .map((product) => product.price)
            .reduce((a, b) => a > b ? a : b);

  RangeValues get priceRange =>
      _priceRange ?? RangeValues(catalogMinPrice, catalogMaxPrice);

  bool get hasActiveFilters {
    final range = priceRange;
    return _selectedCategory != null ||
        _onlyInStock ||
        range.start > catalogMinPrice ||
        range.end < catalogMaxPrice ||
        _selectedSort != ProductSort.featured;
  }

  List<Product> get filteredProducts {
    final normalizedQuery = _normalizeCatalogSearch(_searchQuery);
    final range = priceRange;
    final result = _products.where((product) {
      if (_selectedCategory != null && product.category != _selectedCategory) {
        return false;
      }
      if (_onlyInStock && !product.isInStock) {
        return false;
      }
      if (product.price < range.start || product.price > range.end) {
        return false;
      }
      if (normalizedQuery.isNotEmpty) {
        final searchableText = _normalizeCatalogSearch(product.searchableText);
        final localizedCategory = _normalizeCatalogSearch(
          _arabicCategory(product.category),
        );
        if (!searchableText.contains(normalizedQuery) &&
            !localizedCategory.contains(normalizedQuery)) {
          return false;
        }
      }
      return true;
    }).toList();

    switch (_selectedSort) {
      case ProductSort.featured:
        if (_productRepository != null) break;
        result.sort((a, b) {
          final featured = (b.featured ? 1 : 0).compareTo(a.featured ? 1 : 0);
          if (featured != 0) return featured;
          return b.rating.compareTo(a.rating);
        });
      case ProductSort.priceLowToHigh:
        result.sort((a, b) => a.price.compareTo(b.price));
      case ProductSort.priceHighToLow:
        result.sort((a, b) => b.price.compareTo(a.price));
      case ProductSort.rating:
        if (_productRepository != null) break;
        result.sort((a, b) => b.rating.compareTo(a.rating));
    }
    return result;
  }

  List<Product> get favoriteProducts =>
      _products.where((product) => isFavorite(product)).toList(growable: false);

  List<CartLine> get cartItems => _cartQuantities.entries
      .map((entry) {
        final product = _productById(entry.key);
        return product == null
            ? null
            : CartLine(product: product, quantity: entry.value);
      })
      .whereType<CartLine>()
      .toList(growable: false);

  int get cartItemCount =>
      _cartQuantities.values.fold(0, (total, quantity) => total + quantity);

  double get cartSubtotal =>
      cartItems.fold(0, (total, line) => total + line.subtotal);

  double get finalTotal =>
      (cartSubtotal - _promoDiscountAmount).clamp(0.0, double.infinity);

  void setSearchQuery(String value) {
    if (_searchQuery == value) return;
    _searchQuery = value;
    notifyListeners();
  }

  void selectCategory(ProductCategory? category) {
    if (_selectedCategory == category) return;
    _selectedCategory = category;
    notifyListeners();
  }

  void setSort(ProductSort sort) {
    if (_selectedSort == sort) return;
    _selectedSort = sort;
    notifyListeners();
  }

  void setPriceRange(RangeValues range) {
    final start = range.start
        .clamp(catalogMinPrice, catalogMaxPrice)
        .toDouble();
    final end = range.end.clamp(catalogMinPrice, catalogMaxPrice).toDouble();
    final nextRange = RangeValues(
      start < end ? start : end,
      end > start ? end : start,
    );
    if (_priceRange == nextRange) return;
    _priceRange = nextRange;
    notifyListeners();
  }

  void setOnlyInStock(bool value) {
    if (_onlyInStock == value) return;
    _onlyInStock = value;
    notifyListeners();
  }

  void resetFilters({bool keepCategory = false}) {
    _selectedSort = ProductSort.featured;
    _onlyInStock = false;
    _priceRange = null;
    if (!keepCategory) _selectedCategory = null;
    notifyListeners();
  }

  bool isFavorite(Product product) => _favoriteIds.contains(product.id);

  void toggleFavorite(Product product) {
    if (!_favoriteIds.add(product.id)) {
      _favoriteIds.remove(product.id);
    }
    _persistFavorites();
    notifyListeners();
  }

  int quantityFor(Product product) => _cartQuantities[product.id] ?? 0;

  bool addToCart(Product product, {int quantity = 1}) {
    if (!product.isInStock || quantity <= 0) return false;
    final current = quantityFor(product);
    final nextQuantity = (current + quantity).clamp(0, product.stockCount);
    if (nextQuantity == current) return false;
    _cartQuantities[product.id] = nextQuantity;
    _persistCart();
    notifyListeners();
    return true;
  }

  void incrementCartItem(Product product) => addToCart(product, quantity: 1);

  void decrementCartItem(Product product) {
    final current = quantityFor(product);
    if (current <= 1) {
      removeFromCart(product);
      return;
    }
    _cartQuantities[product.id] = current - 1;
    _persistCart();
    notifyListeners();
  }

  void updateQuantity(Product product, int quantity) {
    if (quantity <= 0) {
      removeFromCart(product);
      return;
    }
    if (!product.isInStock) return;
    final clamped = quantity.clamp(1, product.stockCount);
    _cartQuantities[product.id] = clamped;
    _persistCart();
    notifyListeners();
  }

  void removeFromCart(Product product) {
    if (_cartQuantities.remove(product.id) != null) {
      _persistCart();
      notifyListeners();
    }
  }

  void clearCart() {
    if (_cartQuantities.isEmpty) return;
    _cartQuantities.clear();
    _appliedPromoCode = null;
    _promoDiscountAmount = 0.0;
    _persistCart();
    notifyListeners();
  }

  bool applyPromoCode(String rawCode) {
    final code = rawCode.trim().toUpperCase();
    if (cartSubtotal <= 0) return false;

    if (code == 'GEARIX10') {
      _appliedPromoCode = '$code (10% OFF)';
      _promoDiscountAmount = (cartSubtotal * 0.10).roundToDouble();
      notifyListeners();
      return true;
    } else if (code == 'GEARIX15' || code == 'HARDWARE' || code == 'TECH15') {
      _appliedPromoCode = '$code (15% OFF)';
      _promoDiscountAmount = (cartSubtotal * 0.15).roundToDouble();
      notifyListeners();
      return true;
    } else if (code == 'SAVE1000') {
      _appliedPromoCode = 'SAVE1000 (-EGP 1,000)';
      _promoDiscountAmount = (cartSubtotal > 1000)
          ? 1000.0
          : cartSubtotal * 0.5;
      notifyListeners();
      return true;
    }
    return false;
  }

  void removePromoCode() {
    if (_appliedPromoCode == null) return;
    _appliedPromoCode = null;
    _promoDiscountAmount = 0.0;
    notifyListeners();
  }

  // --- REVIEWS SYSTEM ---
  List<Review> getReviewsForProduct(String productId) {
    return _reviews.where((r) => r.productId == productId).toList();
  }

  double getAverageRatingFor(Product product) {
    final list = getReviewsForProduct(product.id);
    if (list.isEmpty) return product.rating;
    final sum = list.fold<double>(0.0, (acc, r) => acc + r.rating);
    return double.parse((sum / list.length).toStringAsFixed(1));
  }

  int getReviewCountFor(Product product) {
    final list = getReviewsForProduct(product.id);
    if (list.isEmpty) return product.reviewCount;
    return list.length;
  }

  Map<int, int> getRatingDistributionFor(Product product) {
    final list = getReviewsForProduct(product.id);
    final distribution = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    if (list.isEmpty) {
      final whole = product.rating.round().clamp(1, 5);
      distribution[whole] = product.reviewCount;
      return distribution;
    }
    for (final r in list) {
      final star = r.rating.round().clamp(1, 5);
      distribution[star] = (distribution[star] ?? 0) + 1;
    }
    return distribution;
  }

  void addReview(Review review) {
    _reviews.insert(0, review);
    notifyListeners();
  }

  void toggleHelpfulVote(String reviewId) {
    final index = _reviews.indexWhere((r) => r.id == reviewId);
    if (index != -1) {
      final current = _reviews[index];
      if (current.userVotedHelpful) {
        current.helpfulCount = (current.helpfulCount - 1).clamp(0, 99999);
        current.userVotedHelpful = false;
      } else {
        current.helpfulCount += 1;
        current.userVotedHelpful = true;
      }
      notifyListeners();
    }
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _persistTheme();
    notifyListeners();
  }

  void toggleTheme() {
    if (_themeMode == ThemeMode.dark) {
      setThemeMode(ThemeMode.light);
    } else {
      setThemeMode(ThemeMode.dark);
    }
  }

  Future<void> completeOnboarding() async {
    await hydrated;
    if (_onboardingCompleted) return;
    _onboardingCompleted = true;
    if (_enablePersistence) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefOnboardingKey, true);
      } catch (_) {
        // Keep the completed state for this session if local storage is unavailable.
      }
    }
    notifyListeners();
  }

  void saveAddress(AddressItem address) {
    final index = _addresses.indexWhere((item) => item.id == address.id);
    final makeDefault =
        address.isDefault ||
        _addresses.isEmpty ||
        (index >= 0 && _addresses[index].isDefault);
    if (makeDefault) {
      for (var i = 0; i < _addresses.length; i++) {
        _addresses[i] = _addresses[i].copyWith(isDefault: false);
      }
    }
    final saved = address.copyWith(isDefault: makeDefault);
    if (index < 0) {
      _addresses.add(saved);
    } else {
      _addresses[index] = saved;
    }
    _persistAddresses();
    notifyListeners();
  }

  void setDefaultAddress(String id) {
    if (!_addresses.any((address) => address.id == id)) return;
    for (var i = 0; i < _addresses.length; i++) {
      _addresses[i] = _addresses[i].copyWith(isDefault: _addresses[i].id == id);
    }
    _persistAddresses();
    notifyListeners();
  }

  void removeAddress(String id) {
    final index = _addresses.indexWhere((address) => address.id == id);
    if (index < 0) return;
    final deleted = _addresses.removeAt(index);
    if (deleted.isDefault && _addresses.isNotEmpty) {
      _addresses[0] = _addresses.first.copyWith(isDefault: true);
    }
    _persistAddresses();
    notifyListeners();
  }

  void restoreAddress(
    AddressItem address,
    int index, {
    String? defaultAddressId,
  }) {
    if (_addresses.any((item) => item.id == address.id)) return;
    _addresses.insert(index.clamp(0, _addresses.length), address);
    final selectedId = defaultAddressId ?? defaultAddress?.id ?? address.id;
    for (var i = 0; i < _addresses.length; i++) {
      _addresses[i] = _addresses[i].copyWith(
        isDefault: _addresses[i].id == selectedId,
      );
    }
    _persistAddresses();
    notifyListeners();
  }

  // --- PERSISTENCE ---
  Future<void> _persistAddresses() async {
    if (!_enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefAddressesKey,
        jsonEncode(_addresses.map((address) => address.toJson()).toList()),
      );
    } catch (_) {
      // Keep addresses available in memory if local storage is unavailable.
    }
  }

  Future<void> _persistTheme() async {
    if (!_enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = switch (_themeMode) {
        ThemeMode.dark => 'dark',
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
      };
      await prefs.setString(_prefThemeKey, modeStr);
    } catch (_) {
      // Local storage fallback
    }
  }

  Future<void> _persistCart() async {
    if (!_enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final persisted = <String, int>{
        ..._unresolvedPersistedCart,
        ..._cartQuantities,
      };
      final jsonString = jsonEncode(persisted);
      await prefs.setString(_prefCartKey, jsonString);
    } catch (_) {
      // Local storage fallback
    }
  }

  Future<void> _persistFavorites() async {
    if (!_enablePersistence) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefFavoritesKey, _favoriteIds.toList());
    } catch (_) {
      // Local storage fallback
    }
  }

  Future<void> _loadPersistedData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final language = prefs.getString(_prefLocaleKey);
      _locale = const ['ar', 'en'].contains(language)
          ? Locale(language!)
          : null;
      _onboardingCompleted = prefs.getBool(_prefOnboardingKey) ?? false;
      final addressesRaw = prefs.getString(_prefAddressesKey);
      if (addressesRaw != null) {
        try {
          final decoded = jsonDecode(addressesRaw) as List<dynamic>;
          final saved = decoded
              .map((item) => AddressItem.fromJson(item as Map<String, dynamic>))
              .toList();
          _addresses
            ..clear()
            ..addAll(saved);
          final selectedId = defaultAddress?.id ?? _addresses.firstOrNull?.id;
          for (var i = 0; i < _addresses.length; i++) {
            _addresses[i] = _addresses[i].copyWith(
              isDefault: _addresses[i].id == selectedId,
            );
          }
        } catch (_) {
          // An invalid address entry must not prevent cart/theme hydration.
        }
      }

      final themeRaw = prefs.getString(_prefThemeKey);
      if (themeRaw == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (themeRaw == 'light') {
        _themeMode = ThemeMode.light;
      } else {
        _themeMode = ThemeMode.system;
      }

      final cartRaw = prefs.getString(_prefCartKey);
      if (cartRaw != null && cartRaw.isNotEmpty) {
        final decoded = jsonDecode(cartRaw) as Map<String, dynamic>;
        _cartQuantities.clear();
        decoded.forEach((key, value) {
          final qty = value is int ? value : int.tryParse('$value') ?? 0;
          final product = _productById(key);
          if (qty <= 0) return;
          if (product == null || !product.isInStock) {
            _unresolvedPersistedCart[key] = qty;
          } else {
            _cartQuantities[key] = qty.clamp(1, product.stockCount);
          }
        });
      }

      final favs = prefs.getStringList(_prefFavoritesKey);
      if (favs != null) {
        _favoriteIds.clear();
        _favoriteIds.addAll(favs);
      }
    } catch (_) {
      // Fallback
    } finally {
      _isHydrated = true;
      notifyListeners();
    }
  }

  Product? _productById(String id) {
    for (final product in _products) {
      if (product.id == id) return product;
    }
    return null;
  }

  String _arabicCategory(ProductCategory category) {
    final labels = AppLocalizationsAr();
    return switch (category) {
      ProductCategory.laptops => labels.catLaptops,
      ProductCategory.desktops => labels.catDesktops,
      ProductCategory.components => labels.catComponents,
      ProductCategory.accessories => labels.catAccessories,
      ProductCategory.unclassified => labels.catUnclassified,
    };
  }

  static String _normalizeCatalogSearch(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

enum AuthenticationStatus { unauthenticated, authenticating, authenticated }

final class _AuthenticationCancelled implements Exception {
  const _AuthenticationCancelled();
}

class _RecommendationKey {
  const _RecommendationKey(this.productId, this.track);

  final int productId;
  final RecommendationTrack track;

  @override
  bool operator ==(Object other) =>
      other is _RecommendationKey &&
      other.productId == productId &&
      other.track == track;

  @override
  int get hashCode => Object.hash(productId, track);
}
