import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/products/presentation/variant_edit_screen.dart';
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

  Future<String> createProduct({String name = 'Mineral Water'}) {
    return productService.createProduct(
      businessId: businessId,
      name: name,
      variantName: '1 Litre',
      categoryId: categoryId,
      description: 'Test product',
      costPrice: 5000,
      sellingPrice: 7000,
    );
  }

  Future<ProductVariant> getVariant(String productId) async {
    final details = await productService.getProductDetails(
      businessId: businessId,
      productId: productId,
    );

    if (details == null || details.variants.isEmpty) {
      throw StateError('Test variant was not found.');
    }

    return details.variants.single;
  }

  Future<ApplicationSessionController> createController({
    Set<String> permissions = const {'products.view', 'products.update'},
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

  Future<void> pumpEditor(
    WidgetTester tester, {
    String? productId,
    ProductVariant? variant,
    Set<String> permissions = const {'products.view', 'products.update'},
  }) async {
    final resolvedProductId = productId ?? variant?.productId;

    if (resolvedProductId == null) {
      throw ArgumentError('Either productId or variant must be provided.');
    }

    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createController(permissions: permissions);

    await tester.pumpWidget(
      MaterialApp(
        home: VariantEditorHost(
          controller: controller,
          productService: productService,
          productId: resolvedProductId,
          variant: variant,
        ),
      ),
    );

    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
  }

  group('VariantEditScreen', () {
    testWidgets('updates variant information successfully', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final originalVariant = await getVariant(productId);

      await pumpEditor(tester, variant: originalVariant);

      expect(find.text('Edit Variant'), findsOneWidget);

      final fields = find.byType(TextFormField);

      await tester.enterText(fields.at(0), 'Premium 1 Litre');
      await tester.enterText(fields.at(1), 'WATER-001');
      await tester.enterText(fields.at(2), 'Size: 1 Litre');
      await tester.enterText(fields.at(3), 'bottle');
      await tester.enterText(fields.at(4), '82.50');
      await tester.enterText(fields.at(5), '109.99');

      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Updated'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final updatedVariant = await getVariant(productId);

      expect(updatedVariant.id, originalVariant.id);
      expect(updatedVariant.name, 'Premium 1 Litre');
      expect(updatedVariant.sku, 'WATER-001');
      expect(updatedVariant.attributes, 'Size: 1 Litre');
      expect(updatedVariant.unit, 'bottle');
      expect(updatedVariant.costPrice, 8250);
      expect(updatedVariant.sellingPrice, 10999);
      expect(updatedVariant.trackStock, isFalse);

      // Variant editing must not change its active status.
      expect(updatedVariant.isActive, originalVariant.isActive);
    });

    testWidgets('validates required variant name', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final originalVariant = await getVariant(productId);

      await pumpEditor(tester, variant: originalVariant);

      await tester.enterText(find.byType(TextFormField).at(0), ' ');

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Variant name is required.'), findsOneWidget);

      final unchangedVariant = await getVariant(productId);

      expect(unchangedVariant.name, originalVariant.name);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects price with more than two decimal places', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final variant = await getVariant(productId);

      await pumpEditor(tester, variant: variant);

      await tester.enterText(find.byType(TextFormField).at(4), '12.345');

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a valid price with up to 2 decimal places.'),
        findsOneWidget,
      );

      final unchangedVariant = await getVariant(productId);

      expect(unchangedVariant.costPrice, variant.costPrice);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects prices exceeding signed 64-bit range', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final variant = await getVariant(productId);

      await pumpEditor(tester, variant: variant);

      await tester.enterText(
        find.byType(TextFormField).at(4),
        '999999999999999999999999999999',
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a valid price with up to 2 decimal places.'),
        findsOneWidget,
      );

      final unchangedVariant = await getVariant(productId);

      expect(unchangedVariant.costPrice, variant.costPrice);
      expect(tester.takeException(), isNull);
    });

    testWidgets('denies editing without products.update permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final variant = await getVariant(productId);

      await pumpEditor(
        tester,
        variant: variant,
        permissions: {'products.view'},
      );

      expect(
        find.text('You do not have permission to edit variants.'),
        findsOneWidget,
      );
      expect(find.text('Save Changes'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('clears optional SKU and attributes', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final originalVariant = await getVariant(productId);

      await productService.updateVariant(
        businessId: businessId,
        variantId: originalVariant.id,
        name: originalVariant.name,
        sku: 'OLD-SKU',
        attributes: 'Old attributes',
        unit: originalVariant.unit,
        costPrice: originalVariant.costPrice,
        sellingPrice: originalVariant.sellingPrice,
        trackStock: originalVariant.trackStock,
      );

      final variant = await getVariant(productId);

      await pumpEditor(tester, variant: variant);

      await tester.enterText(find.byType(TextFormField).at(1), '');

      await tester.enterText(find.byType(TextFormField).at(2), '');

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final updatedVariant = await getVariant(productId);

      expect(updatedVariant.sku, isNull);
      expect(updatedVariant.attributes, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects duplicate SKU within the same business', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final firstProductId = await createProduct(name: 'First Product');

      final secondProductId = await createProduct(name: 'Second Product');

      final firstVariant = await getVariant(firstProductId);
      final secondVariant = await getVariant(secondProductId);

      await productService.updateVariant(
        businessId: businessId,
        variantId: secondVariant.id,
        name: secondVariant.name,
        sku: 'DUPLICATE-SKU',
        attributes: secondVariant.attributes,
        unit: secondVariant.unit,
        costPrice: secondVariant.costPrice,
        sellingPrice: secondVariant.sellingPrice,
        trackStock: secondVariant.trackStock,
      );

      await pumpEditor(tester, variant: firstVariant);

      await tester.enterText(find.byType(TextFormField).at(1), 'DUPLICATE-SKU');

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('SKU already exists in this business.'), findsOneWidget);

      final unchangedVariant = await getVariant(firstProductId);

      expect(unchangedVariant.sku, firstVariant.sku);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('shows creation mode when no variant is supplied', (
    tester,
  ) async {
    await createBusiness();
    await createCategory();

    final productId = await createProduct();

    await pumpEditor(tester, productId: productId);

    expect(find.text('Add Variant'), findsOneWidget);
    expect(find.text('Create Variant'), findsOneWidget);
    expect(find.text('Edit Variant'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creates an additional variant successfully', (tester) async {
    await createBusiness();
    await createCategory();

    final productId = await createProduct();
    final originalVariant = await getVariant(productId);

    await pumpEditor(tester, productId: productId);

    expect(find.text('Add Variant'), findsOneWidget);

    final fields = find.byType(TextFormField);

    await tester.enterText(fields.at(0), '500 ml Bottle');
    await tester.enterText(fields.at(1), 'WATER-500');
    await tester.enterText(fields.at(2), 'Size: 500 ml');
    await tester.enterText(fields.at(3), 'bottle');
    await tester.enterText(fields.at(4), '45.50');
    await tester.enterText(fields.at(5), '65.00');

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    await tester.tap(find.text('Create Variant'));
    await tester.pumpAndSettle();

    expect(find.text('Created'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final details = await productService.getProductDetails(
      businessId: businessId,
      productId: productId,
    );

    expect(details, isNotNull);
    expect(details!.variants, hasLength(2));

    final createdVariant = details.variants.singleWhere(
      (variant) => variant.sku == 'WATER-500',
    );

    expect(createdVariant.name, '500 ml Bottle');
    expect(createdVariant.attributes, 'Size: 500 ml');
    expect(createdVariant.unit, 'bottle');
    expect(createdVariant.costPrice, 4550);
    expect(createdVariant.sellingPrice, 6500);
    expect(createdVariant.trackStock, isFalse);
    expect(createdVariant.isActive, isTrue);

    // The original variant must remain untouched.
    final unchangedOriginal = details.variants.singleWhere(
      (variant) => variant.id == originalVariant.id,
    );

    expect(unchangedOriginal.name, originalVariant.name);
    expect(unchangedOriginal.sellingPrice, originalVariant.sellingPrice);
    expect(unchangedOriginal.sku, originalVariant.sku);
  });

  testWidgets('denies variant creation without products.update permission', (
    tester,
  ) async {
    await createBusiness();
    await createCategory();

    final productId = await createProduct();

    await pumpEditor(
      tester,
      productId: productId,
      permissions: {'products.view'},
    );

    expect(
      find.text('You do not have permission to add variants.'),
      findsOneWidget,
    );
    expect(find.text('Create Variant'), findsNothing);
    expect(tester.takeException(), isNull);

    final details = await productService.getProductDetails(
      businessId: businessId,
      productId: productId,
    );

    expect(details!.variants, hasLength(1));
  });
}

class VariantEditorHost extends StatefulWidget {
  const VariantEditorHost({
    super.key,
    required this.controller,
    required this.productService,
    required this.productId,
    this.variant,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final String productId;
  final ProductVariant? variant;

  @override
  State<VariantEditorHost> createState() => _VariantEditorHostState();
}

class _VariantEditorHostState extends State<VariantEditorHost> {
  String _result = '';

  Future<void> _openEditor() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VariantEditScreen(
          controller: widget.controller,
          productService: widget.productService,
          productId: widget.productId,
          variant: widget.variant,
          currencyCode: 'PKR',
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      if (result == true) {
        _result = widget.variant == null ? 'Created' : 'Updated';
      } else {
        _result = 'Not updated';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton(
              onPressed: _openEditor,
              child: const Text('Open editor'),
            ),
            Text(_result),
          ],
        ),
      ),
    );
  }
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
