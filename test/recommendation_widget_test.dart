import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/data/dto/recommendation_dto.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/data/repositories/recommendation_repository.dart';
import 'package:hardware_app/l10n/generated/app_localizations.dart';
import 'package:hardware_app/models/product_recommendation.dart';
import 'package:hardware_app/models/product.dart';
import 'package:hardware_app/screens/catalog/product_details_screen.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:hardware_app/theme/app_theme.dart';
import 'package:hardware_app/widgets/catalog/recommendation_section.dart';

void main() {
  testWidgets('opening details can notify catalog listeners after navigation', (
    tester,
  ) async {
    final product = _product(42, 'Remote product');
    final store = AppStore(
      products: [product],
      productRepository: _DetailsProducts(product),
      recommendationRepository: _EmptyRecommendations(),
      enablePersistence: false,
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (_, child) =>
            AnimatedBuilder(animation: store, builder: (_, _) => child!),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    ProductDetailsScreen(product: product, store: store),
              ),
            ),
            child: const Text('Open details'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Remote product'), findsWidgets);
    for (final track in RecommendationTrack.values) {
      expect(store.recommendationsFor(42, track).hasLoaded, isTrue);
    }
  });

  testWidgets('renders localized replacement empty state', (tester) async {
    final store = AppStore(
      products: const [],
      recommendationRepository: _EmptyRecommendations(),
      enablePersistence: false,
    );
    await store.loadRecommendations(1, RecommendationTrack.directReplacements);
    await tester.pumpWidget(_app(store, const Locale('ar')));
    await tester.pumpAndSettle();
    expect(find.text('بدائل مباشرة'), findsOneWidget);
    expect(find.text('لا توجد توصيات متاحة لهذا المنتج.'), findsOneWidget);
    store.dispose();
  });

  testWidgets('renders real card data and opens the hydrated product', (
    tester,
  ) async {
    final repository = _OneRecommendation();
    final store = AppStore(
      products: const [],
      recommendationRepository: repository,
      enablePersistence: false,
    );
    var openedId = 0;
    await store.loadRecommendations(1, RecommendationTrack.directReplacements);
    await tester.pumpWidget(
      _app(
        store,
        const Locale('en'),
        onOpen: (item) => openedId = item.product.id == '2' ? 2 : -1,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Direct Replacements'), findsOneWidget);
    expect(find.text('Product 2'), findsOneWidget);
    expect(find.text('Confirmed compatible'), findsNothing);
    expect(find.textContaining('Similarity score'), findsNothing);
    await tester.tap(find.text('Product 2'));
    expect(openedId, 2);
    store.dispose();
  });

  testWidgets('long reason and warnings remain accessible in compact card details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const longName =
        'NVIDIA GeForce RTX 4060 Ti 8GB with a deliberately long retail product name';
    const longReason =
        'A lengthy backend explanation that describes the real ranking and product tradeoff without being reduced to an invented compatibility claim.';
    const longWarning =
        'Confirm chassis clearance, power connector requirements, and the installed power supply before selecting this graphics card.';
    final store = AppStore(
      products: const [],
      recommendationRepository: _LongRecommendation(),
      enablePersistence: false,
    );
    await store.loadRecommendations(1, RecommendationTrack.directReplacements);
    await tester.pumpWidget(_app(store, const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text(longName), findsOneWidget);
    expect(find.text('Conditional compatibility'), findsWidgets);
    expect(find.text('Review compatibility notes'), findsOneWidget);
    expect(find.text('Similarity score'), findsNothing);
    await tester.tap(find.byTooltip('Recommendation details'));
    await tester.pumpAndSettle();

    expect(find.text(longReason), findsWidgets);
    expect(find.text(longWarning), findsOneWidget);
    expect(find.text('Conditional compatibility'), findsWidgets);
    expect(tester.takeException(), isNull);
    store.dispose();
  });

  testWidgets('recommendation error can retry into fresh results', (
    tester,
  ) async {
    final repository = _RetryRecommendation();
    final store = AppStore(
      products: const [],
      recommendationRepository: repository,
      enablePersistence: false,
    );
    await store.loadRecommendations(
      3,
      RecommendationTrack.purchaseAlternatives,
    );
    await tester.pumpWidget(
      _sectionApp(
        store,
        RecommendationTrack.purchaseAlternatives,
        const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recommendations could not be loaded.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(repository.calls, 2);
    expect(find.text('Product 6'), findsOneWidget);
    expect(tester.takeException(), isNull);
    store.dispose();
  });

  testWidgets(
    'recommendation failure leaves product details and actions visible',
    (tester) async {
      final product = _product(1, 'Current API product');
      final store = AppStore(
        products: [product],
        productRepository: _DetailsProducts(product),
        recommendationRepository: _FailingRecommendations(),
        enablePersistence: false,
      );
      await tester.pumpWidget(_detailsApp(product, store));
      await tester.pumpAndSettle();
      expect(find.text('Current API product'), findsWidgets);
      expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_shopping_cart_rounded), findsOneWidget);
      store.dispose();
    },
  );
}

Widget _app(
  AppStore store,
  Locale locale, {
  ValueChanged<ProductRecommendation>? onOpen,
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: RecommendationSection(
      store: store,
      productId: 1,
      track: RecommendationTrack.directReplacements,
      onOpen: onOpen ?? (_) {},
    ),
  ),
);

Widget _sectionApp(AppStore store, RecommendationTrack track, Locale locale) =>
    MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: RecommendationSection(
            store: store,
            productId: 3,
            track: track,
            onOpen: (_) {},
          ),
        ),
      ),
    );

