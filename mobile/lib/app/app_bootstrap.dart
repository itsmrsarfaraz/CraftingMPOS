import '../core/database/app_database.dart';
import '../features/activation/config/license_key_configuration.dart';
import '../features/activation/controllers/license_activation_controller.dart';
import '../features/activation/models/license_activation_result.dart';
import '../features/activation/repositories/drift_license_activation_repository.dart';
import '../features/activation/services/license_activation_service.dart';
import '../features/activation/services/license_verifier.dart';

class AppBootstrap {
  AppBootstrap.forTesting({
    required this.database,
    required this.activationController,
    required this.initialActivationResult,
  });

  final AppDatabase database;
  final LicenseActivationController activationController;
  final LicenseActivationResult initialActivationResult;

  static Future<AppBootstrap> initialize() async {
    final database = AppDatabase();

    LicenseActivationController? controller;

    try {
      final repository = DriftLicenseActivationRepository(database);

      final verifier = LicenseVerifier(
        trustedPublicKeys: LicenseKeyConfiguration.trustedPublicKeys,
      );

      final activationService = LicenseActivationService(
        verifier: verifier,
        repository: repository,
      );

      controller = LicenseActivationController(
        activationService: activationService,
      );

      final activationResult = await activationService.getActiveActivation();

      return AppBootstrap.forTesting(
        database: database,
        activationController: controller,
        initialActivationResult: activationResult,
      );
    } catch (_) {
      controller?.dispose();
      await database.close();
      rethrow;
    }
  }

  Future<void> dispose() async {
    activationController.dispose();
    await database.close();
  }
}
