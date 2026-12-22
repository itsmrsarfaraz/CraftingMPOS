import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../../barcode_qr/services/product_code_service.dart';
import '../models/product_details.dart';
import '../services/product_service.dart';
import 'product_edit_screen.dart';
import 'variant_edit_screen.dart';

class ProductDetailsScreen extends StatefulWidget {
  const ProductDetailsScreen({
    super.key,
    required this.controller,
    required this.productService,
    required this.productCodeService,
    required this.database,
    required this.productId,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;
  final String productId;
  final ProductCodeService productCodeService;

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  bool _isLoading = true;
  String? _loadError;
  ProductDetails? _details;
  String _currencyCode = 'PKR';

  bool _isUpdatingProductStatus = false;
  final Set<String> _updatingVariantIds = {};

  String? get _businessId => widget.controller.session?.user.businessId;

  bool get _canView => widget.controller.hasPermission('products.view');

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleProductStatus() async {
    final details = _details;
    final businessId = _businessId;

    if (details == null || businessId == null || !_canView) return;

    if (!widget.controller.hasPermission('products.update')) {
      _showMessage('You do not have permission to update product status.');
      return;
    }

    if (_isUpdatingProductStatus) return;

    final product = details.product;
    final activate = !product.isActive;

    final confirmed = await _confirmStatusChange(
      itemType: 'product',
      itemName: product.name,
      currentlyActive: product.isActive,
    );

    if (!mounted || !confirmed) return;

    setState(() => _isUpdatingProductStatus = true);

    try {
      final updated = await widget.productService.setProductStatus(
        businessId: businessId,
        productId: product.id,
        isActive: activate,
      );

      if (!mounted) return;

      if (!updated) {
        _showMessage('Product could not be found or updated.');
        return;
      }

      _showMessage(
        activate
            ? 'Product activated successfully.'
            : 'Product deactivated successfully.',
      );

      await _loadDetails();
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to update product status. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingProductStatus = false);
      }
    }
  }

