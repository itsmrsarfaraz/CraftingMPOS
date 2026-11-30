import 'package:flutter/material.dart';

import '../../models/receipt_print_result.dart';

class TestPrintCard extends StatefulWidget {
  const TestPrintCard({required this.isConnected, this.onTestPrint, super.key});

  final bool isConnected;
  final Future<ReceiptPrintResult> Function()? onTestPrint;

  @override
  State<TestPrintCard> createState() => _TestPrintCardState();
}

class _TestPrintCardState extends State<TestPrintCard> {
  bool _isPrinting = false;

  Future<void> _printTestReceipt() async {
    final callback = widget.onTestPrint;

    if (callback == null || !widget.isConnected || _isPrinting) {
      return;
    }

    setState(() => _isPrinting = true);

    String message;
    Color? backgroundColor;

    try {
      final result = await callback();

      switch (result.status) {
        case ReceiptPrintStatus.printed:
          message = 'Test receipt sent to the printer.';
          backgroundColor = Colors.green;
        case ReceiptPrintStatus.printerNotConnected:
          message = 'Printer is no longer connected.';
          backgroundColor = Colors.orange;
        case ReceiptPrintStatus.transmissionFailed:
          message = 'Failed to transmit the test receipt.';
          backgroundColor = Colors.red;
      }
    } catch (_) {
      message = 'An unexpected error occurred while printing.';
      backgroundColor = Colors.red;
    }

    if (!mounted) return;

    setState(() => _isPrinting = false);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: backgroundColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canPrint =
        widget.isConnected && widget.onTestPrint != null && !_isPrinting;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Test printing', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Send a sample receipt to verify the printer connection '
              'and receipt output.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: canPrint ? _printTestReceipt : null,
                icon: _isPrinting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.print_outlined),
                label: Text(_isPrinting ? 'Printing...' : 'Print test receipt'),
              ),
            ),
            if (!widget.isConnected) ...[
              const SizedBox(height: 10),
              Text(
                'Connect a printer before testing.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ] else if (widget.onTestPrint == null) ...[
              const SizedBox(height: 10),
              Text(
                'Test printing is not configured yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
