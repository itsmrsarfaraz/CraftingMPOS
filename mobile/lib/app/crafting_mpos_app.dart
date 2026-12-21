import 'dart:async';

import 'package:flutter/material.dart';

import '../features/activation/controllers/license_activation_controller.dart';
import '../features/activation/models/license_activation_result.dart';
import '../features/activation/presentation/license_activation_screen.dart';
import '../features/authentication/presentation/login_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/session_management/presentation/branch_selection_screen.dart';
import '../features/setup/presentation/business_setup_screen.dart';
import '../features/products/presentation/products_screen.dart';
import '../features/pos/presentation/pos_screen.dart';
import 'app_bootstrap.dart';
import 'application_session_controller.dart';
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
  bool _sessionRestoreStarted = false;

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
          return const _LoadingScreen();
        }

        if (snapshot.data == true || _businessSetupCompleted) {
          return _buildSessionHome();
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

  Widget _buildSessionHome() {
    final controller = widget.bootstrap.applicationSessionController;

    if (!_sessionRestoreStarted) {
      _sessionRestoreStarted = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(controller.restoreSession());
        }
      });
    }

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        switch (controller.status) {
          case ApplicationSessionStatus.initial:
          case ApplicationSessionStatus.restoring:
            return const _LoadingScreen();

          case ApplicationSessionStatus.unauthenticated:
            return LoginScreen(controller: controller);

          case ApplicationSessionStatus.branchSelection:
            return BranchSelectionScreen(controller: controller);

          case ApplicationSessionStatus.authenticated:
            return DashboardScreen(
              controller: controller,
              onOpenProducts: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProductsScreen(
                      controller: controller,
                      productService: widget.bootstrap.productService,
                      database: widget.bootstrap.database,
                    ),
                  ),
                );
              },
              onOpenPos: () {
                if (!controller.hasPermission('sales.create')) return;

                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PosScreen(
                      controller: controller,
                      catalogService: widget.bootstrap.posCatalogService,
                    ),
                  ),
                );
              },
            );

          case ApplicationSessionStatus.error:
            return _SessionErrorScreen(
              message: controller.errorMessage,
              onRetry: () => unawaited(controller.restoreSession()),
            );
        }
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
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

class _SessionErrorScreen extends StatelessWidget {
  const _SessionErrorScreen({required this.message, required this.onRetry});

  final String? message;
  final VoidCallback onRetry;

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
                    Icons.lock_outline_rounded,
                    size: 56,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Unable to restore your session',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your session could not be verified. '
                    'Please retry. If the problem continues, '
                    'sign in again when prompted.',
                    textAlign: TextAlign.center,
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: Colors.grey.shade600),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onRetry,
                      child: const Text('Retry'),
                    ),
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
