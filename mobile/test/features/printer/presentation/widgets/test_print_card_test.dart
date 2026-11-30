import 'package:crafting_mpos/features/printer/models/receipt_print_result.dart';
import 'package:crafting_mpos/features/printer/presentation/widgets/test_print_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSubject({
    bool isConnected = true,
    Future<ReceiptPrintResult> Function()? onTestPrint,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: TestPrintCard(isConnected: isConnected, onTestPrint: onTestPrint),
      ),
    );
  }

  group('TestPrintCard', () {
    testWidgets('prints a test receipt successfully', (tester) async {
      var callCount = 0;

      await tester.pumpWidget(
        buildSubject(
          onTestPrint: () async {
            callCount++;
            return const ReceiptPrintResult(status: ReceiptPrintStatus.printed);
          },
        ),
      );

      await tester.tap(find.text('Print test receipt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(callCount, 1);
      expect(find.text('Test receipt sent to the printer.'), findsOneWidget);
    });

    testWidgets('shows an error when transmission fails', (tester) async {
      await tester.pumpWidget(
        buildSubject(
          onTestPrint: () async => const ReceiptPrintResult(
            status: ReceiptPrintStatus.transmissionFailed,
          ),
        ),
      );

      await tester.tap(find.text('Print test receipt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Failed to transmit the test receipt.'), findsOneWidget);
    });

    testWidgets('shows a message when printer disconnects', (tester) async {
      await tester.pumpWidget(
        buildSubject(
          onTestPrint: () async => const ReceiptPrintResult(
            status: ReceiptPrintStatus.printerNotConnected,
          ),
        ),
      );

      await tester.tap(find.text('Print test receipt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Printer is no longer connected.'), findsOneWidget);
    });

    testWidgets('handles unexpected printing exceptions', (tester) async {
      await tester.pumpWidget(
        buildSubject(
          onTestPrint: () async {
            throw Exception('Printer error');
          },
        ),
      );

      await tester.tap(find.text('Print test receipt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text('An unexpected error occurred while printing.'),
        findsOneWidget,
      );
    });

    testWidgets('disables printing when printer is disconnected', (
      tester,
    ) async {
      await tester.pumpWidget(buildSubject(isConnected: false));

      final button = tester.widget<FilledButton>(find.byType(FilledButton));

      expect(button.onPressed, isNull);
      expect(find.text('Connect a printer before testing.'), findsOneWidget);
    });

    testWidgets('disables printing when callback is not configured', (
      tester,
    ) async {
      await tester.pumpWidget(buildSubject());

      final button = tester.widget<FilledButton>(find.byType(FilledButton));

      expect(button.onPressed, isNull);
      expect(find.text('Test printing is not configured yet.'), findsOneWidget);
    });
  });
}
