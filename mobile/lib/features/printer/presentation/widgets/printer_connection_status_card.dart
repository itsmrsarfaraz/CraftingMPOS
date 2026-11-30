import 'package:flutter/material.dart';

import '../../controllers/printer_settings_controller.dart';
import '../../models/printer_connection_state.dart';

class PrinterConnectionStatusCard extends StatelessWidget {
  const PrinterConnectionStatusCard({required this.controller, super.key});

  final PrinterSettingsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        final status = switch (controller.connectionState) {
          PrinterConnectionState.connected => (
            label: 'Connected',
            icon: Icons.check_circle,
            color: colors.primary,
          ),
          PrinterConnectionState.connecting => (
            label: 'Connecting',
            icon: Icons.sync,
            color: colors.tertiary,
          ),
          PrinterConnectionState.disconnecting => (
            label: 'Disconnecting',
            icon: Icons.sync,
            color: colors.secondary,
          ),
          PrinterConnectionState.error => (
            label: 'Connection error',
            icon: Icons.error_outline,
            color: colors.error,
          ),
          PrinterConnectionState.disconnected => (
            label: 'Disconnected',
            icon: Icons.cancel_outlined,
            color: colors.outline,
          ),
        };

        final configuration = controller.configuration;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      controller.isBluetoothReady
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth_disabled,
                      color: controller.isBluetoothReady
                          ? colors.primary
                          : colors.error,
                      size: 26,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Bluetooth', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            controller.isBluetoothReady
                                ? 'Bluetooth is ready'
                                : 'Bluetooth is unavailable or not enabled',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh paired devices',
                      onPressed: controller.isLoading
                          ? null
                          : () => controller.refreshPairedDevices(),
                      icon: controller.isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Row(
                  children: [
                    Icon(status.icon, color: status.color, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Printer connection',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            configuration?.printerName ??
                                'No preferred printer selected',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      status.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: status.color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '${controller.pairedDevices.length} paired '
                  'device(s) available',
                  style: theme.textTheme.bodySmall,
                ),
                if (controller.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    controller.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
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
