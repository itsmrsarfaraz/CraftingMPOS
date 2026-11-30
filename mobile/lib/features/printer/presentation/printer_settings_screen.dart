import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/printer_settings_controller.dart';
import 'widgets/printer_connection_status_card.dart';
import 'widgets/paired_printer_list_card.dart';
import 'widgets/printer_paper_width_card.dart';
import 'widgets/preferred_printer_card.dart';
import '../models/receipt_print_result.dart';
import 'widgets/test_print_card.dart';

class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({
    required this.controller,
    this.onTestPrint,
    super.key,
  });

  final PrinterSettingsController controller;
  final Future<ReceiptPrintResult> Function()? onTestPrint;

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.load());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Printer Settings')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 600 ? 16.0 : 32.0;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Manage your printer',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Connect a Bluetooth thermal printer, '
                        'configure paper size, and manage receipt '
                        'and product label printing.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      PrinterConnectionStatusCard(
                        controller: widget.controller,
                      ),
                      const SizedBox(height: 16),
                      PairedPrinterListCard(controller: widget.controller),
                      const SizedBox(height: 16),
                      PrinterPaperWidthCard(controller: widget.controller),
                      ListenableBuilder(
                        listenable: widget.controller,
                        builder: (context, child) {
                          return TestPrintCard(
                            isConnected: widget.controller.isConnected,
                            onTestPrint: widget.onTestPrint,
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      PreferredPrinterCard(controller: widget.controller),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
