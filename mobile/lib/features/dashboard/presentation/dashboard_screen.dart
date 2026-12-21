import 'package:flutter/material.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/utils/responsive.dart';

class _ModuleData {
  const _ModuleData({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.permission,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String permission;
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    this.onOpenProducts,
    this.onOpenPos,
  });

  final ApplicationSessionController controller;
  final VoidCallback? onOpenProducts;
  final VoidCallback? onOpenPos;

  static const double _maxContentWidth = 1200;

  static const List<_ModuleData> _modules = [
    _ModuleData(
      title: 'Point of Sale',
      subtitle: 'Sales and checkout',
      icon: Icons.shopping_cart_outlined,
      color: Color(0xFF2563EB),
      permission: 'sales.create',
    ),
    _ModuleData(
      title: 'Products',
      subtitle: 'Product catalogue',
      icon: Icons.inventory_2_outlined,
      color: Color(0xFF08916F),
      permission: 'products.view',
    ),
    _ModuleData(
      title: 'Inventory',
      subtitle: 'Stock management',
      icon: Icons.warehouse_outlined,
      color: Color(0xFFD97706),
      permission: 'inventory.view',
    ),
    _ModuleData(
      title: 'Customers',
      subtitle: 'Customer records',
      icon: Icons.people_outline,
      color: Color(0xFF7C3AED),
      permission: 'customers.view',
    ),
    _ModuleData(
      title: 'Purchases',
      subtitle: 'Supplier purchases',
      icon: Icons.local_shipping_outlined,
      color: Color(0xFFDB2777),
      permission: 'purchases.view',
    ),
    _ModuleData(
      title: 'Reports',
      subtitle: 'Business insights',
      icon: Icons.bar_chart_outlined,
      color: Color(0xFF475569),
      permission: 'reports.view',
    ),
  ];

  Future<void> _confirmLogout(BuildContext context) async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Sign out?'),
          content: const Text(
            'Are you sure you want to sign out of CraftingMPOS?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Sign out'),
            ),
          ],
        );
      },
    );

    if (shouldLogout == true) {
      await controller.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = controller.session;

    if (session == null || session.activeBranch == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final user = session.user;
    final branch = session.activeBranch!;

    final visibleModules = _modules
        .where((module) => controller.hasPermission(module.permission))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.storefront, size: 27),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'CraftingMPOS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => _confirmLogout(context),
            icon: const Icon(Icons.logout),
            tooltip: 'Sign out',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.maxWidth;
            final horizontalPadding = Responsive.horizontalPadding(
              availableWidth,
            );

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 20,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome, ${user.displayName}',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172B4D),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Manage your retail business from one place.',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Active business branch.
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2F8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.store_outlined,
                              color: Color(0xFF164E75),
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Active Branch',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    branch.name,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF164E75),
                                    ),
                                  ),
                                  Text(
                                    'Branch code: ${branch.code}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(availableWidth < 360 ? 16 : 20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF164E75),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.point_of_sale,
                              color: Colors.white,
                              size: 32,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'Your business starts here.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Manage sales, products, inventory and '
                              'business operations from one application.',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 28),

                      const Text(
                        'Business Modules',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172B4D),
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (visibleModules.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Column(
                            children: [
                              Icon(
                                Icons.lock_outline,
                                size: 36,
                                color: Colors.grey,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'No modules available',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Your account does not currently have '
                                'permission to access any modules.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, gridConstraints) {
                            final columns = Responsive.gridColumns(
                              gridConstraints.maxWidth,
                            );

                            if (columns == 1) {
                              return Column(
                                children: [
                                  for (final module in visibleModules) ...[
                                    _ModuleCard(
                                      module: module,
                                      horizontal: true,
                                      onTap: switch (module.title) {
                                        'Products' => onOpenProducts,
                                        'Point of Sale' => onOpenPos,
                                        _ => null,
                                      },
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                ],
                              );
                            }

                            return GridView.count(
                              crossAxisCount: columns,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              childAspectRatio: columns == 2 ? 1.0 : 1.2,
                              children: visibleModules
                                  .map(
                                    (module) => _ModuleCard(
                                      module: module,
                                      onTap: switch (module.title) {
                                        'Products' => onOpenProducts,
                                        'Point of Sale' => onOpenPos,
                                        _ => null,
                                      },
                                    ),
                                  )
                                  .toList(),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    this.horizontal = false,
    this.onTap,
  });

  final _ModuleData module;
  final bool horizontal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: horizontal
              ? Row(
                  children: [
                    Icon(module.icon, color: module.color, size: 30),
                    const SizedBox(width: 12),
                    Expanded(child: _ModuleCardText(module: module)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(module.icon, color: module.color, size: 30),
                    const SizedBox(height: 12),
                    _ModuleCardText(module: module),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ModuleCardText extends StatelessWidget {
  const _ModuleCardText({required this.module});

  final _ModuleData module;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          module.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 4),
        Text(
          module.subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
      ],
    );
  }
}
