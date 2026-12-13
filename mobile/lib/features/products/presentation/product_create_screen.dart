import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../services/product_service.dart';

class ProductCreateScreen extends StatefulWidget {
  const ProductCreateScreen({
    super.key,
    required this.controller,
    required this.productService,
    required this.database,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;

  @override
  State<ProductCreateScreen> createState() => _ProductCreateScreenState();
}

class _ProductCreateScreenState extends State<ProductCreateScreen> {
  static const String _noCategory = '__none__';

  static final BigInt _maxPriceInPaisa = BigInt.parse('9223372036854775807');

  static const Map<String, String> _units = {
    'piece': 'Piece',
    'kg': 'Kilogram (kg)',
    'g': 'Gram (g)',
    'litre': 'Litre',
    'ml': 'Millilitre (ml)',
    'metre': 'Metre',
    'box': 'Box',
    'pack': 'Pack',
    'dozen': 'Dozen',
  };

  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _variantNameController = TextEditingController(text: 'Standard');
  final _skuController = TextEditingController();
  final _costPriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();

  List<Category> _categories = [];

  String? _categoryId;
  String _unit = 'piece';
  String _currencyCode = 'PKR';

  bool _trackStock = true;
  bool _isLoading = true;
  bool _isSaving = false;

  String? _loadError;

  String? get _businessId => widget.controller.session?.user.businessId;

  bool get _canCreate => widget.controller.hasPermission('products.create');

  @override
  void initState() {
    super.initState();
    _loadFormData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _variantNameController.dispose();
    _skuController.dispose();
    _costPriceController.dispose();
    _sellingPriceController.dispose();
    super.dispose();
  }

  Future<void> _loadFormData() async {
    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _loadError = 'Your authenticated business session is unavailable.';
      });
      return;
    }

    try {
      final results = await Future.wait([
        widget.database.getAllBusinessSettings(),
        widget.database.getCategoriesForBusiness(businessId),
      ]);

      if (!mounted) return;

      final businesses = results[0] as List<BusinessSetting>;
      final categories = results[1] as List<Category>;

      final business = businesses.where((item) => item.id == businessId);

      if (business.isEmpty) {
        throw StateError('Business settings could not be found.');
      }

      setState(() {
        _currencyCode = business.first.currencyCode;
        _categories = categories
            .where((category) => category.isActive)
            .toList();
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _loadError = 'Unable to load product information. Please try again.';
      });
    }
  }

  int? _parsePrice(String value) {
    final normalized = value.trim();

    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) {
      return null;
    }

    final parts = normalized.split('.');
    final whole = BigInt.tryParse(parts[0]);

    if (whole == null) return null;

    final fraction = parts.length == 2
        ? BigInt.parse(parts[1].padRight(2, '0'))
        : BigInt.zero;

    final amountInPaisa = whole * BigInt.from(100) + fraction;

    if (amountInPaisa > _maxPriceInPaisa) {
      return null;
    }

    return amountInPaisa.toInt();
  }

  String? _validatePrice(String? value) {
    final normalized = value?.trim() ?? '';

    if (normalized.isEmpty) {
      return 'This field is required.';
    }

    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) {
      return 'Enter a valid amount with up to 2 decimal places.';
    }

    if (_parsePrice(normalized) == null) {
      return 'Amount exceeds the maximum supported value.';
    }

    return null;
  }

  Future<void> _saveProduct() async {
    if (!_canCreate) return;
    if (_isSaving || _isLoading) return;

    if (!_formKey.currentState!.validate()) return;

    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) {
      _showMessage('Your authenticated business session is unavailable.');
      return;
    }

    final costPrice = _parsePrice(_costPriceController.text);
    final sellingPrice = _parsePrice(_sellingPriceController.text);

    if (costPrice == null || sellingPrice == null) return;

    setState(() => _isSaving = true);

    try {
      await widget.productService.createProduct(
        businessId: businessId,
        name: _nameController.text.trim(),
        variantName: _variantNameController.text.trim(),
        costPrice: costPrice,
        sellingPrice: sellingPrice,
        categoryId: _categoryId,
        description: _descriptionController.text.trim(),
        sku: _skuController.text.trim(),
        unit: _unit,
        trackStock: _trackStock,
      );

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      final errorText = error.toString().toLowerCase();

      if (errorText.contains('unique constraint') &&
          errorText.contains('sku')) {
        _showMessage('This SKU is already being used by another product.');
      } else {
        _showMessage(
          'Unable to create product. Please check the details and try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_canCreate) {
      return Scaffold(
        appBar: AppBar(title: const Text('Create Product')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'You do not have permission to create products.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Create Product')),
      body: _buildBody(),
      bottomNavigationBar: _isLoading || _loadError != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _saveProduct,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_isSaving ? 'Saving...' : 'Save Product'),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _loadError = null;
                  });
                  _loadFormData();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeading(
              'Product Information',
              'Basic details about the product.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'Product Name *',
                hintText: 'e.g. Mineral Water',
                prefixIcon: Icon(Icons.inventory_2_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final name = value?.trim() ?? '';

                if (name.length < 2 || name.length > 150) {
                  return 'Enter a name between 2 and 150 characters.';
                }

                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _categoryId ?? _noCategory,
              decoration: const InputDecoration(
                labelText: 'Category',
                prefixIcon: Icon(Icons.category_outlined),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: _noCategory,
                  child: Text('No category'),
                ),
                ..._categories.map(
                  (category) => DropdownMenuItem(
                    value: category.id,
                    child: Text(category.name),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _categoryId = value == _noCategory ? null : value;
                });
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionController,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'Optional product description',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            _buildSectionHeading(
              'Initial Variant',
              'Every product starts with at least one variant.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _variantNameController,
              textCapitalization: TextCapitalization.words,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'Variant Name *',
                hintText: 'e.g. Standard, 500ml, Large',
                prefixIcon: Icon(Icons.layers_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final name = value?.trim() ?? '';

                if (name.isEmpty || name.length > 150) {
                  return 'Enter a variant name (maximum 150 characters).';
                }

                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _skuController,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
              ],
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'SKU',
                hintText: 'Optional unique stock code',
                prefixIcon: Icon(Icons.qr_code_2),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _unit,
              decoration: const InputDecoration(
                labelText: 'Unit',
                prefixIcon: Icon(Icons.straighten),
                border: OutlineInputBorder(),
              ),
              items: _units.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _unit = value);
                }
              },
            ),
            const SizedBox(height: 24),
            _buildSectionHeading(
              'Pricing',
              'Amounts are entered in $_currencyCode.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _costPriceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: 'Cost Price *',
                hintText: '0.00',
                prefixText: '$_currencyCode ',
                border: const OutlineInputBorder(),
              ),
              validator: _validatePrice,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sellingPriceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: 'Selling Price *',
                hintText: '0.00',
                prefixText: '$_currencyCode ',
                border: const OutlineInputBorder(),
              ),
              validator: _validatePrice,
            ),
            const SizedBox(height: 24),
            _buildSectionHeading(
              'Inventory',
              'Choose whether stock quantities should be tracked.',
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _trackStock,
              onChanged: (value) {
                setState(() => _trackStock = value);
              },
              title: const Text('Track stock'),
              subtitle: const Text(
                'Enable inventory quantity tracking for this variant.',
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeading(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
