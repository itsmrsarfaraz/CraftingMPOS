import 'dart:math';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../authentication/services/password_hashing_service.dart';
import '../../authorization/data/permission_catalog.dart';
import '../../authorization/services/permission_seeder.dart';
import '../models/business_setup_request.dart';
import '../models/business_setup_result.dart';
import '../models/validated_business_setup.dart';
import 'business_setup_service.dart';

final class DriftBusinessSetupService implements BusinessSetupService {
  DriftBusinessSetupService({
    required this._database,
    required this._passwordHashingService,
    required this._permissionSeeder,
    Random? random,
  }) : _random = random ?? Random.secure();

  final AppDatabase _database;
  final PasswordHashingService _passwordHashingService;
  final PermissionSeeder _permissionSeeder;
  final Random _random;

  @override
  Future<BusinessSetupResult> setupBusiness(
    BusinessSetupRequest request,
  ) async {
    final validated = _validateRequest(request);

    final existingBusinesses = await _database.getAllBusinessSettings();

    if (existingBusinesses.isNotEmpty) {
      throw StateError(
        'Business setup has already been completed on this installation.',
      );
    }

    // Hash before opening the database transaction.
    final passwordHash = await _passwordHashingService.hashPassword(
      validated.ownerPassword,
    );

    // PermissionSeeder manages its own transaction.
    final seededPermissionIds = await _permissionSeeder.seed();
    final ownerPermissionIds = _resolveOwnerPermissionIds(seededPermissionIds);

    final businessId = _generateId('business');
    final branchId = _generateId('branch');
    final ownerUserId = _generateId('user');
    final ownerRoleId = _generateId('role');

    final now = DateTime.now();

    return _database.transaction(() async {
      // Recheck inside the transaction to prevent duplicate setup.
      final businesses = await _database
          .select(_database.businessSettings)
          .get();

      if (businesses.isNotEmpty) {
        throw StateError(
          'Business setup has already been completed on this installation.',
        );
      }

      await _database.createBusinessSettings(
        BusinessSettingsCompanion.insert(
          id: businessId,
          businessName: validated.businessName,
          currencyCode: Value(validated.currencyCode),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await _database.createBranch(
        BranchesCompanion.insert(
          id: branchId,
          businessId: businessId,
          name: validated.branchName,
          code: validated.branchCode,
          address: Value(validated.branchAddress),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await _database.createUser(
        UsersCompanion.insert(
          id: ownerUserId,
          businessId: businessId,
          username: validated.ownerUsername,
          displayName: validated.ownerDisplayName,
          email: Value(validated.ownerEmail),
          phone: Value(validated.ownerPhone),
          passwordHash: passwordHash,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await _database.createRole(
        RolesCompanion.insert(
          id: ownerRoleId,
          businessId: businessId,
          name: 'Owner',
          slug: 'owner',
          description: const Value(
            'Full access to all business operations and settings.',
          ),
          isSystem: const Value(true),
          isActive: const Value(true),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Assign every catalog permission using its actual database ID.
      for (final permission in PermissionCatalog.all) {
        final permissionId = ownerPermissionIds[permission.slug]!;

        await _database
            .into(_database.rolePermissions)
            .insert(
              RolePermissionsCompanion.insert(
                roleId: ownerRoleId,
                permissionId: permissionId,
                createdAt: now,
              ),
            );
      }

      // Insert join records directly: the public assignment methods
      // open their own transactions and must not be nested here.
      await _database
          .into(_database.userRoles)
          .insert(
            UserRolesCompanion.insert(
              userId: ownerUserId,
              roleId: ownerRoleId,
              createdAt: now,
            ),
          );

      await _database
          .into(_database.userBranches)
          .insert(
            UserBranchesCompanion.insert(
              userId: ownerUserId,
              branchId: branchId,
              createdAt: now,
            ),
          );

      return BusinessSetupResult(
        businessId: businessId,
        branchId: branchId,
        ownerUserId: ownerUserId,
        ownerRoleId: ownerRoleId,
      );
    });
  }

  String _generateId(String prefix) {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));

    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    return '$prefix-$hex';
  }

  Map<String, String> _resolveOwnerPermissionIds(
    Map<String, String> seededPermissionIds,
  ) {
    final permissionIds = <String, String>{};

    for (final permission in PermissionCatalog.all) {
      final permissionId = seededPermissionIds[permission.slug];

      if (permissionId == null || permissionId.isEmpty) {
        throw StateError('Missing database permission: ${permission.slug}');
      }

      permissionIds[permission.slug] = permissionId;
    }

    return Map.unmodifiable(permissionIds);
  }

  ValidatedBusinessSetup _validateRequest(BusinessSetupRequest request) {
    final businessName = _requiredText(
      request.businessName,
      field: 'businessName',
      minLength: 2,
      maxLength: 150,
    );

    final currencyCode = _normalizeCurrencyCode(request.currencyCode);

    final branchName = _requiredText(
      request.branchName,
      field: 'branchName',
      minLength: 2,
      maxLength: 100,
    );

    final branchCode = _requiredText(
      request.branchCode,
      field: 'branchCode',
      minLength: 1,
      maxLength: 30,
    ).toUpperCase();

    final ownerUsername = _requiredText(
      request.ownerUsername,
      field: 'ownerUsername',
      minLength: 3,
      maxLength: 50,
    ).toLowerCase();

    final ownerDisplayName = _requiredText(
      request.ownerDisplayName,
      field: 'ownerDisplayName',
      minLength: 2,
      maxLength: 100,
    );

    if (request.ownerPassword.isEmpty ||
        request.ownerPassword.length >
            PasswordHashingService.maximumPasswordLength) {
      throw ArgumentError.value(
        request.ownerPassword,
        'ownerPassword',
        'Password must contain between 1 and '
            '${PasswordHashingService.maximumPasswordLength} characters.',
      );
    }

    return ValidatedBusinessSetup(
      businessName: businessName,
      currencyCode: currencyCode,
      branchName: branchName,
      branchCode: branchCode,
      branchAddress: _optionalText(request.branchAddress),
      ownerUsername: ownerUsername,
      ownerDisplayName: ownerDisplayName,
      ownerEmail: _optionalText(request.ownerEmail),
      ownerPhone: _optionalText(request.ownerPhone),
      ownerPassword: request.ownerPassword,
    );
  }

  String _requiredText(
    String value, {
    required String field,
    required int minLength,
    required int maxLength,
  }) {
    final normalized = value.trim();

    if (normalized.length < minLength || normalized.length > maxLength) {
      throw ArgumentError.value(
        value,
        field,
        'Must contain between $minLength and $maxLength characters.',
      );
    }

    return normalized;
  }

  String? _optionalText(String? value) {
    final normalized = value?.trim();

    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  String _normalizeCurrencyCode(String value) {
    final normalized = value.trim().toUpperCase();

    if (!RegExp(r'^[A-Z]{3}$').hasMatch(normalized)) {
      throw ArgumentError.value(
        value,
        'currencyCode',
        'Invalid currency code.',
      );
    }

    return normalized;
  }
}
