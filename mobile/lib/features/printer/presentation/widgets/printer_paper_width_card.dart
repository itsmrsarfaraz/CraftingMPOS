import 'package:flutter/material.dart';

import '../../controllers/printer_settings_controller.dart';
import '../../models/printer_configuration.dart';

class PrinterPaperWidthCard extends StatelessWidget {
  const PrinterPaperWidthCard({required this.controller, super.key});

  final PrinterSettingsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final theme = Theme.of(context);
        final configuration = controller.configuration;
        final selectedWidth = configuration?.paperWidth;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Paper width', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Choose the paper size supported by your thermal printer.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<PrinterPaperWidth>(
                    segments: const [
                      ButtonSegment(
                        value: PrinterPaperWidth.mm58,
                        label: Text('58 mm'),
                        icon: Icon(Icons.receipt),
                      ),
                      ButtonSegment(
                        value: PrinterPaperWidth.mm80,
                        label: Text('80 mm'),
                        icon: Icon(Icons.receipt_long),
                      ),
                    ],
                    selected: <PrinterPaperWidth>{
                      selectedWidth ?? PrinterPaperWidth.mm58,
                    },
                    onSelectionChanged:
                        configuration == null || controller.isLoading
                        ? null
                        : (selection) {
                            controller.setPaperWidth(selection.first);
                          },
                  ),
                ),
                if (configuration == null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Select a preferred printer before configuring paper width.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
