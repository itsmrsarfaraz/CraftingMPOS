import 'dart:async';

import 'package:flutter/material.dart';

import '../features/activation/controllers/license_activation_controller.dart';
import '../features/activation/models/license_activation_result.dart';
import '../features/activation/presentation/license_activation_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/setup/presentation/business_setup_screen.dart';
import 'app_bootstrap.dart';
import 'theme/app_theme.dart';

class CraftingMposApp extends StatefulWidget {
  const CraftingMposApp({required this.bootstrap, super.key});

  final AppBootstrap bootstrap;

  @override
  State<CraftingMposApp> createState() => _CraftingMposAppState();
}

class _CraftingMposAppState extends State<CraftingMposApp> {
  late Future<bool> _businessSetupFuture;
  bool _businessSetupCompleted = false;

  @override
  void initState() {
    super.initState();
    _businessSetupFuture = widget.bootstrap.isBusinessSetupComplete;
  }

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
    if (initialResult.status == LicenseActivationStatus.storedLicenseInvalid) {
      return const _InvalidLicenseScreen();
    }

    final activationResult = controller.result?.isSuccess == true
        ? controller.result!
        : initialResult;

    if (!activationResult.isSuccess) {
      return LicenseActivationScreen(controller: controller);
    }

    final activation = activationResult.activation;

    if (activation == null) {
      return const _InvalidLicenseScreen();
    }

    return FutureBuilder<bool>(
      future: _businessSetupFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _BusinessSetupCheckError(
            onRetry: () {
              setState(() {
                _businessSetupFuture = widget.bootstrap.isBusinessSetupComplete;
              });
            },
          );
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.data == true || _businessSetupCompleted) {
          return const DashboardScreen();
        }

        return BusinessSetupScreen(
          businessSetupService: widget.bootstrap.businessSetupService,
          licensedBusinessName: activation.claims.businessName,
          onSetupCompleted: (_) {
            setState(() {
              _businessSetupCompleted = true;
            });
          },
        );
      },
    );
  }
}

class _BusinessSetupCheckError extends StatelessWidget {
  const _BusinessSetupCheckError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 16),
                Text(
                  'Unable to check business setup',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Please check your local database and try again.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      ),
    );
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
