import '../core/database/app_database.dart';
import '../features/activation/config/license_key_configuration.dart';
import '../features/activation/controllers/license_activation_controller.dart';
import '../features/activation/models/license_activation_result.dart';
import '../features/activation/repositories/drift_license_activation_repository.dart';
import '../features/activation/services/license_activation_service.dart';
import '../features/activation/services/license_key_activation_service.dart';
import '../features/activation/services/license_verifier.dart';
import '../features/authentication/services/drift_authentication_service.dart';
import '../features/authentication/services/password_hashing_service.dart';
import '../features/authorization/services/drift_authorization_service.dart';
import '../features/authorization/services/permission_seeder.dart';
import '../features/session_management/services/drift_session_service.dart';
import '../features/setup/services/business_setup_service.dart';
import '../features/setup/services/drift_business_setup_service.dart';
import '../features/barcode_qr/services/product_code_service.dart';
import '../features/products/services/product_service.dart';
import '../features/pos/services/checkout_service.dart';
import '../features/pos/services/pos_catalog_service.dart';
import 'application_session_controller.dart';

class AppBootstrap {
  AppBootstrap.forTesting({
    required this.database,
    required this.activationController,
    required this.initialActivationResult,
    BusinessSetupService? businessSetupService,
    ApplicationSessionController? applicationSessionController,
  }) : businessSetupService =
           businessSetupService ??
           DriftBusinessSetupService(
             database: database,
             passwordHashingService: PasswordHashingService(),
             permissionSeeder: PermissionSeeder(database),
           ),
       applicationSessionController =
           applicationSessionController ??
           _createApplicationSessionController(database);

  final AppDatabase database;
  final LicenseActivationController activationController;
  final LicenseActivationResult initialActivationResult;
  final BusinessSetupService businessSetupService;
  final ApplicationSessionController applicationSessionController;

  late final ProductService productService = ProductService(database);

  late final ProductCodeService productCodeService = ProductCodeService(
    database,
  );

  late final PosCatalogService posCatalogService = PosCatalogService(database);

  late final CheckoutService checkoutService = CheckoutService(database);

  Future<bool> get isBusinessSetupComplete async {
    final businesses = await database.getAllBusinessSettings();
    return businesses.isNotEmpty;
  }

  static ApplicationSessionController _createApplicationSessionController(
    AppDatabase database,
  ) {
    final passwordHashingService = PasswordHashingService();

    return ApplicationSessionController(
      authenticationService: DriftAuthenticationService(
        database: database,
        passwordHashingService: passwordHashingService,
        dummyPasswordHash: _dummyPasswordHash,
      ),
      sessionService: DriftSessionService(database: database),
      authorizationService: DriftAuthorizationService(database: database),
    );
  }

  static const String _dummyPasswordHash =
      'pbkdf2-sha256\$v=1\$i=600000\$MDEyMzQ1Njc4OWFiY2RlZg'
      '\$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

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

      final keyActivationService = LicenseKeyActivationService(
        verifier: verifier,
        repository: repository,
      );

      controller = LicenseActivationController(
        activationService: activationService,
        keyActivationService: keyActivationService,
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
    applicationSessionController.dispose();
    activationController.dispose();
    await database.close();
  }
}
