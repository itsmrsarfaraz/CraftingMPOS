import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/products/presentation/products_screen.dart';
import 'package:crafting_mpos/features/products/services/product_service.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/session_service.dart';

void main() {
  late AppDatabase database;
  late ProductService productService;

  const businessId = 'business-001';
  const categoryId = 'category-001';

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
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> createCategory() async {
    final now = DateTime.now();

    await database.createCategory(
      CategoriesCompanion.insert(
        id: categoryId,
        businessId: businessId,
        name: 'General',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<ApplicationSessionController> createController({
    Set<String> permissions = const {'products.view'},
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

  Future<void> pumpProductsScreen(
    WidgetTester tester, {
    Set<String> permissions = const {'products.view'},
  }) async {
    final controller = await createController(permissions: permissions);

    await tester.pumpWidget(
      MaterialApp(
        home: ProductsScreen(
          controller: controller,
          productService: productService,
          database: database,
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  group('ProductsScreen', () {
    testWidgets('displays products with their categories', (tester) async {
      await createBusiness();
      await createCategory();

      await productService.createProduct(
        businessId: businessId,
        name: 'Mineral Water',
        variantName: '1 Litre',
        categoryId: categoryId,
        description: 'Drinking water',
        costPrice: 5000,
        sellingPrice: 7000,
      );

      await pumpProductsScreen(tester);

      expect(find.text('Products'), findsOneWidget);
      expect(find.text('Mineral Water'), findsOneWidget);
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Drinking water'), findsOneWidget);
      expect(find.text('Active'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows an empty state when no products exist', (tester) async {
      await createBusiness();

      await pumpProductsScreen(tester);

      expect(find.text('No products found'), findsOneWidget);
      expect(
        find.text('Your product catalogue is currently empty.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('denies access without products.view permission', (
      tester,
    ) async {
      await createBusiness();

      await pumpProductsScreen(tester, permissions: {});

      expect(
        find.text('You do not have permission to view products.'),
        findsOneWidget,
      );
      expect(find.text('Search products or SKU...'), findsNothing);
      expect(tester.takeException(), isNull);
    });
    testWidgets('filters products by search text', (tester) async {
      await createBusiness();
      await createCategory();

      await productService.createProduct(
        businessId: businessId,
        name: 'Mineral Water',
        variantName: '1 Litre',
        categoryId: categoryId,
        costPrice: 5000,
        sellingPrice: 7000,
      );

      await productService.createProduct(
        businessId: businessId,
        name: 'Orange Juice',
        variantName: '500 ml',
        categoryId: categoryId,
        costPrice: 8000,
        sellingPrice: 12000,
      );

      await pumpProductsScreen(tester);

      final searchField = find.byType(TextField);

      expect(searchField, findsOneWidget);

      await tester.enterText(searchField, 'Water');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('Mineral Water'), findsOneWidget);
      expect(find.text('Orange Juice'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('filters products by selected category', (tester) async {
      await createBusiness();
      await createCategory();

      final now = DateTime.now();

      await database.createCategory(
        CategoriesCompanion.insert(
          id: 'category-002',
          businessId: businessId,
          name: 'Beverages',
          createdAt: now,
          updatedAt: now,
        ),
      );

      await productService.createProduct(
        businessId: businessId,
        name: 'Mineral Water',
        variantName: '1 Litre',
        categoryId: categoryId,
        costPrice: 5000,
        sellingPrice: 7000,
      );

      await productService.createProduct(
        businessId: businessId,
        name: 'Orange Juice',
        variantName: '500 ml',
        categoryId: 'category-002',
        costPrice: 8000,
        sellingPrice: 12000,
      );

      await pumpProductsScreen(tester);

      expect(find.text('Mineral Water'), findsOneWidget);
      expect(find.text('Orange Juice'), findsOneWidget);

      final categoryDropdown = find.widgetWithText(
        DropdownButtonFormField<String>,
        'All categories',
      );

      expect(categoryDropdown, findsOneWidget);

      await tester.tap(categoryDropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Beverages').last);
      await tester.pumpAndSettle();

      expect(find.text('Orange Juice'), findsOneWidget);
      expect(find.text('Mineral Water'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('filters products by selected status', (tester) async {
      await createBusiness();

      await productService.createProduct(
        businessId: businessId,
        name: 'Active Product',
        variantName: 'Standard',
        costPrice: 5000,
        sellingPrice: 7000,
      );

      final inactiveProduct = await productService.createProduct(
        businessId: businessId,
        name: 'Inactive Product',
        variantName: 'Standard',
        costPrice: 8000,
        sellingPrice: 10000,
      );

      await productService.setProductStatus(
        businessId: businessId,
        productId: inactiveProduct,
        isActive: false,
      );

      await pumpProductsScreen(tester);

      expect(find.text('Active Product'), findsOneWidget);
      expect(find.text('Inactive Product'), findsNothing);

      final statusDropdown = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Active',
      );

      expect(statusDropdown, findsOneWidget);

      await tester.tap(statusDropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Inactive').last);
      await tester.pumpAndSettle();

      expect(find.text('Inactive Product'), findsOneWidget);
      expect(find.text('Active Product'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('loads the next page when Load more is tapped', (tester) async {
      await createBusiness();

      for (var i = 0; i < 21; i++) {
        await productService.createProduct(
          businessId: businessId,
          name: 'Product ${i.toString().padLeft(2, '0')}',
          variantName: 'Standard',
          costPrice: 5000,
          sellingPrice: 7000,
        );
      }

      await pumpProductsScreen(tester);

      // First page is loaded.
      expect(find.text('Product 00'), findsOneWidget);
      expect(find.text('Product 20'), findsNothing);

      final scrollable = find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byType(Scrollable),
      );
      final loadMoreButton = find.text('Load more');

      await tester.dragUntilVisible(
        loadMoreButton,
        scrollable,
        const Offset(0, -300),
      );

      expect(loadMoreButton, findsOneWidget);

      await tester.tap(loadMoreButton);
      await tester.pumpAndSettle();

      // Scroll the product list to reveal the newly appended item.
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();

      expect(find.text('Product 20'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);
      expect(tester.takeException(), isNull);
    });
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
