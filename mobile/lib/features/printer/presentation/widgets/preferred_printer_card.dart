import 'package:flutter/material.dart';

import '../../controllers/printer_settings_controller.dart';
import '../../models/printer_connection_state.dart';

class PreferredPrinterCard extends StatelessWidget {
  const PreferredPrinterCard({required this.controller, super.key});

  final PrinterSettingsController controller;

  Future<void> _confirmRemove(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Remove preferred printer?'),
          content: const Text(
            'This will disconnect the printer if connected and '
            'remove its saved configuration from this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await controller.clearConfiguration();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final configuration = controller.configuration;

        final isBusy =
            controller.isLoading ||
            controller.connectionState == PrinterConnectionState.connecting ||
            controller.connectionState == PrinterConnectionState.disconnecting;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Preferred printer', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                if (configuration == null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.print_disabled,
                          size: 36,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No printer selected',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose a paired printer above to save it '
                          'as your preferred printer.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: colors.primaryContainer,
                      child: Icon(
                        Icons.print,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    title: Text(
                      configuration.printerName,
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(configuration.printerAddress),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: isBusy || !controller.isBluetoothReady
                          ? null
                          : controller.isConnected
                          ? () => controller.disconnect()
                          : () => controller.connect(),
                      icon: Icon(
                        controller.isConnected
                            ? Icons.link_off
                            : Icons.bluetooth_connected,
                      ),
                      label: Text(
                        controller.isConnected
                            ? 'Disconnect printer'
                            : 'Connect printer',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: isBusy ? null : () => _confirmRemove(context),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove preferred printer'),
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
