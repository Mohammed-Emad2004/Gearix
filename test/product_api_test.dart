import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/core/config/api_environment.dart';
import 'package:hardware_app/core/network/api_client.dart';
import 'package:hardware_app/core/network/api_exception.dart';
import 'package:hardware_app/data/dto/product_dto.dart';
import 'package:hardware_app/data/repositories/product_repository.dart';
import 'package:hardware_app/models/product.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const json = {
    'id': 42,
    'name': 'CPU Example',
    'price': 4500.5,
    'description': null,
    'stockQuantity': 6,
    'categoryId': 1,
  };

  group('ProductDto', () {
    test('parses API fields and maps integer id without fake metadata', () {
      final dto = ProductDto.fromJson(json);
      final product = dto.toProduct();
      expect(dto.id, 42);
      expect(dto.price, 4500.5);
      expect(dto.description, isNull);
      expect(dto.stockQuantity, 6);
      expect(dto.categoryId, 1);
      expect(product.id, '42');
      expect(product.category, ProductCategory.components);
      expect(product.rating, 0);
      expect(product.originalPrice, isNull);
      expect(product.brand, isEmpty);
      expect(product.description, isEmpty);
      expect(product.backendCategoryId, 1);
      expect(product.visual, ProductVisual.processor);
    });

    test('rejects missing and wrongly typed required fields', () {
      expect(
        () => ProductDto.fromJson({...json}..remove('id')),
        throwsA(isA<ApiContractException>()),
      );
      expect(
        () => ProductDto.fromJson({...json, 'id': '42'}),
        throwsA(isA<ApiContractException>()),
      );
      expect(
        () => ProductDto.fromJson({...json, 'description': 2}),
        throwsA(isA<ApiContractException>()),
      );
      expect(
        () => ProductDto.fromJson('{invalid'),
        throwsA(isA<ApiContractException>()),
      );
    });

    test('rejects unknown category ids instead of guessing', () {
      final product = ProductDto.fromJson({...json, 'categoryId': 99})
          .toProduct();
      expect(product.category, ProductCategory.unclassified);
    });
  });

  group('API client and repository', () {
    test('builds product endpoint and parses a successful list', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/Product');
        expect(request.headers['accept'], 'application/json');
        return http.Response(jsonEncode([json]), 200);
      });
      final repository = ApiProductRepository(
        ApiClient(baseUri: Uri.parse('https://localhost:7079'), client: client),
      );
      final products = await repository.getProducts();
      expect(products, hasLength(1));
      expect(products.single.id, '42');
      client.close();
    });

    test('supports an empty response array', () async {
      final client = MockClient((_) async => http.Response('[]', 200));
      final products = await ApiProductRepository(
        ApiClient(baseUri: Uri.parse('https://localhost:7079'), client: client),
      ).getProducts();
      expect(products, isEmpty);
      client.close();
    });

    test('fetches one product by its numeric ID', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        expect(request.url.path, '/api/Product/42');
        return http.Response(jsonEncode(json), 200);
      });
      final repository = ApiProductRepository(
        ApiClient(baseUri: Uri.parse('https://localhost:7079'), client: client),
      );
      final product = await repository.getProductById(42);
      expect(product.id, '42');
      expect(calls, 1);
      client.close();
    });

    test('coalesces simultaneous detail requests for one product', () async {
      final response = Completer<http.Response>();
      var calls = 0;
      final client = MockClient((_) {
        calls++;
        return response.future;
      });
      final repository = ApiProductRepository(
        ApiClient(baseUri: Uri.parse('https://localhost:7079'), client: client),
      );
      final first = repository.getProductById(42);
      final second = repository.getProductById(42);
      response.complete(http.Response(jsonEncode(json), 200));
      await Future.wait([first, second]);
      expect(calls, 1);
      client.close();
    });

    test(
      'rejects not-found, malformed and mismatched detail responses',
      () async {
        final responses = [
          http.Response('Product not found.', 404),
          http.Response(
            '{',
            200,
            headers: {'content-type': 'application/json'},
          ),
          http.Response(jsonEncode({...json, 'id': 43}), 200),
        ];
        for (final response in responses) {
          final client = MockClient((_) async => response);
          final repository = ApiProductRepository(
            ApiClient(
              baseUri: Uri.parse('https://localhost:7079'),
              client: client,
            ),
          );
          await expectLater(
            repository.getProductById(42),
            throwsA(isA<ApiException>()),
          );
          client.close();
        }
      },
    );

    test('detail repository propagates network and timeout failures', () async {
      final networkClient = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      final networkRepository = ApiProductRepository(
        ApiClient(
          baseUri: Uri.parse('https://localhost:7079'),
          client: networkClient,
        ),
      );
      await expectLater(
        networkRepository.getProductById(42),
        throwsA(isA<ApiNetworkException>()),
      );
      networkClient.close();

      final timeoutClient = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return http.Response(jsonEncode(json), 200);
      });
      final timeoutRepository = ApiProductRepository(
        ApiClient(
          baseUri: Uri.parse('https://localhost:7079'),
          client: timeoutClient,
          timeout: const Duration(milliseconds: 1),
        ),
      );
      await expectLater(
        timeoutRepository.getProductById(42),
        throwsA(isA<ApiTimeoutException>()),
      );
      timeoutClient.close();
    });

    test('rejects invalid root, malformed JSON, and HTTP errors', () async {
      for (final response in [
        http.Response('{}', 200),
        http.Response('{', 200, headers: {'content-type': 'application/json'}),
        http.Response('unavailable', 503),
      ]) {
        final client = MockClient((_) async => response);
        final repository = ApiProductRepository(
          ApiClient(
            baseUri: Uri.parse('https://localhost:7079'),
            client: client,
          ),
        );
        await expectLater(
          repository.getProducts(),
          throwsA(isA<ApiException>()),
        );
        client.close();
      }
    });

    test(
      'preserves bounded HTTP details from JSON and plain-text errors',
      () async {
        for (final response in [
          http.Response('service unavailable', 503),
          http.Response(
            '{"title":"Catalog unavailable"}',
            502,
            headers: {'content-type': 'application/problem+json'},
          ),
        ]) {
          final client = MockClient((_) async => response);
          final api = ApiClient(
            baseUri: Uri.parse('https://localhost:7079'),
            client: client,
          );
          await expectLater(
            api.getJson('/api/Product'),
            throwsA(isA<ApiHttpException>()),
          );
          client.close();
        }
      },
    );

    test('maps client network and timeout failures to typed errors', () async {
      final failingClient = MockClient(
        (_) async => throw http.ClientException('offline'),
      );
      await expectLater(
        ApiClient(
          baseUri: Uri.parse('https://localhost:7079'),
          client: failingClient,
        ).getJson('/api/Product'),
        throwsA(isA<ApiNetworkException>()),
      );
      failingClient.close();

      final slowClient = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return http.Response('[]', 200);
      });
      await expectLater(
        ApiClient(
          baseUri: Uri.parse('https://localhost:7079'),
          client: slowClient,
          timeout: const Duration(milliseconds: 1),
        ).getJson('/api/Product'),
        throwsA(isA<ApiTimeoutException>()),
      );
      slowClient.close();
    });

    test('rejects insecure non-local and credential-bearing origins', () {
      expect(
        ApiEnvironment.parseBaseUrl(
          'http://10.0.2.2:5221',
          allowInsecureLocalDevelopment: true,
        ).toString(),
        'http://10.0.2.2:5221',
      );
      expect(
        () => ApiEnvironment.parseBaseUrl(
          'http://gearix.example',
          allowInsecureLocalDevelopment: true,
        ),
        throwsArgumentError,
      );
      expect(
        () => ApiEnvironment.parseBaseUrl(
          'http://10.0.2.2:5221',
          allowInsecureLocalDevelopment: false,
        ),
        throwsArgumentError,
      );
      expect(
        () => ApiEnvironment.parseBaseUrl('https://user:pass@localhost:7079'),
        throwsArgumentError,
      );
    });
  });
}