Widget _detailsApp(Product product, AppStore store) => MaterialApp(
  theme: AppTheme.dark,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: ProductDetailsScreen(product: product, store: store),
);

Product _product(int id, String name) => Product(
  id: '$id',
  name: name,
  brand: '',
  category: ProductCategory.components,
  price: 100,
  description: 'Description',
  visual: ProductVisual.processor,
  stockCount: 3,
  backendCategoryId: 1,
);

class _EmptyRecommendations implements RecommendationRepository {
  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) async => const [];
}

class _OneRecommendation implements RecommendationRepository {
  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) async => [
    ProductRecommendation(
      data: const RecommendationDto(
        productId: 2,
        name: 'Product 2',
        price: 200,
        stockQuantity: 4,
        similarityScore: 0.7,
        reason: 'Verified backend reason.',
      ),
      product: _product(2, 'Product 2'),
    ),
  ];
}

class _LongRecommendation implements RecommendationRepository {
  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) async => [
    ProductRecommendation(
      data: const RecommendationDto(
        productId: 2,
        name: 'NVIDIA GeForce RTX 4060 Ti 8GB with a deliberately long retail product name',
        price: 22000,
        stockQuantity: 5,
        similarityScore: 0.84,
        reason: 'A lengthy backend explanation that describes the real ranking and product tradeoff without being reduced to an invented compatibility claim.',
        compatibilityStatus: 'CONDITIONAL_COMPATIBLE',
        warnings: [
          'Confirm chassis clearance, power connector requirements, and the installed power supply before selecting this graphics card.',
        ],
      ),
      product: _product(
        2,
        'NVIDIA GeForce RTX 4060 Ti 8GB with a deliberately long retail product name',
      ),
    ),
  ];
}

class _RetryRecommendation implements RecommendationRepository {
  int calls = 0;

  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) async {
    calls++;
    if (calls == 1) throw Exception('temporary service failure');
    return [
      ProductRecommendation(
        data: const RecommendationDto(
          productId: 6,
          name: 'Product 6',
          price: 600,
          stockQuantity: 3,
          similarityScore: 0.4,
          reason: 'Backend-provided alternative.',
        ),
        product: _product(6, 'Product 6'),
      ),
    ];
  }
}

class _FailingRecommendations implements RecommendationRepository {
  @override
  Future<List<ProductRecommendation>> getRecommendations({
    required int productId,
    required RecommendationTrack track,
  }) => Future.error(Exception('service unavailable'));
}

class _DetailsProducts implements ProductRepository {
  _DetailsProducts(this.product);
  final Product product;

  @override
  Future<List<Product>> getProducts() async => [product];

  @override
  Future<Product> getProductById(int id) async => product;
}
