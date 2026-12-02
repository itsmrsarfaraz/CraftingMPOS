import '../models/permission_definition.dart';

abstract final class PermissionCatalog {
  static const List<PermissionDefinition> all = [
    // Dashboard
    PermissionDefinition(
      name: 'View Dashboard',
      slug: 'dashboard.view',
      module: 'Dashboard',
      description: 'View the business dashboard and its summaries.',
    ),

    // Products
    PermissionDefinition(
      name: 'View Products',
      slug: 'products.view',
      module: 'Products',
      description: 'View the product catalog.',
    ),
    PermissionDefinition(
      name: 'Create Products',
      slug: 'products.create',
      module: 'Products',
      description: 'Create new products and variants.',
    ),
    PermissionDefinition(
      name: 'Update Products',
      slug: 'products.update',
      module: 'Products',
      description: 'Edit existing products and variants.',
    ),
    PermissionDefinition(
      name: 'Delete Products',
      slug: 'products.delete',
      module: 'Products',
      description: 'Delete products when business rules permit.',
    ),

    // Categories
    PermissionDefinition(
      name: 'View Categories',
      slug: 'categories.view',
      module: 'Categories',
      description: 'View product categories.',
    ),
    PermissionDefinition(
      name: 'Create Categories',
      slug: 'categories.create',
      module: 'Categories',
      description: 'Create product categories.',
    ),
    PermissionDefinition(
      name: 'Update Categories',
      slug: 'categories.update',
      module: 'Categories',
      description: 'Edit product categories.',
    ),
    PermissionDefinition(
      name: 'Delete Categories',
      slug: 'categories.delete',
      module: 'Categories',
      description: 'Delete product categories.',
    ),

    // Inventory
    PermissionDefinition(
      name: 'View Inventory',
      slug: 'inventory.view',
      module: 'Inventory',
      description: 'View stock levels.',
    ),
    PermissionDefinition(
      name: 'Adjust Inventory',
      slug: 'inventory.adjust',
      module: 'Inventory',
      description: 'Make authorized stock adjustments.',
    ),
    PermissionDefinition(
      name: 'Transfer Inventory',
      slug: 'inventory.transfer',
      module: 'Inventory',
      description: 'Transfer stock between branches.',
    ),
    PermissionDefinition(
      name: 'View Stock Movements',
      slug: 'inventory.view_movements',
      module: 'Inventory',
      description: 'View inventory movement history.',
    ),

    // Sales
    PermissionDefinition(
      name: 'View Sales',
      slug: 'sales.view',
      module: 'Sales',
      description: 'View sales transactions.',
    ),
    PermissionDefinition(
      name: 'Create Sales',
      slug: 'sales.create',
      module: 'Sales',
      description: 'Create and complete sales transactions.',
    ),
    PermissionDefinition(
      name: 'Void Sales',
      slug: 'sales.void',
      module: 'Sales',
      description: 'Void completed or pending sales where permitted.',
    ),
    PermissionDefinition(
      name: 'Refund Sales',
      slug: 'sales.refund',
      module: 'Sales',
      description: 'Process authorized sales refunds.',
    ),
    PermissionDefinition(
      name: 'Apply Discounts',
      slug: 'sales.apply_discount',
      module: 'Sales',
      description: 'Apply discounts to sales transactions.',
    ),

    // Customers
    PermissionDefinition(
      name: 'View Customers',
      slug: 'customers.view',
      module: 'Customers',
      description: 'View customer records.',
    ),
    PermissionDefinition(
      name: 'Create Customers',
      slug: 'customers.create',
      module: 'Customers',
      description: 'Create customer records.',
    ),
    PermissionDefinition(
      name: 'Update Customers',
      slug: 'customers.update',
      module: 'Customers',
      description: 'Edit customer records.',
    ),
    PermissionDefinition(
      name: 'Delete Customers',
      slug: 'customers.delete',
      module: 'Customers',
      description: 'Delete customer records.',
    ),

    // Suppliers
    PermissionDefinition(
      name: 'View Suppliers',
      slug: 'suppliers.view',
      module: 'Suppliers',
      description: 'View supplier records.',
    ),
    PermissionDefinition(
      name: 'Create Suppliers',
      slug: 'suppliers.create',
      module: 'Suppliers',
      description: 'Create supplier records.',
    ),
    PermissionDefinition(
      name: 'Update Suppliers',
      slug: 'suppliers.update',
      module: 'Suppliers',
      description: 'Edit supplier records.',
    ),
    PermissionDefinition(
      name: 'Delete Suppliers',
      slug: 'suppliers.delete',
      module: 'Suppliers',
      description: 'Delete supplier records.',
    ),

    // Purchases
    PermissionDefinition(
      name: 'View Purchases',
      slug: 'purchases.view',
      module: 'Purchases',
      description: 'View purchase records.',
    ),
    PermissionDefinition(
      name: 'Create Purchases',
      slug: 'purchases.create',
      module: 'Purchases',
      description: 'Create purchase orders.',
    ),
    PermissionDefinition(
      name: 'Update Purchases',
      slug: 'purchases.update',
      module: 'Purchases',
      description: 'Edit purchase records.',
    ),
    PermissionDefinition(
      name: 'Receive Purchases',
      slug: 'purchases.receive',
      module: 'Purchases',
      description: 'Receive purchased goods into inventory.',
    ),

    // Reports
    PermissionDefinition(
      name: 'View Reports',
      slug: 'reports.view',
      module: 'Reports',
      description: 'View business reports.',
    ),
    PermissionDefinition(
      name: 'Export Reports',
      slug: 'reports.export',
      module: 'Reports',
      description: 'Export business reports.',
    ),

    // Users
    PermissionDefinition(
      name: 'View Users',
      slug: 'users.view',
      module: 'Users',
      description: 'View business user accounts.',
    ),
    PermissionDefinition(
      name: 'Create Users',
      slug: 'users.create',
      module: 'Users',
      description: 'Create business user accounts.',
    ),
    PermissionDefinition(
      name: 'Update Users',
      slug: 'users.update',
      module: 'Users',
      description: 'Edit business user accounts.',
    ),
    PermissionDefinition(
      name: 'Deactivate Users',
      slug: 'users.deactivate',
      module: 'Users',
      description: 'Deactivate business user accounts.',
    ),

    // Roles
    PermissionDefinition(
      name: 'View Roles',
      slug: 'roles.view',
      module: 'Roles',
      description: 'View business roles.',
    ),
    PermissionDefinition(
      name: 'Create Roles',
      slug: 'roles.create',
      module: 'Roles',
      description: 'Create business roles.',
    ),
    PermissionDefinition(
      name: 'Update Roles',
      slug: 'roles.update',
      module: 'Roles',
      description: 'Edit business roles.',
    ),
    PermissionDefinition(
      name: 'Delete Roles',
      slug: 'roles.delete',
      module: 'Roles',
      description: 'Delete business roles.',
    ),
    PermissionDefinition(
      name: 'Assign Permissions',
      slug: 'roles.assign_permissions',
      module: 'Roles',
      description: 'Assign permissions to business roles.',
    ),

    // Branches
    PermissionDefinition(
      name: 'View Branches',
      slug: 'branches.view',
      module: 'Branches',
      description: 'View business branches.',
    ),
    PermissionDefinition(
      name: 'Manage Branches',
      slug: 'branches.manage',
      module: 'Branches',
      description: 'Create, update, and manage branches.',
    ),

    // Settings
    PermissionDefinition(
      name: 'View Settings',
      slug: 'settings.view',
      module: 'Settings',
      description: 'View business settings.',
    ),
    PermissionDefinition(
      name: 'Update Settings',
      slug: 'settings.update',
      module: 'Settings',
      description: 'Update business settings.',
    ),

    // Printers
    PermissionDefinition(
      name: 'View Printers',
      slug: 'printers.view',
      module: 'Printers',
      description: 'View printer configuration.',
    ),
    PermissionDefinition(
      name: 'Manage Printers',
      slug: 'printers.manage',
      module: 'Printers',
      description: 'Configure and manage printers.',
    ),
  ];
}
