import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/products/presentation/product_create_screen.dart';
import 'package:crafting_mpos/features/products/services/product_service.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/session_service.dart';

void main() {
  late AppDatabase database;
  late ProductService productService;

  const businessId = 'business-001';

  const branch = AuthenticatedBranch(
    id: 'branch-001',
    name: 'Main Branch',
    code: 'MAIN',
  );

  const user = AuthenticatedUser(
    id: 'user-001',
    businessId: businessId,
    username: 'owner',
    displayName: 'Store Owner',
    branches: [branch],
  );

  const session = AuthenticatedSession(user: user, activeBranch: branch);

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    productService = ProductService(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> createBusiness() async {
    final now = DateTime.now();

    await database.createBusinessSettings(
      BusinessSettingsCompanion.insert(
        id: businessId,
        businessName: 'Test Business',
        currencyCode: const Value('USD'),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> createBranch() async {
    final now = DateTime.now();

    await database.createBranch(
      BranchesCompanion.insert(
        id: branch.id,
        businessId: businessId,
        name: branch.name,
        code: branch.code,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> createDatabaseUser() async {
    final now = DateTime.now();

    await database.createUser(
      UsersCompanion.insert(
        id: user.id,
        businessId: businessId,
        username: user.username,
        displayName: user.displayName,
        passwordHash: 'test-password-hash',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<ApplicationSessionController> createController({
    Set<String> permissions = const {'products.create'},
  }) async {
    final controller = ApplicationSessionController(
      authenticationService: FakeAuthenticationService(),
      sessionService: FakeSessionService()..restoredSession = session,
      authorizationService: FakeAuthorizationService(permissions: permissions),
    );

    await controller.restoreSession();
    addTearDown(controller.dispose);

    return controller;
  }

  Future<void> pumpCreateScreen(
    WidgetTester tester, {
    Set<String> permissions = const {'products.create'},
  }) async {
    final controller = await createController(permissions: permissions);

    await tester.pumpWidget(
      MaterialApp(
        home: ProductCreateScreen(
          controller: controller,
          productService: productService,
          database: database,
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  Future<void> openCreateScreen(
    WidgetTester tester, {
    Set<String> permissions = const {'products.create'},
  }) async {
    final controller = await createController(permissions: permissions);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProductCreateScreen(
                        controller: controller,
                        productService: productService,
                        database: database,
                      ),
                    ),
                  );
                },
                child: const Text('Open form'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
  }

  Future<void> enterFormField(
    WidgetTester tester, {
    required String label,
    required String value,
  }) async {
    final field = find.widgetWithText(TextFormField, label);

    await tester.scrollUntilVisible(
      field,
      250,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.ensureVisible(field);
    await tester.enterText(field, value);
  }

  Future<void> fillValidForm(
    WidgetTester tester, {
    String name = 'Mineral Water',
    String sku = 'WATER-001',
    String costPrice = '12.34',
    String sellingPrice = '20.50',
  }) async {
    await enterFormField(tester, label: 'Product Name *', value: name);

    await enterFormField(tester, label: 'Variant Name *', value: 'Standard');

    await enterFormField(tester, label: 'SKU', value: sku);

    await enterFormField(tester, label: 'Cost Price *', value: costPrice);

    await enterFormField(tester, label: 'Selling Price *', value: sellingPrice);
  }

  group('ProductCreateScreen', () {
    testWidgets('denies access without products.create permission', (
      tester,
    ) async {
      await createBusiness();

      await pumpCreateScreen(tester, permissions: {'products.view'});

      expect(
        find.text('You do not have permission to create products.'),
        findsOneWidget,
      );
      expect(find.text('Save Product'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('displays configured currency and validates required fields', (
      tester,
    ) async {
      await createBusiness();

      await pumpCreateScreen(tester);

      final currencyHeading = find.text('Pricing (USD)');

      await tester.scrollUntilVisible(
        currencyHeading,
        250,
        scrollable: find.byType(Scrollable).first,
      );

      expect(currencyHeading, findsOneWidget);

      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a name between 2 and 150 characters.'),
        findsOneWidget,
      );
      expect(find.text('This field is required.'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('creates product and variant with exact paisa values', (
      tester,
    ) async {
      await createBusiness();

      await openCreateScreen(tester);
      await fillValidForm(tester);

      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      final products = await database.select(database.products).get();
      final variants = await database.select(database.productVariants).get();

      expect(products, hasLength(1));
      expect(products.single.name, 'Mineral Water');

      expect(variants, hasLength(1));
      expect(variants.single.productId, products.single.id);
      expect(variants.single.name, 'Standard');
      expect(variants.single.sku, 'WATER-001');
      expect(variants.single.costPrice, 1234);
      expect(variants.single.sellingPrice, 2050);
      expect(variants.single.unit, 'piece');
      expect(variants.single.trackStock, isTrue);

      expect(find.text('Open form'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects duplicate SKU without creating an orphan product', (
      tester,
    ) async {
      await createBusiness();

      await productService.createProduct(
        businessId: businessId,
        name: 'Existing Product',
        variantName: 'Standard',
        sku: 'DUPLICATE-001',
        costPrice: 500,
        sellingPrice: 800,
      );

      await openCreateScreen(tester);
      await fillValidForm(
        tester,
        name: 'Another Product',
        sku: 'DUPLICATE-001',
      );

      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      final products = await database.select(database.products).get();
      final variants = await database.select(database.productVariants).get();

      expect(products, hasLength(1));
      expect(products.single.name, 'Existing Product');
      expect(variants, hasLength(1));
      expect(
        find.text('This SKU is already being used by another product.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets('rejects prices exceeding the maximum supported value', (
      tester,
    ) async {
      await createBusiness();

      await openCreateScreen(tester);
      await fillValidForm(tester, costPrice: '92233720368547758.08');

      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      final products = await database.select(database.products).get();
      final variants = await database.select(database.productVariants).get();

      expect(
        find.text('Amount exceeds the maximum supported value.'),
        findsOneWidget,
      );
      expect(products, isEmpty);
      expect(variants, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('accepts the maximum supported price without precision loss', (
      tester,
    ) async {
      await createBusiness();

      await openCreateScreen(tester);
      await fillValidForm(tester, costPrice: '92233720368547758.07');

      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      final products = await database.select(database.products).get();
      final variants = await database.select(database.productVariants).get();

      expect(products, hasLength(1));
      expect(variants, hasLength(1));
      expect(variants.single.costPrice, 9223372036854775807);
      expect(variants.single.sellingPrice, 2050);
      expect(find.text('Open form'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('saves fractional opening stock in milliunits', (tester) async {
      await createBusiness();
      await createBranch();
      await createDatabaseUser();

      await openCreateScreen(tester);
      await fillValidForm(tester);

      await enterFormField(tester, label: 'Opening Stock', value: '2.375');

      await tester.tap(find.text('Save Product'));
      await tester.pumpAndSettle();

      final products = await database.select(database.products).get();
      final variants = await database.select(database.productVariants).get();
      final stocks = await database.select(database.branchStocks).get();
      final movements = await database.select(database.stockMovements).get();

      expect(products, hasLength(1));
      expect(variants, hasLength(1));

      expect(stocks, hasLength(1));
      expect(stocks.single.businessId, businessId);
      expect(stocks.single.branchId, branch.id);
      expect(stocks.single.variantId, variants.single.id);
      expect(stocks.single.quantityMilliunits, 2375);

      expect(movements, hasLength(1));
      expect(movements.single.businessId, businessId);
      expect(movements.single.branchId, branch.id);
      expect(movements.single.variantId, variants.single.id);
      expect(movements.single.movementType, 'opening');
      expect(movements.single.quantityDeltaMilliunits, 2375);
      expect(movements.single.createdByUserId, user.id);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'rejects opening stock without a valid active database branch',
      (tester) async {
        await createBusiness();

        await openCreateScreen(tester);
        await fillValidForm(tester);

        await enterFormField(tester, label: 'Opening Stock', value: '5');

        await tester.tap(find.text('Save Product'));
        await tester.pumpAndSettle();

        final products = await database.select(database.products).get();
        final variants = await database.select(database.productVariants).get();
        final stocks = await database.select(database.branchStocks).get();
        final movements = await database.select(database.stockMovements).get();

        expect(
          find.text(
            'Select a valid active branch before entering opening stock.',
          ),
          findsOneWidget,
        );

        expect(products, isEmpty);
        expect(variants, isEmpty);
        expect(stocks, isEmpty);
        expect(movements, isEmpty);

        expect(tester.takeException(), isNull);
      },
    );
  });
}

class FakeAuthenticationService implements AuthenticationService {
  @override
  Future<AuthenticationResult> authenticate({
    required String username,
    required String password,
  }) async {
    return const AuthenticationResult.failed(
      AuthenticationFailure.invalidCredentials,
    );
  }
}

class FakeSessionService implements SessionService {
  AuthenticatedSession? restoredSession;

  @override
  Future<AuthenticatedSession> createSession(AuthenticatedUser user) async {
    return AuthenticatedSession(user: user, activeBranch: null);
  }

  @override
  Future<AuthenticatedSession?> restoreSession() async {
    return restoredSession;
  }

  @override
  Future<AuthenticatedSession> selectBranch(String branchId) async {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {}
}

class FakeAuthorizationService implements AuthorizationService {
  FakeAuthorizationService({required this.permissions});

  final Set<String> permissions;

  @override
  Future<Set<String>> getPermissions(AuthenticatedSession session) async {
    return permissions;
  }

  @override
  Future<bool> hasPermission(
    AuthenticatedSession session,
    String permissionSlug,
  ) async {
    return permissions.contains(permissionSlug);
  }
}
