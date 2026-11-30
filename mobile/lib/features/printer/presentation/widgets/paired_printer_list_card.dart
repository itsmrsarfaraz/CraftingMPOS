import 'package:flutter/material.dart';

import '../../controllers/printer_settings_controller.dart';

class PairedPrinterListCard extends StatelessWidget {
  const PairedPrinterListCard({required this.controller, super.key});

  final PrinterSettingsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final devices = controller.pairedDevices;
        final selectedAddress = controller.configuration?.printerAddress;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.devices),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Paired Bluetooth printers',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '${devices.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Select a printer that has already been paired '
                  'with this Android device.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (!controller.isBluetoothReady)
                  const _EmptyPrinterState(
                    icon: Icons.bluetooth_disabled,
                    title: 'Bluetooth is not ready',
                    message:
                        'Enable Bluetooth and grant the required '
                        'permission before discovering printers.',
                  )
                else if (devices.isEmpty)
                  const _EmptyPrinterState(
                    icon: Icons.print_disabled,
                    title: 'No paired printers found',
                    message:
                        'Pair your thermal printer in Android '
                        'Bluetooth settings, then refresh this list.',
                  )
                else
                  ...devices.map((device) {
                    final isSelected = selectedAddress == device.address;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: Ink(
                          decoration: BoxDecoration(
                            color: isSelected
                                ? colors.primaryContainer.withValues(
                                    alpha: 0.45,
                                  )
                                : colors.surface,
                            border: Border.all(
                              color: isSelected
                                  ? colors.primary
                                  : colors.outlineVariant,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            leading: Icon(
                              Icons.print,
                              color: isSelected
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                            title: Text(
                              device.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(device.address),
                            trailing: isSelected
                                ? Icon(
                                    Icons.check_circle,
                                    color: colors.primary,
                                  )
                                : const Icon(Icons.chevron_right),
                            enabled: !controller.isLoading,
                            onTap: controller.isLoading
                                ? null
                                : () async {
                                    await controller.selectPrinter(device);
                                  },
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EmptyPrinterState extends StatelessWidget {
  const _EmptyPrinterState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
