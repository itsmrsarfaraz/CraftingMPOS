import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/authentication/models/authenticated_user.dart';
import 'package:crafting_mpos/features/authentication/models/authentication_result.dart';
import 'package:crafting_mpos/features/authentication/services/authentication_service.dart';
import 'package:crafting_mpos/features/authorization/services/authorization_service.dart';
import 'package:crafting_mpos/features/products/models/product_details.dart';
import 'package:crafting_mpos/features/products/presentation/product_edit_screen.dart';
import 'package:crafting_mpos/features/products/services/product_image_storage_service.dart';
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

  Future<String> createProduct({String? imagePath}) async {
    return productService.createProduct(
      businessId: businessId,
      name: 'Mineral Water',
      variantName: '1 Litre',
      categoryId: categoryId,
      description: 'Original description',
      imagePath: imagePath,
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
    required ProductDetails details,
    Set<String> permissions = const {'products.view', 'products.update'},
    ProductImageStorageService? imageStorageService,
    ProductService? editorProductService,
  }) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = await createController(permissions: permissions);

    await tester.pumpWidget(
      MaterialApp(
        home: ProductEditorHost(
          controller: controller,
          productService: editorProductService ?? productService,
          database: database,
          details: details,
          imageStorageService: imageStorageService,
        ),
      ),
    );

    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
  }

  group('ProductEditScreen', () {
    testWidgets('updates product information successfully', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final originalDetails = await getDetails(productId);
      final originalVariant = originalDetails.variants.single;

      await pumpEditor(tester, details: originalDetails);

      expect(find.text('Edit Product'), findsOneWidget);
      expect(find.text('Mineral Water'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mineral Water'),
        'Premium Mineral Water',
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Original description'),
        'Updated product description',
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Updated'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final updatedDetails = await getDetails(productId);

      expect(updatedDetails.product.name, 'Premium Mineral Water');
      expect(updatedDetails.product.description, 'Updated product description');
      expect(updatedDetails.product.categoryId, categoryId);

      // Editing product information must not modify its variant.
      expect(updatedDetails.variants, hasLength(1));
      expect(updatedDetails.variants.single.id, originalVariant.id);
      expect(updatedDetails.variants.single.name, originalVariant.name);
      expect(
        updatedDetails.variants.single.costPrice,
        originalVariant.costPrice,
      );
      expect(
        updatedDetails.variants.single.sellingPrice,
        originalVariant.sellingPrice,
      );
      expect(
        updatedDetails.variants.single.trackStock,
        originalVariant.trackStock,
      );
    });

    testWidgets('validates required product name', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final details = await getDetails(productId);

      await pumpEditor(tester, details: details);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mineral Water'),
        ' ',
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Product name is required.'), findsOneWidget);

      final unchangedDetails = await getDetails(productId);
      expect(unchangedDetails.product.name, 'Mineral Water');
      expect(tester.takeException(), isNull);
    });

    testWidgets('denies editing without products.update permission', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final details = await getDetails(productId);

      await pumpEditor(
        tester,
        details: details,
        permissions: {'products.view'},
      );

      expect(
        find.text('You do not have permission to edit products.'),
        findsOneWidget,
      );
      expect(find.text('Save Changes'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('clears optional description when saved empty', (tester) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final details = await getDetails(productId);

      await pumpEditor(tester, details: details);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Original description'),
        '',
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final updatedDetails = await getDetails(productId);

      expect(updatedDetails.product.description, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deletes staged image when editing is cancelled', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final details = await getDetails(productId);

      const stagedImagePath = '/test/product_staged.jpg';

      final imageStorage = FakeProductImageStorageService(
        pickedImagePath: stagedImagePath,
      );

      await pumpEditor(
        tester,
        details: details,
        imageStorageService: imageStorage,
      );

      await tester.tap(find.text('Add image'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();

      expect(find.text('Product image selected'), findsOneWidget);

      // Leave the editor without saving.
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(imageStorage.deletedImagePaths, contains(stagedImagePath));

      // The product itself must remain unchanged.
      final unchangedDetails = await getDetails(productId);
      expect(unchangedDetails.product.imagePath, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('retains staged image after failed save until cancellation', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      final productId = await createProduct();
      final details = await getDetails(productId);

      const stagedImagePath = '/test/product_staged.jpg';

      final imageStorage = FakeProductImageStorageService(
        pickedImagePath: stagedImagePath,
      );

      await pumpEditor(
        tester,
        details: details,
        imageStorageService: imageStorage,
        editorProductService: FailingProductService(database),
      );

      await tester.tap(find.text('Add image'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(
        find.text('Product could not be updated. It may no longer exist.'),
        findsOneWidget,
      );

      // Failed save must not delete the staged image.
      expect(imageStorage.deletedImagePaths, isEmpty);

      // The database must remain unchanged.
      final unchangedDetails = await getDetails(productId);
      expect(unchangedDetails.product.imagePath, isNull);

      // Leaving the editor now cleans up the staged image.
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(imageStorage.deletedImagePaths, contains(stagedImagePath));
      expect(tester.takeException(), isNull);
    });

    testWidgets('deletes original image only after successful replacement', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      const originalPath = '/test/product_original.jpg';
      const replacementPath = '/test/product_replacement.jpg';

      final productId = await createProduct(imagePath: originalPath);
      final details = await getDetails(productId);

      final imageStorage = FakeProductImageStorageService(
        pickedImagePath: replacementPath,
      );

      await pumpEditor(
        tester,
        details: details,
        imageStorageService: imageStorage,
      );

      await tester.tap(find.text('Change image'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();

      expect(find.text('Product image selected'), findsOneWidget);

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final updatedDetails = await getDetails(productId);

      expect(updatedDetails.product.imagePath, replacementPath);
      expect(imageStorage.deletedImagePaths, [originalPath]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deletes original image after successful removal', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      const originalPath = '/test/product_original.jpg';

      final productId = await createProduct(imagePath: originalPath);
      final details = await getDetails(productId);

      final imageStorage = FakeProductImageStorageService();

      await pumpEditor(
        tester,
        details: details,
        imageStorageService: imageStorage,
      );

      await tester.tap(find.text('Remove image'));
      await tester.pumpAndSettle();

      expect(find.text('No product image'), findsOneWidget);

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      final updatedDetails = await getDetails(productId);

      expect(updatedDetails.product.imagePath, isNull);
      expect(imageStorage.deletedImagePaths, [originalPath]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves original image after failed replacement', (
      tester,
    ) async {
      await createBusiness();
      await createCategory();

      const originalPath = '/test/product_original.jpg';
      const replacementPath = '/test/product_replacement.jpg';

      final productId = await createProduct(imagePath: originalPath);
      final details = await getDetails(productId);

      final imageStorage = FakeProductImageStorageService(
        pickedImagePath: replacementPath,
      );

      await pumpEditor(
        tester,
        details: details,
        imageStorageService: imageStorage,
        editorProductService: FailingProductService(database),
      );

      await tester.tap(find.text('Change image'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(
        find.text('Product could not be updated. It may no longer exist.'),
        findsOneWidget,
      );

      expect(imageStorage.deletedImagePaths, isEmpty);

      final unchangedDetails = await getDetails(productId);
      expect(unchangedDetails.product.imagePath, originalPath);

      // Cancel editing: only the staged replacement should be deleted.
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(imageStorage.deletedImagePaths, [replacementPath]);
      expect(tester.takeException(), isNull);
    });
  });
}

class ProductEditorHost extends StatefulWidget {
  const ProductEditorHost({
    super.key,
    required this.controller,
    required this.productService,
    required this.database,
    required this.details,
    this.imageStorageService,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;
  final ProductDetails details;
  final ProductImageStorageService? imageStorageService;

  @override
  State<ProductEditorHost> createState() => _ProductEditorHostState();
}

class _ProductEditorHostState extends State<ProductEditorHost> {
  String _result = '';

  Future<void> _openEditor() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditScreen(
          controller: widget.controller,
          productService: widget.productService,
          database: widget.database,
          details: widget.details,
          imageStorageService: widget.imageStorageService,
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      _result = result == true ? 'Updated' : 'Not updated';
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

class EditorHost extends StatefulWidget {
  const EditorHost({
    super.key,
    required this.controller,
    required this.productService,
    required this.database,
    required this.details,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;
  final ProductDetails details;

  @override
  State<EditorHost> createState() => _EditorHostState();
}

class _EditorHostState extends State<EditorHost> {
  String _result = '';

  Future<void> _openEditor() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditScreen(
          controller: widget.controller,
          productService: widget.productService,
          database: widget.database,
          details: widget.details,
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      _result = result == true ? 'Updated' : 'Not updated';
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

class FakeProductImageStorageService extends ProductImageStorageService {
  FakeProductImageStorageService({this.pickedImagePath});

  final String? pickedImagePath;
  final List<String> deletedImagePaths = [];

  @override
  Future<String?> pickAndStore({required ImageSource source}) async {
    return pickedImagePath;
  }

  @override
  Future<void> deleteOwnedImage(String? imagePath) async {
    if (imagePath != null) {
      deletedImagePaths.add(imagePath);
    }
  }
}

class FailingProductService extends ProductService {
  FailingProductService(super.database);

  @override
  Future<bool> updateProduct({
    required String businessId,
    required String productId,
    required String name,
    required String? categoryId,
    required String? description,
    required String? imagePath,
  }) async {
    return false;
  }
}
