import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/products/models/product_details.dart';
import 'package:crafting_mpos/features/products/presentation/product_details_screen.dart';
import 'package:crafting_mpos/features/products/services/product_service.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/session_service.dart';
import 'package:crafting_mpos/features/barcode_qr/services/product_code_service.dart';
import 'package:crafting_mpos/features/inventory/services/stock_management_service.dart';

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

  const fullPermissions = {'products.view', 'products.update'};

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

  Future<String> createProduct() async {
    return productService.createProduct(
      businessId: businessId,
      name: 'Mineral Water',
      variantName: '1 Litre',
      categoryId: categoryId,
      description: 'Original description',
      costPrice: 5000,
      sellingPrice: 7000,
    );
  }

  Future<ProductDetails> getDetails(String productId) async {
    final details = await productService.getProductDetails(
      businessId: businessId,
      productId: productId,
    );

    if (details == null) {
      throw StateError('Test product was not found.');
    }

    return details;
  }

  Future<String> createProductWithStock({int quantityMilliunits = 5000}) async {
    await createBranch();
    await createDatabaseUser();

    final productId = await createProduct();
    final details = await getDetails(productId);
    final variant = details.variants.single;

    await StockManagementService(database).setStockLevel(
      businessId: businessId,
      branchId: branch.id,
      variantId: variant.id,
      quantityMilliunits: quantityMilliunits,
      createdByUserId: user.id,
    );

    return productId;
  }

  Future<ApplicationSessionController> createController({
    Set<String> permissions = fullPermissions,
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

  Future<void> pumpDetails(
    WidgetTester tester, {
    required String productId,
    Set<String> permissions = fullPermissions,
  }) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createController(permissions: permissions);

    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailsScreen(
          controller: controller,
          productService: productService,
          productCodeService: ProductCodeService(database),
          database: database,
          productId: productId,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Product Details'), findsOneWidget);
    expect(find.text('Mineral Water'), findsWidgets);
    expect(tester.takeException(), isNull);
  }

  group('ProductDetailsScreen variant creation', () {
    testWidgets('shows Add Variant with products.update permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();

      await pumpDetails(tester, productId: productId);

      expect(find.text('Add Variant'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides Add Variant without products.update permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();

      await pumpDetails(
        tester,
        productId: productId,
        permissions: {'products.view'},
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Add Variant'), findsNothing);
    });

    testWidgets('creates a variant and refreshes product details', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();

      await pumpDetails(tester, productId: productId);

      await tester.tap(find.text('Add Variant'));
      await tester.pumpAndSettle();

      expect(find.text('Create Variant'), findsOneWidget);
      expect(find.text('Variant Information'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Variant name'),
        '500 ml Bottle',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'SKU'),
        'WATER-500',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Attributes'),
        'Size: 500 ml',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Unit'),
        'bottle',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cost price'),
        '45.50',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Selling price'),
        '65.00',
      );

      await tester.tap(find.text('Create Variant'));
      await tester.pumpAndSettle();

      final details = await getDetails(productId);

      expect(details.variants, hasLength(2));
      expect(
        details.variants.any((variant) => variant.name == '500 ml Bottle'),
        isTrue,
      );
      expect(find.text('500 ml Bottle'), findsOneWidget);
      expect(find.text('Add Variant'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ProductDetailsScreen stock visibility', () {
    testWidgets('displays stock for the active branch', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProductWithStock(quantityMilliunits: 5000);

      await pumpDetails(
        tester,
        productId: productId,
        permissions: {'products.view', 'inventory.view'},
      );

      expect(find.text('Available stock'), findsOneWidget);
      expect(find.text('5 piece'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides stock without inventory.view permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProductWithStock();

      await pumpDetails(
        tester,
        productId: productId,
        permissions: {'products.view'},
      );

      expect(find.text('Available stock'), findsNothing);
      expect(find.text('Set stock'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides Set stock without inventory.adjust permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProductWithStock();

      await pumpDetails(
        tester,
        productId: productId,
        permissions: {'products.view', 'inventory.view'},
      );

      expect(find.text('Available stock'), findsOneWidget);
      expect(find.text('5 piece'), findsOneWidget);
      expect(find.text('Set stock'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('updates stock and records an adjustment movement', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProductWithStock(quantityMilliunits: 5000);

      final originalDetails = await getDetails(productId);
      final variantId = originalDetails.variants.single.id;

      await pumpDetails(
        tester,
        productId: productId,
        permissions: {'products.view', 'inventory.view', 'inventory.adjust'},
      );

      expect(find.text('5 piece'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Set stock'));
      await tester.pumpAndSettle();

      expect(find.text('Set stock level'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'New stock quantity (piece)'),
        '7.250',
      );

      await tester.tap(find.text('Save stock'));
      await tester.pumpAndSettle();

      expect(find.text('7.25 piece'), findsOneWidget);
      expect(find.text('Stock level updated successfully.'), findsOneWidget);

      final stockRows = await database.select(database.branchStocks).get();

      expect(stockRows, hasLength(1));
      expect(stockRows.single.businessId, businessId);
      expect(stockRows.single.branchId, branch.id);
      expect(stockRows.single.variantId, variantId);
      expect(stockRows.single.quantityMilliunits, 7250);

      final movements = await database.select(database.stockMovements).get();

      expect(movements, hasLength(2));

      final adjustment = movements.singleWhere(
        (movement) =>
            movement.movementType == 'adjustment_in' &&
            movement.quantityDeltaMilliunits == 2250,
      );

      expect(adjustment.businessId, businessId);
      expect(adjustment.branchId, branch.id);
      expect(adjustment.variantId, variantId);
      expect(adjustment.quantityDeltaMilliunits, 2250);
      expect(adjustment.createdByUserId, user.id);

      expect(tester.takeException(), isNull);
    });
  });

  group('ProductDetailsScreen status management', () {
    testWidgets('deactivates a product successfully', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final original = await getDetails(productId);

      expect(original.product.isActive, isTrue);
      expect(original.variants.single.isActive, isTrue);

      await pumpDetails(tester, productId: productId);

      await tester.tap(find.byTooltip('Deactivate product'));
      await tester.pumpAndSettle();

      expect(find.text('Deactivate product?'), findsOneWidget);

      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();

      final updated = await getDetails(productId);

      expect(updated.product.isActive, isFalse);
      expect(updated.variants.single.isActive, isTrue);
      expect(find.byTooltip('Activate product'), findsOneWidget);
      expect(find.text('Product deactivated successfully.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('activates an inactive product successfully', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();

      await productService.setProductStatus(
        businessId: businessId,
        productId: productId,
        isActive: false,
      );

      await pumpDetails(tester, productId: productId);

      expect(find.byTooltip('Activate product'), findsOneWidget);

      await tester.tap(find.byTooltip('Activate product'));
      await tester.pumpAndSettle();

      expect(find.text('Activate product?'), findsOneWidget);

      await tester.tap(find.text('Activate'));
      await tester.pumpAndSettle();

      final updated = await getDetails(productId);

      expect(updated.product.isActive, isTrue);
      expect(find.byTooltip('Deactivate product'), findsOneWidget);
      expect(find.text('Product activated successfully.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deactivates a variant without deactivating its product', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final original = await getDetails(productId);
      final originalVariant = original.variants.single;

      expect(original.product.isActive, isTrue);
      expect(originalVariant.isActive, isTrue);

      await pumpDetails(tester, productId: productId);

      await tester.tap(find.byTooltip('Deactivate variant'));
      await tester.pumpAndSettle();

      expect(find.text('Deactivate variant?'), findsOneWidget);

      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();

      final updated = await getDetails(productId);
      final updatedVariant = updated.variants.single;

      expect(updated.product.isActive, isTrue);
      expect(updatedVariant.isActive, isFalse);

      expect(updatedVariant.id, originalVariant.id);
      expect(updatedVariant.name, originalVariant.name);
      expect(updatedVariant.costPrice, originalVariant.costPrice);
      expect(updatedVariant.sellingPrice, originalVariant.sellingPrice);
      expect(updatedVariant.unit, originalVariant.unit);
      expect(updatedVariant.trackStock, originalVariant.trackStock);

      expect(find.byTooltip('Deactivate product'), findsOneWidget);
      expect(find.byTooltip('Activate variant'), findsOneWidget);
      expect(find.text('Variant deactivated successfully.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('activates an inactive variant successfully', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final original = await getDetails(productId);
      final variantId = original.variants.single.id;

      await productService.setVariantStatus(
        businessId: businessId,
        variantId: variantId,
        isActive: false,
      );

      await pumpDetails(tester, productId: productId);

      expect(find.byTooltip('Activate variant'), findsOneWidget);

      await tester.tap(find.byTooltip('Activate variant'));
      await tester.pumpAndSettle();

      expect(find.text('Activate variant?'), findsOneWidget);

      await tester.tap(find.text('Activate'));
      await tester.pumpAndSettle();

      final updated = await getDetails(productId);

      expect(updated.product.isActive, isTrue);
      expect(updated.variants.single.isActive, isTrue);
      expect(find.byTooltip('Deactivate variant'), findsOneWidget);
      expect(find.text('Variant activated successfully.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'does not change product status when confirmation is cancelled',
      (tester) async {
        await createBusiness();
        await createCategory();

        final productId = await createProduct();

        await pumpDetails(tester, productId: productId);

        await tester.tap(find.byTooltip('Deactivate product'));
        await tester.pumpAndSettle();

        expect(find.text('Deactivate product?'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        final unchanged = await getDetails(productId);

        expect(unchanged.product.isActive, isTrue);
        expect(unchanged.variants.single.isActive, isTrue);
        expect(find.byTooltip('Deactivate product'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'does not change variant status when confirmation is cancelled',
      (tester) async {
        await createBusiness();
        await createCategory();

        final productId = await createProduct();

        await pumpDetails(tester, productId: productId);

        await tester.tap(find.byTooltip('Deactivate variant'));
        await tester.pumpAndSettle();

        expect(find.text('Deactivate variant?'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        final unchanged = await getDetails(productId);

        expect(unchanged.product.isActive, isTrue);
        expect(unchanged.variants.single.isActive, isTrue);
        expect(find.byTooltip('Deactivate variant'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('hides status controls without products.update permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();

      await pumpDetails(
        tester,
        productId: productId,
        permissions: {'products.view'},
      );

      expect(find.byTooltip('Deactivate product'), findsNothing);
      expect(find.byTooltip('Activate product'), findsNothing);
      expect(find.byTooltip('Deactivate variant'), findsNothing);
      expect(find.byTooltip('Activate variant'), findsNothing);

      final unchanged = await getDetails(productId);

      expect(unchanged.product.isActive, isTrue);
      expect(unchanged.variants.single.isActive, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves product and variant data after status changes', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final original = await getDetails(productId);
      final originalVariant = original.variants.single;

      await pumpDetails(tester, productId: productId);

      // Deactivate the variant first.
      await tester.tap(find.byTooltip('Deactivate variant'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();

      // Deactivate the product independently.
      await tester.tap(find.byTooltip('Deactivate product'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();

      final updated = await getDetails(productId);
      final updatedVariant = updated.variants.single;

      expect(updated.product.isActive, isFalse);
      expect(updatedVariant.isActive, isFalse);

      // Product information must remain unchanged.
      expect(updated.product.name, original.product.name);
      expect(updated.product.description, original.product.description);
      expect(updated.product.categoryId, original.product.categoryId);

      // Variant information must remain unchanged.
      expect(updatedVariant.id, originalVariant.id);
      expect(updatedVariant.name, originalVariant.name);
      expect(updatedVariant.costPrice, originalVariant.costPrice);
      expect(updatedVariant.sellingPrice, originalVariant.sellingPrice);
      expect(updatedVariant.sku, originalVariant.sku);
      expect(updatedVariant.unit, originalVariant.unit);
      expect(updatedVariant.trackStock, originalVariant.trackStock);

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
