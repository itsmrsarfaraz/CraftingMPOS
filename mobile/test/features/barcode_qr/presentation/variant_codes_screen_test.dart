import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/barcode_qr/services/product_code_service.dart';
import 'package:crafting_mpos/features/barcode_qr/presentation/variant_codes_screen.dart';
import 'package:crafting_mpos/features/barcode_qr/widgets/barcode_preview.dart';
import 'package:crafting_mpos/features/barcode_qr/widgets/qr_code_preview.dart';
import 'package:crafting_mpos/features/products/services/product_service.dart';
import 'package:crafting_mpos/features/session_management/models/authenticated_session.dart';
import 'package:crafting_mpos/features/session_management/services/session_service.dart';

void main() {
  late AppDatabase database;
  late ProductService productService;
  late ProductCodeService codeService;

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

  const fullPermissions = {'products.view', 'products.update'};

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    productService = ProductService(database);
    codeService = ProductCodeService(database);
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

  Future<String> createProduct() async {
    return productService.createProduct(
      businessId: businessId,
      name: 'Mineral Water',
      variantName: '1 Litre',
      costPrice: 5000,
      sellingPrice: 7000,
    );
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

  Future<void> pumpCodesScreen(
    WidgetTester tester, {
    required String productId,
    Set<String> permissions = fullPermissions,
  }) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = await createController(permissions: permissions);

    final variants = await productService.getProductVariants(
      businessId: businessId,
      productId: productId,
    );

    expect(variants, isNotEmpty);

    await tester.pumpWidget(
      MaterialApp(
        home: VariantCodesScreen(
          controller: controller,
          variant: variants.single,
          productCodeService: codeService,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(VariantCodesScreen), findsOneWidget);
    expect(find.text('Screen test placeholder'), findsNothing);
  }

  group('VariantCodesScreen', () {
    testWidgets('loads the authenticated business session', (tester) async {
      await createBusiness();
      final productId = await createProduct();

      await pumpCodesScreen(tester, productId: productId);

      final screen = tester.widget<VariantCodesScreen>(
        find.byType(VariantCodesScreen),
      );

      expect(screen.variant.name, '1 Litre');
      expect(tester.takeException(), isNull);
    });

    testWidgets('creates a code fixture successfully', (tester) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      final codeId = await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: '1234567890123',
        isPrimary: true,
      );

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codeId, isNotEmpty);
      expect(codes, hasLength(1));
      expect(codes.single.isPrimary, isTrue);
    });

    testWidgets('displays the empty state when no codes are registered', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      await pumpCodesScreen(tester, productId: productId);

      expect(find.text('Manage Codes'), findsOneWidget);
      expect(find.text('1 Litre'), findsOneWidget);
      expect(find.text('No codes registered'), findsOneWidget);
      expect(
        find.text('Add a barcode or QR code to identify this product variant.'),
        findsOneWidget,
      );
      expect(find.text('Add first code'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('displays an existing CODE128 code and its primary status', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: '1234567890123',
        codeType: 'CODE128',
        isPrimary: true,
      );

      await pumpCodesScreen(tester, productId: productId);

      expect(find.text('1 registered code'), findsOneWidget);
      expect(find.text('CODE128 Barcode'), findsOneWidget);
      expect(find.text('1234567890123'), findsOneWidget);
      expect(find.text('Primary'), findsOneWidget);
      expect(find.byType(BarcodePreview), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('adds a second code without making it primary', (tester) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'FIRST-CODE-001',
        isPrimary: true,
      );

      await pumpCodesScreen(tester, productId: productId);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Code value'),
        'SECOND-CODE-002',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Add code'));
      await tester.pumpAndSettle();

      expect(find.text('FIRST-CODE-001'), findsOneWidget);
      expect(find.text('SECOND-CODE-002'), findsOneWidget);

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, hasLength(2));
      expect(codes.where((code) => code.isPrimary).map((code) => code.code), [
        'FIRST-CODE-001',
      ]);

      expect(tester.takeException(), isNull);
    });

    testWidgets('hides code management actions without update permission', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: '1234567890123',
        isPrimary: true,
      );

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: '9876543210123',
      );

      await pumpCodesScreen(
        tester,
        productId: productId,
        permissions: {'products.view'},
      );

      expect(
        find.text(
          'You have view-only access. Contact an administrator if you need to manage product codes.',
        ),
        findsOneWidget,
      );
      expect(find.text('Add code'), findsNothing);
      expect(find.text('Add first code'), findsNothing);
      expect(find.text('Set primary'), findsNothing);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Delete'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('2 registered codes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('displays an existing QR code and its preview', (tester) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'https://craftingcolons.com/product/123',
        codeType: 'QR',
        isPrimary: true,
      );

      await pumpCodesScreen(tester, productId: productId);

      expect(find.text('QR Code'), findsOneWidget);
      expect(
        find.text('https://craftingcolons.com/product/123'),
        findsOneWidget,
      );
      expect(find.text('Primary'), findsOneWidget);
      expect(find.byType(QrCodePreview), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('adds the first code through the UI and makes it primary', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await pumpCodesScreen(tester, productId: productId);

      await tester.tap(find.text('Add first code'));
      await tester.pumpAndSettle();

      expect(find.text('Add code'), findsNWidgets(3));
      expect(find.text('Code value'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), '1234567890123');

      await tester.tap(find.widgetWithText(FilledButton, 'Add code'));
      await tester.pumpAndSettle();

      expect(find.text('CODE128 Barcode'), findsOneWidget);
      expect(find.text('1234567890123'), findsOneWidget);
      expect(find.text('Primary'), findsOneWidget);
      expect(find.byType(BarcodePreview), findsOneWidget);
      expect(find.text('Code added and set as primary.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, hasLength(1));
      expect(codes.single.code, '1234567890123');
      expect(codes.single.codeType, 'CODE128');
      expect(codes.single.isPrimary, isTrue);
    });

    testWidgets('changes the primary code successfully', (tester) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'FIRST-CODE-001',
        isPrimary: true,
      );

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'SECOND-CODE-002',
      );

      await pumpCodesScreen(tester, productId: productId);

      final secondCodeCard = find.ancestor(
        of: find.text('SECOND-CODE-002'),
        matching: find.byType(Card),
      );

      await tester.tap(
        find.descendant(of: secondCodeCard, matching: find.text('Set primary')),
      );

      await tester.pumpAndSettle();

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes.where((code) => code.isPrimary).map((code) => code.code), [
        'SECOND-CODE-002',
      ]);

      expect(tester.takeException(), isNull);
    });

    testWidgets('edits an existing code without changing primary status', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'ORIGINAL-CODE-001',
        isPrimary: true,
      );

      await pumpCodesScreen(tester, productId: productId);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Code value'),
        'UPDATED-CODE-001',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await tester.pumpAndSettle();

      expect(find.text('UPDATED-CODE-001'), findsOneWidget);
      expect(find.text('ORIGINAL-CODE-001'), findsNothing);
      expect(find.text('Primary'), findsOneWidget);

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, hasLength(1));
      expect(codes.single.code, 'UPDATED-CODE-001');
      expect(codes.single.isPrimary, isTrue);

      expect(tester.takeException(), isNull);
    });

    testWidgets('deletes a code without promoting another code', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'PRIMARY-CODE-001',
        isPrimary: true,
      );

      await codeService.createCode(
        businessId: businessId,
        variantId: variant.id,
        code: 'SECONDARY-CODE-002',
      );

      await pumpCodesScreen(tester, productId: productId);

      final secondaryCodeCard = find.ancestor(
        of: find.text('SECONDARY-CODE-002'),
        matching: find.byType(Card),
      );

      await tester.tap(
        find.descendant(of: secondaryCodeCard, matching: find.text('Delete')),
      );

      await tester.pumpAndSettle();

      // Confirm the deletion dialog.
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('SECONDARY-CODE-002'), findsNothing);
      expect(find.text('PRIMARY-CODE-001'), findsOneWidget);

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, hasLength(1));
      expect(codes.single.code, 'PRIMARY-CODE-001');
      expect(codes.single.isPrimary, isTrue);

      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects unsupported Unicode characters for CODE128', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      await pumpCodesScreen(tester, productId: productId);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Code value'),
        'PRODUCT-اردو-001',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Add code'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'CODE128 supports only ASCII and Latin-1 characters. '
          'Choose QR for Unicode data.',
        ),
        findsOneWidget,
      );

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects empty and whitespace-only code values', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      await pumpCodesScreen(tester, productId: productId);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      final codeField = find.widgetWithText(TextFormField, 'Code value');

      await tester.enterText(codeField, '   ');

      await tester.tap(find.widgetWithText(FilledButton, 'Add code'));
      await tester.pumpAndSettle();

      expect(find.text('Code value is required.'), findsOneWidget);

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('accepts a code containing exactly 255 characters', (
      tester,
    ) async {
      await createBusiness();
      final productId = await createProduct();

      await pumpCodesScreen(tester, productId: productId);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      final code = 'A' * 255;

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Code value'),
        code,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Add code'));
      await tester.pumpAndSettle();

      final variant = (await productService.getProductVariants(
        businessId: businessId,
        productId: productId,
      )).single;

      final codes = await codeService.getVariantCodes(
        businessId: businessId,
        variantId: variant.id,
      );

      expect(codes, hasLength(1));
      expect(codes.single.code, code);
      expect(codes.single.isPrimary, isTrue);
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
  Future<AuthenticatedSession?> restoreSession() async => restoredSession;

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
