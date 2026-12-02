import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/features/setup/models/business_setup_request.dart';
import 'package:crafting_mpos/features/setup/models/business_setup_result.dart';
import 'package:crafting_mpos/features/setup/presentation/business_setup_screen.dart';
import 'package:crafting_mpos/features/setup/services/business_setup_service.dart';

class FakeBusinessSetupService implements BusinessSetupService {
  BusinessSetupRequest? receivedRequest;
  Object? errorToThrow;

  final result = const BusinessSetupResult(
    businessId: 'business-test',
    branchId: 'branch-test',
    ownerUserId: 'user-test',
    ownerRoleId: 'role-test',
  );

  @override
  Future<BusinessSetupResult> setupBusiness(
    BusinessSetupRequest request,
  ) async {
    receivedRequest = request;

    if (errorToThrow != null) {
      throw errorToThrow!;
    }

    return result;
  }
}

void main() {
  late FakeBusinessSetupService service;
  late BusinessSetupResult? completedResult;

  Future<void> pumpSetupScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: BusinessSetupScreen(
          businessSetupService: service,
          licensedBusinessName: 'Test Store',
          onSetupCompleted: (result) {
            completedResult = result;
          },
        ),
      ),
    );
  }

  Future<void> navigateToBranch(WidgetTester tester) async {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  Future<void> enterBranchDetails(WidgetTester tester) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Branch name'),
      'Main Branch',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Branch code'),
      'MAIN-01',
    );
  }

  Future<void> navigateToOwner(WidgetTester tester) async {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  Future<void> enterOwnerDetails(WidgetTester tester) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Owner full name'),
      'Test Owner',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'testowner',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'SecurePassword123!',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      'SecurePassword123!',
    );
  }

  setUp(() {
    service = FakeBusinessSetupService();
    completedResult = null;
  });

  group('BusinessSetupScreen', () {
    testWidgets('shows the licensed business name and PKR by default', (
      tester,
    ) async {
      await pumpSetupScreen(tester);

      expect(find.text('Set up your business'), findsOneWidget);
      expect(find.text('Business information'), findsOneWidget);
      expect(find.text('Licensed business name'), findsOneWidget);
      expect(find.text('Test Store'), findsOneWidget);
      expect(find.text('PKR — Pakistani Rupee'), findsOneWidget);

      final businessNameField = tester.widget<TextFormField>(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextFormField && widget.initialValue == 'Test Store',
        ),
      );

      final textField = tester.widget<TextField>(
        find.descendant(
          of: find.byWidget(businessNameField),
          matching: find.byType(TextField),
        ),
      );

      expect(textField.readOnly, isTrue);
    });

    testWidgets('allows selecting another business currency', (tester) async {
      await pumpSetupScreen(tester);

      await tester.tap(find.text('PKR — Pakistani Rupee'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('USD — US Dollar').last);
      await tester.pumpAndSettle();

      expect(find.text('USD — US Dollar'), findsOneWidget);
    });

    testWidgets('does not advance when branch details are empty', (
      tester,
    ) async {
      await pumpSetupScreen(tester);
      await navigateToBranch(tester);

      expect(find.text('First branch'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(
        find.text('Branch name must contain 2 to 100 characters.'),
        findsOneWidget,
      );
      expect(
        find.text('Branch code must contain 1 to 30 characters.'),
        findsOneWidget,
      );
      expect(find.text('First branch'), findsOneWidget);
      expect(service.receivedRequest, isNull);
    });

    testWidgets('navigates through all three setup steps', (tester) async {
      await pumpSetupScreen(tester);

      await navigateToBranch(tester);
      await enterBranchDetails(tester);
      await navigateToOwner(tester);

      expect(find.text('Owner account'), findsOneWidget);
      expect(find.text('Owner full name'), findsOneWidget);
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
    });

    testWidgets('rejects mismatched owner passwords', (tester) async {
      await pumpSetupScreen(tester);

      await navigateToBranch(tester);
      await enterBranchDetails(tester);
      await navigateToOwner(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Owner full name'),
        'Test Owner',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username'),
        'testowner',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'SecurePassword123!',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'DifferentPassword123!',
      );

      await tester.tap(find.text('Complete setup'));
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(service.receivedRequest, isNull);
      expect(completedResult, isNull);
    });

    testWidgets('submits the setup request and reports completion', (
      tester,
    ) async {
      await pumpSetupScreen(tester);

      await tester.tap(find.text('PKR — Pakistani Rupee'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD — US Dollar').last);
      await tester.pumpAndSettle();

      await navigateToBranch(tester);
      await enterBranchDetails(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Branch address (optional)'),
        'Islamabad',
      );

      await navigateToOwner(tester);
      await enterOwnerDetails(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email (optional)'),
        'owner@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone (optional)'),
        '+923001234567',
      );

      await tester.tap(find.text('Complete setup'));
      await tester.pumpAndSettle();

      expect(service.receivedRequest, isNotNull);
      expect(service.receivedRequest!.businessName, 'Test Store');
      expect(service.receivedRequest!.currencyCode, 'USD');
      expect(service.receivedRequest!.branchName, 'Main Branch');
      expect(service.receivedRequest!.branchCode, 'MAIN-01');
      expect(service.receivedRequest!.branchAddress, 'Islamabad');
      expect(service.receivedRequest!.ownerDisplayName, 'Test Owner');
      expect(service.receivedRequest!.ownerUsername, 'testowner');
      expect(service.receivedRequest!.ownerEmail, 'owner@example.com');
      expect(service.receivedRequest!.ownerPhone, '+923001234567');
      expect(service.receivedRequest!.ownerPassword, 'SecurePassword123!');

      expect(completedResult, same(service.result));
    });

    testWidgets('displays a friendly error when setup fails', (tester) async {
      service.errorToThrow = StateError('Business already configured.');

      await pumpSetupScreen(tester);

      await navigateToBranch(tester);
      await enterBranchDetails(tester);
      await navigateToOwner(tester);
      await enterOwnerDetails(tester);

      await tester.tap(find.text('Complete setup'));
      await tester.pumpAndSettle();

      expect(find.text('Business already configured.'), findsOneWidget);
      expect(completedResult, isNull);
    });
  });
}
