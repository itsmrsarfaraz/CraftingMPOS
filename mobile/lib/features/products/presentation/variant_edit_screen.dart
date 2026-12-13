import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../services/product_service.dart';

class VariantEditScreen extends StatefulWidget {
  const VariantEditScreen({
    super.key,
    required this.controller,
    required this.productService,
    required this.productId,
    required this.currencyCode,
    this.variant,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final String productId;
  final ProductVariant? variant;
  final String currencyCode;

  bool get isEditing => variant != null;

  @override
  State<VariantEditScreen> createState() => _VariantEditScreenState();
}

class _VariantEditScreenState extends State<VariantEditScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _attributesController;
  late final TextEditingController _unitController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _sellingPriceController;

  bool _trackStock = true;
  bool _isSaving = false;

  static final BigInt _maxInt64 = BigInt.parse('9223372036854775807');

  String? get _businessId => widget.controller.session?.user.businessId;

  bool get _canUpdate => widget.controller.hasPermission('products.update');

  @override
  void initState() {
    super.initState();

    final variant = widget.variant;

    _nameController = TextEditingController(text: variant?.name ?? '');
    _skuController = TextEditingController(text: variant?.sku ?? '');
    _attributesController = TextEditingController(
      text: variant?.attributes ?? '',
    );
    _unitController = TextEditingController(text: variant?.unit ?? 'piece');

    _costPriceController = TextEditingController(
      text: variant == null ? '' : _formatPrice(variant.costPrice),
    );

    _sellingPriceController = TextEditingController(
      text: variant == null ? '' : _formatPrice(variant.sellingPrice),
    );

    _trackStock = variant?.trackStock ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _attributesController.dispose();
    _unitController.dispose();
    _costPriceController.dispose();
    _sellingPriceController.dispose();
    super.dispose();
  }

  String _formatPrice(int paisa) {
    final whole = paisa ~/ 100;
    final fraction = (paisa % 100).toString().padLeft(2, '0');

    return '$whole.$fraction';
  }

  int? _parsePrice(String value) {
    final normalized = value.trim();

    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) {
      return null;
    }

    final parts = normalized.split('.');
    final whole = BigInt.parse(parts[0]);
    final fraction = parts.length == 2
        ? BigInt.parse(parts[1].padRight(2, '0'))
        : BigInt.zero;

    final paisa = whole * BigInt.from(100) + fraction;

    if (paisa > _maxInt64) {
      return null;
    }

    return paisa.toInt();
  }

  String? _validatePrice(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Price is required.';
    }

    if (_parsePrice(value) == null) {
      return 'Enter a valid price with up to 2 decimal places.';
    }

    return null;
  }

  Future<void> _save() async {
    if (_isSaving) return;

    if (!_canUpdate) {
      _showMessage(
        widget.isEditing
            ? 'You do not have permission to edit variants.'
            : 'You do not have permission to add variants.',
      );
      return;
    }

    final businessId = _businessId;

    if (businessId == null || businessId.trim().isEmpty) {
      _showMessage('Your authenticated business session is unavailable.');
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final costPrice = _parsePrice(_costPriceController.text);
    final sellingPrice = _parsePrice(_sellingPriceController.text);

    if (costPrice == null || sellingPrice == null) return;

    setState(() => _isSaving = true);

    try {
      final variant = widget.variant;

      if (variant == null) {
        await widget.productService.createVariant(
          businessId: businessId,
          productId: widget.productId,
          name: _nameController.text,
          sku: _skuController.text,
          attributes: _attributesController.text,
          unit: _unitController.text,
          costPrice: costPrice,
          sellingPrice: sellingPrice,
          trackStock: _trackStock,
        );
      } else {
        final updated = await widget.productService.updateVariant(
          businessId: businessId,
          variantId: variant.id,
          name: _nameController.text,
          sku: _skuController.text,
          attributes: _attributesController.text,
          unit: _unitController.text,
          costPrice: costPrice,
          sellingPrice: sellingPrice,
          trackStock: _trackStock,
        );

        if (!updated) {
          _showMessage('This variant could not be found.');
          setState(() => _isSaving = false);
          return;
        }
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      final message = error is StateError
          ? error.message.toString()
          : error is ArgumentError
          ? error.message.toString()
          : widget.isEditing
          ? 'Unable to update this variant. Please try again.'
          : 'Unable to create this variant. Please try again.';

      _showMessage(message);

      setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_canUpdate) {
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.isEditing ? 'Edit Variant' : 'Add Variant'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              widget.isEditing
                  ? 'You do not have permission to edit variants.'
                  : 'You do not have permission to add variants.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Variant' : 'Add Variant'),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'Variant Information',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.isEditing
                            ? 'Update the details and pricing of this product variant.'
                            : 'Add a new variant with its own SKU, pricing, and stock settings.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _nameController,
                        enabled: !_isSaving,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 150,
                        decoration: const InputDecoration(
                          labelText: 'Variant name',
                          hintText: 'e.g. 1 Litre',
                          prefixIcon: Icon(Icons.label_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final name = value?.trim() ?? '';

                          if (name.isEmpty) {
                            return 'Variant name is required.';
                          }

                          if (name.length > 150) {
                            return 'Maximum 150 characters allowed.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _skuController,
                        enabled: !_isSaving,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'SKU',
                          hintText: 'Optional stock keeping unit',
                          prefixIcon: Icon(Icons.qr_code_2),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _attributesController,
                        enabled: !_isSaving,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Attributes',
                          hintText: 'Optional variant attributes',
                          prefixIcon: Icon(Icons.tune),
                          border: OutlineInputBorder(),
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _unitController,
                        enabled: !_isSaving,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          hintText: 'e.g. piece, kg, litre',
                          prefixIcon: Icon(Icons.straighten),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Unit is required.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Pricing (${widget.currencyCode})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _costPriceController,
                        enabled: !_isSaving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Cost price',
                          prefixIcon: Icon(Icons.shopping_bag_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: _validatePrice,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _sellingPriceController,
                        enabled: !_isSaving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Selling price',
                          prefixIcon: Icon(Icons.sell_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: _validatePrice,
                      ),
                      const SizedBox(height: 20),
                      Card(
                        child: SwitchListTile(
                          value: _trackStock,
                          onChanged: _isSaving
                              ? null
                              : (value) {
                                  setState(() => _trackStock = value);
                                },
                          title: const Text('Track stock'),
                          subtitle: const Text(
                            'Enable inventory tracking for this variant.',
                          ),
                          secondary: const Icon(Icons.inventory_outlined),
                        ),
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _isSaving ? null : _save,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            _isSaving
                                ? 'Saving...'
                                : widget.isEditing
                                ? 'Save Changes'
                                : 'Create Variant',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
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