  Future<void> _toggleVariantStatus(ProductVariant variant) async {
    final businessId = _businessId;

    if (businessId == null || !_canView) return;

    if (!widget.controller.hasPermission('products.update')) {
      _showMessage('You do not have permission to update variant status.');
      return;
    }

    if (_updatingVariantIds.contains(variant.id)) return;

    final activate = !variant.isActive;

    final confirmed = await _confirmStatusChange(
      itemType: 'variant',
      itemName: variant.name,
      currentlyActive: variant.isActive,
    );

    if (!mounted || !confirmed) return;

    setState(() => _updatingVariantIds.add(variant.id));

    try {
      final updated = await widget.productService.setVariantStatus(
        businessId: businessId,
        variantId: variant.id,
        isActive: activate,
      );

      if (!mounted) return;

      if (!updated) {
        _showMessage('Variant could not be found or updated.');
        return;
      }

      _showMessage(
        activate
            ? 'Variant activated successfully.'
            : 'Variant deactivated successfully.',
      );

      await _loadDetails();
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to update variant status. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _updatingVariantIds.remove(variant.id));
      }
    }
  }

  Future<bool> _confirmStatusChange({
    required String itemType,
    required String itemName,
    required bool currentlyActive,
  }) async {
    final activate = !currentlyActive;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${activate ? 'Activate' : 'Deactivate'} $itemType?'),
        content: Text(
          activate
              ? 'Are you sure you want to activate "$itemName"?'
              : 'Are you sure you want to deactivate "$itemName"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(activate ? 'Activate' : 'Deactivate'),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  Future<void> _loadDetails() async {
    if (!_canView) {
      setState(() {
        _isLoading = false;
        _loadError = 'You do not have permission to view products.';
      });
      return;
    }

    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) {
      setState(() {
        _isLoading = false;
        _loadError = 'Your authenticated business session is unavailable.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final results = await Future.wait<Object?>([
        widget.database.getAllBusinessSettings(),
        widget.productService.getProductDetails(
          businessId: businessId,
          productId: widget.productId,
        ),
      ]);

      if (!mounted) return;

      final businesses = results[0] as List<BusinessSetting>;
      final details = results[1] as ProductDetails?;

      final business = businesses.where((item) => item.id == businessId);

      if (business.isEmpty) {
        throw StateError('Business settings could not be found.');
      }

      setState(() {
        _currencyCode = business.first.currencyCode;
        _details = details;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _loadError = 'Unable to load product details. Please try again.';
      });
    }
  }

  Future<void> _openProductEdit() async {
    final details = _details;

    if (details == null || !_canView) return;

    if (!widget.controller.hasPermission('products.update')) {
      _showMessage('You do not have permission to edit products.');
      return;
    }

    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditScreen(
          controller: widget.controller,
          productService: widget.productService,
          database: widget.database,
          details: details,
        ),
      ),
    );

    if (!mounted) return;

    if (updated == true) {
      await _loadDetails();
    }
  }

  Future<void> _openVariantCreate() async {
    if (!_canView) return;

    if (!widget.controller.hasPermission('products.update')) {
      _showMessage('You do not have permission to add variants.');
      return;
    }

    final product = _details?.product;

    if (product == null) return;

    if (!product.isActive) {
      _showMessage('Activate this product before adding variants.');
      return;
    }

    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VariantEditScreen(
          controller: widget.controller,
          productService: widget.productService,
          productId: product.id,
          currencyCode: _currencyCode,
        ),
      ),
    );

    if (!mounted) return;

    if (created == true) {
      await _loadDetails();
    }
  }

  Future<void> _openVariantEdit(ProductVariant variant) async {
    if (!_canView) return;

    if (!widget.controller.hasPermission('products.update')) {
      _showMessage('You do not have permission to edit variants.');
      return;
    }

    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => VariantEditScreen(
          controller: widget.controller,
          productService: widget.productService,
          productId: variant.productId,
          variant: variant,
          currencyCode: _currencyCode,
        ),
      ),
    );

    if (!mounted) return;

    if (updated == true) {
      await _loadDetails();
    }
  }

  String _formatPrice(int paisa) {
    final whole = paisa ~/ 100;
    final fraction = (paisa % 100).toString().padLeft(2, '0');

    return '$whole.$fraction';
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final date = MaterialLocalizations.of(context).formatMediumDate(local);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(local));

    return '$date at $time';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Product Details'),
        actions: [
          if (widget.controller.hasPermission('products.update') &&
              _details != null)
            IconButton(
              tooltip: _details!.product.isActive
                  ? 'Deactivate product'
                  : 'Activate product',
              onPressed: _isLoading || _isUpdatingProductStatus
                  ? null
                  : _toggleProductStatus,
              icon: Icon(
                _details!.product.isActive
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
              ),
            ),
          if (widget.controller.hasPermission('products.update'))
            IconButton(
              tooltip: 'Edit product',
              onPressed: _isLoading || _details == null
                  ? null
                  : _openProductEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return _buildMessage(
        icon: Icons.error_outline,
        title: 'Unable to display product',
        message: _loadError!,
        action: _canView ? _loadDetails : null,
      );
    }

    final details = _details;

    if (details == null) {
      return _buildMessage(
        icon: Icons.inventory_2_outlined,
        title: 'Product not found',
        message:
            'This product does not exist or is not available in your business.',
        action: null,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildProductHeader(details),
                const SizedBox(height: 20),
                _buildProductInformation(details),
                const SizedBox(height: 20),
                _buildVariantsSection(details.variants),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String message,
    required Future<void> Function()? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 52, color: Colors.grey),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (action != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => action(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try Again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProductHeader(ProductDetails details) {
    final product = details.product;
    final category = details.category;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildProductImage(product.imagePath),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    category?.name ?? 'Uncategorized',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _StatusChip(isActive: product.isActive),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductImage(String? imagePath) {
    final path = imagePath?.trim() ?? '';

    return Container(
      width: 104,
      height: 104,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: path.isEmpty
          ? _buildProductImagePlaceholder()
          : Image.file(
              File(path),
              width: 104,
              height: 104,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) {
                return _buildProductImagePlaceholder();
              },
            ),
    );
  }

  Widget _buildProductImagePlaceholder() {
    return Center(
      child: Icon(
        Icons.inventory_2_outlined,
        size: 42,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildProductInformation(ProductDetails details) {
    final product = details.product;

    return _buildSection(
      title: 'Product Information',
      icon: Icons.info_outline,
      children: [
        _InformationRow(label: 'Product name', value: product.name),
        _InformationRow(
          label: 'Category',
          value: details.category?.name ?? 'Uncategorized',
        ),
        _InformationRow(
          label: 'Description',
          value: product.description?.trim().isNotEmpty == true
              ? product.description!.trim()
              : 'No description provided',
        ),
        _InformationRow(
          label: 'Created',
          value: _formatDateTime(product.createdAt),
        ),
        _InformationRow(
          label: 'Last updated',
          value: _formatDateTime(product.updatedAt),
        ),
      ],
    );
  }

  Widget _buildVariantsSection(List<ProductVariant> variants) {
    return _buildSection(
      title: 'Variants',
      icon: Icons.category_outlined,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${variants.length}',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (widget.controller.hasPermission('products.update') &&
              _details?.product.isActive == true) ...[
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _isLoading ? null : _openVariantCreate,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Variant'),
            ),
          ],
        ],
      ),
      children: [
        if (variants.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('No variants have been added to this product.'),
          )
        else
          ...variants.map(_buildVariantCard),
      ],
    );
  }

  Widget _buildVariantCard(ProductVariant variant) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  variant.name,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              _StatusChip(isActive: variant.isActive),
              if (widget.controller.hasPermission('products.update')) ...[
                IconButton(
                  tooltip: variant.isActive
                      ? 'Deactivate variant'
                      : 'Activate variant',
                  visualDensity: VisualDensity.compact,
                  onPressed: _updatingVariantIds.contains(variant.id)
                      ? null
                      : () => _toggleVariantStatus(variant),
                  icon: Icon(
                    variant.isActive
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    size: 20,
                  ),
                ),
                IconButton(
                  tooltip: 'Edit variant',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _openVariantEdit(variant),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _InformationRow(
            label: 'SKU',
            value: variant.sku?.isNotEmpty == true
                ? variant.sku!
                : 'Not assigned',
          ),
          _InformationRow(
            label: 'Attributes',
            value: variant.attributes?.trim().isNotEmpty == true
                ? variant.attributes!.trim()
                : 'None',
          ),
          _InformationRow(label: 'Unit', value: variant.unit),
          const Divider(height: 20),
          _InformationRow(
            label: 'Cost price',
            value: '$_currencyCode ${_formatPrice(variant.costPrice)}',
          ),
          _InformationRow(
            label: 'Selling price',
            value: '$_currencyCode ${_formatPrice(variant.sellingPrice)}',
            emphasize: true,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                variant.trackStock
                    ? Icons.inventory_outlined
                    : Icons.inventory_2_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  variant.trackStock
                      ? 'Stock tracking enabled'
                      : 'Stock tracking disabled',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _InformationRow extends StatelessWidget {
  const _InformationRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: emphasize ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? Colors.green : Colors.grey;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isActive ? 'Active' : 'Inactive',
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
