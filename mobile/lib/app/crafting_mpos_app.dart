import 'dart:async';

import 'package:flutter/material.dart';

import '../features/activation/controllers/license_activation_controller.dart';
import '../features/activation/models/license_activation_result.dart';
import '../features/activation/presentation/license_activation_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import 'app_bootstrap.dart';
import 'theme/app_theme.dart';

class CraftingMposApp extends StatefulWidget {
  const CraftingMposApp({required this.bootstrap, super.key});

  final AppBootstrap bootstrap;

  @override
  State<CraftingMposApp> createState() => _CraftingMposAppState();
}

class _CraftingMposAppState extends State<CraftingMposApp> {
  @override
  void dispose() {
    unawaited(widget.bootstrap.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CraftingMPOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: ListenableBuilder(
        listenable: widget.bootstrap.activationController,
        builder: (context, _) {
          return _buildHome(
            widget.bootstrap.initialActivationResult,
            widget.bootstrap.activationController,
          );
        },
      ),
    );
  }

  Widget _buildHome(
    LicenseActivationResult initialResult,
    LicenseActivationController controller,
  ) {
    if (controller.result?.isSuccess == true || initialResult.isSuccess) {
      return const DashboardScreen();
    }

    final status = initialResult.status;

    if (status == LicenseActivationStatus.storedLicenseInvalid) {
      return const _InvalidLicenseScreen();
    }

    return LicenseActivationScreen(controller: controller);
  }
}

class _InvalidLicenseScreen extends StatelessWidget {
  const _InvalidLicenseScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.gpp_bad_outlined,
                    size: 64,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'License Verification Failed',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'The stored license could not be verified. '
                    'Application access has been restricted. '
                    'Please contact Crafting Colons support for assistance.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
