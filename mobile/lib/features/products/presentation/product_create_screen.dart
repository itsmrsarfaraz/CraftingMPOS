import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../models/product_variant_input.dart';
import '../services/product_image_storage_service.dart';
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
  static final BigInt _maxStockInMilliunits = BigInt.parse(
    '9223372036854775807',
  );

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
  final _imageStorage = ProductImageStorageService();

  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();

  final List<_VariantFormData> _variants = [_VariantFormData()];

  List<Category> _categories = [];

  String? _categoryId;
  String? _imagePath;
  String _currencyCode = 'PKR';
  String? _activeBranchId;
  String? _activeBranchName;

  bool _isVariableProduct = false;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isPickingImage = false;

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

    for (final variant in _variants) {
      variant.dispose();
    }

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
        widget.database.getBranchesForBusiness(businessId),
      ]);

      if (!mounted) return;

      final businesses = results[0] as List<BusinessSetting>;
      final categories = results[1] as List<Category>;
      final branches = results[2] as List<Branche>;

      final business = businesses.where((item) => item.id == businessId);

      if (business.isEmpty) {
        throw StateError('Business settings could not be found.');
      }

      final session = widget.controller.session;
      final activeBranch = session?.activeBranch;

      final assignedBranchIds =
          session?.user.branches.map((branch) => branch.id).toSet() ??
          <String>{};

      final validBranches = branches.where(
        (branch) =>
            branch.isActive &&
            branch.id == activeBranch?.id &&
            assignedBranchIds.contains(branch.id),
      );

      final selectedBranch = validBranches.isEmpty ? null : validBranches.first;

      setState(() {
        _currencyCode = business.first.currencyCode;
        _categories = categories
            .where((category) => category.isActive)
            .toList();
        _activeBranchId = selectedBranch?.id;
        _activeBranchName = selectedBranch?.name;
        _isLoading = false;
      });
    } catch (_) {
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

  int? _parseInitialStock(String value) {
    final normalized = value.trim();

    if (normalized.isEmpty) return 0;

    if (!RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(normalized)) {
      return null;
    }

    final parts = normalized.split('.');
    final whole = BigInt.tryParse(parts[0]);

    if (whole == null) return null;

    final fraction = parts.length == 2
        ? BigInt.parse(parts[1].padRight(3, '0'))
        : BigInt.zero;

    final quantity = whole * BigInt.from(1000) + fraction;

    if (quantity > _maxStockInMilliunits) return null;

    return quantity.toInt();
  }

  String? _validateInitialStock(String? value) {
    final normalized = value?.trim() ?? '';

    if (normalized.isEmpty) return null;

    if (_parseInitialStock(normalized) == null) {
      return 'Enter a valid quantity with up to 3 decimal places.';
    }

    return null;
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

  Future<void> _chooseImageSource() async {
    if (_isPickingImage || _isSaving) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null || !mounted) return;

    setState(() => _isPickingImage = true);

    try {
      final newPath = await _imageStorage.pickAndStore(source: source);

      if (!mounted || newPath == null) return;

      final oldPath = _imagePath;

      setState(() => _imagePath = newPath);

      if (oldPath != null) {
        await _imageStorage.deleteOwnedImage(oldPath);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to select the product image. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingImage = false);
      }
    }
  }

  Future<void> _removeImage() async {
    final oldPath = _imagePath;

    setState(() => _imagePath = null);

    if (oldPath != null) {
      await _imageStorage.deleteOwnedImage(oldPath);
    }
  }

  void _addVariant() {
    if (_variants.length >= 100) {
      _showMessage('A product can have a maximum of 100 variants.');
      return;
    }

    setState(() {
      _variants.add(_VariantFormData(name: 'Variant ${_variants.length + 1}'));
    });
  }

  void _removeVariant(int index) {
    if (_variants.length <= 1) return;

    final removed = _variants.removeAt(index);
    removed.dispose();

    setState(() {});
  }

  Future<void> _saveProduct() async {
    if (!_canCreate || _isSaving || _isLoading) return;

    if (!_formKey.currentState!.validate()) return;

    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) {
      _showMessage('Your authenticated business session is unavailable.');
      return;
    }

    final variants = <ProductVariantInput>[];

    for (final variant in _variants) {
      final costPrice = _parsePrice(variant.costPrice.text);
      final sellingPrice = _parsePrice(variant.sellingPrice.text);

      if (costPrice == null || sellingPrice == null) return;

      final initialStock = variant.trackStock
          ? _parseInitialStock(variant.initialStock.text)
          : 0;

      if (initialStock == null) {
        _showMessage('Enter a valid opening stock quantity for every variant.');
        return;
      }

      if (initialStock > 0 && _activeBranchId == null) {
        _showMessage(
          'Select a valid active branch before entering opening stock.',
        );
        return;
      }

      variants.add(
        ProductVariantInput(
          name: variant.name.text.trim(),
          sku: variant.sku.text.trim(),
          costPrice: costPrice,
          sellingPrice: sellingPrice,
          unit: variant.unit,
          trackStock: variant.trackStock,
          initialStockMilliunits: initialStock,
        ),
      );
    }

    setState(() => _isSaving = true);

    try {
      final name = _nameController.text.trim();
      final description = _descriptionController.text.trim();
      final hasOpeningStock = variants.any(
        (variant) => variant.initialStockMilliunits > 0,
      );
      final branchId = hasOpeningStock ? _activeBranchId : null;
      final createdByUserId = hasOpeningStock
          ? widget.controller.session?.user.id
          : null;

      if (_isVariableProduct) {
        await widget.productService.createProductWithVariants(
          businessId: businessId,
          name: name,
          variants: variants,
          categoryId: _categoryId,
          description: description.isEmpty ? null : description,
          imagePath: _imagePath,
          branchId: branchId,
          createdByUserId: createdByUserId,
        );
      } else {
        final variant = variants.first;

        await widget.productService.createProduct(
          businessId: businessId,
          name: name,
          variantName: variant.name,
          costPrice: variant.costPrice,
          sellingPrice: variant.sellingPrice,
          categoryId: _categoryId,
          description: description.isEmpty ? null : description,
          imagePath: _imagePath,
          sku: variant.sku,
          unit: variant.unit,
          trackStock: variant.trackStock,
          initialStockMilliunits: variant.initialStockMilliunits,
          branchId: branchId,
          createdByUserId: createdByUserId,
        );
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      final errorText = error.toString().toLowerCase();

      if (errorText.contains('sku') &&
          (errorText.contains('unique') ||
              errorText.contains('already') ||
              errorText.contains('duplicate'))) {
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
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSectionHeading(
                  'Product Information',
                  'Add the basic information customers will see.',
                ),
                const SizedBox(height: 16),
                _buildImagePicker(),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _nameController,
                  enabled: !_isSaving,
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
                  onChanged: _isSaving
                      ? null
                      : (value) {
                          setState(() {
                            _categoryId = value == _noCategory ? null : value;
                          });
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  enabled: !_isSaving,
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
                  'Product Type',
                  'Choose how this product is sold.',
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.inventory_2_outlined),
                      label: Text('Simple'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.layers_outlined),
                      label: Text('Variable'),
                    ),
                  ],
                  selected: {_isVariableProduct},
                  onSelectionChanged: _isSaving
                      ? null
                      : (selection) {
                          setState(() {
                            _isVariableProduct = selection.first;
                          });
                        },
                ),
                const SizedBox(height: 8),
                Text(
                  _isVariableProduct
                      ? 'Use variable products when the same product has different sizes, weights, colours or other options.'
                      : 'Use a simple product when it has one price and one stock-keeping option.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                _buildSectionHeading(
                  _isVariableProduct ? 'Product Variants' : 'Product Pricing',
                  _isVariableProduct
                      ? 'Each variant has its own SKU, price and stock settings.'
                      : 'Set the price and stock settings for this product.',
                ),
                const SizedBox(height: 12),
                ...List.generate(
                  _isVariableProduct ? _variants.length : 1,
                  (index) => _buildVariantCard(index),
                ),
                if (_isVariableProduct) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : _addVariant,
                    icon: const Icon(Icons.add),
                    label: const Text('Add another variant'),
                  ),
                ],
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.store_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Stock Location',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _activeBranchName ??
                                    'No active branch selected',
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Opening stock will be recorded for this branch. '
                                'You can adjust stock later from product details.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImagePicker() {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Product Image',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 92,
                  height: 92,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: _imagePath == null
                      ? const Icon(Icons.add_photo_alternate_outlined, size: 36)
                      : Image.file(
                          File(_imagePath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined, size: 36),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _imagePath == null
                          ? 'No image selected'
                          : 'Image selected',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Add a clear photo to help identify this product.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: _isSaving || _isPickingImage
                              ? null
                              : _chooseImageSource,
                          icon: _isPickingImage
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.add_a_photo_outlined),
                          label: Text(
                            _imagePath == null ? 'Add image' : 'Change',
                          ),
                        ),
                        if (_imagePath != null)
                          TextButton(
                            onPressed: _isSaving || _isPickingImage
                                ? null
                                : _removeImage,
                            child: const Text('Remove'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVariantCard(int index) {
    final variant = _variants[index];
    final isVariable = _isVariableProduct;
    final theme = Theme.of(context);

    return Card(
      key: ValueKey(variant),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isVariable ? 'Variant ${index + 1}' : 'Initial Variant',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isVariable && _variants.length > 1)
                  IconButton(
                    tooltip: 'Remove variant',
                    onPressed: _isSaving ? null : () => _removeVariant(index),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: variant.name,
              enabled: !_isSaving,
              textCapitalization: TextCapitalization.words,
              maxLength: 150,
              decoration: InputDecoration(
                labelText: isVariable ? 'Variant Name *' : 'Variant Name *',
                hintText: 'e.g. Standard, 500ml, Large',
                prefixIcon: const Icon(Icons.layers_outlined),
                border: const OutlineInputBorder(),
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
              controller: variant.sku,
              enabled: !_isSaving,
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
              initialValue: variant.unit,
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
              onChanged: _isSaving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => variant.unit = value);
                      }
                    },
            ),
            const SizedBox(height: 16),
            Text(
              'Pricing ($_currencyCode)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: variant.costPrice,
              enabled: !_isSaving,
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
              controller: variant.sellingPrice,
              enabled: !_isSaving,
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
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: variant.trackStock,
              onChanged: _isSaving
                  ? null
                  : (value) {
                      setState(() => variant.trackStock = value);
                    },
              title: const Text('Track stock'),
              subtitle: const Text(
                'Enable inventory quantity tracking for this variant.',
              ),
            ),
            if (variant.trackStock) ...[
              const SizedBox(height: 8),
              TextFormField(
                controller: variant.initialStock,
                enabled: !_isSaving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Opening Stock',
                  hintText: '0',
                  suffixText: variant.unit,
                  prefixIcon: const Icon(Icons.inventory_2_outlined),
                  helperText: 'Enter the quantity currently available.',
                  border: const OutlineInputBorder(),
                ),
                validator: _validateInitialStock,
              ),
            ],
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

class _VariantFormData {
  _VariantFormData({String name = 'Standard'})
    : name = TextEditingController(text: name);

  final TextEditingController name;
  final TextEditingController sku = TextEditingController();
  final TextEditingController costPrice = TextEditingController();
  final TextEditingController sellingPrice = TextEditingController();
  final TextEditingController initialStock = TextEditingController();

  String unit = 'piece';
  bool trackStock = true;

  void dispose() {
    name.dispose();
    sku.dispose();
    costPrice.dispose();
    sellingPrice.dispose();
    initialStock.dispose();
  }
}
