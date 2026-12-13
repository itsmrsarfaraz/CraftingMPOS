import 'package:flutter/material.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../models/product_details.dart';
import '../services/product_service.dart';

class ProductEditScreen extends StatefulWidget {
  const ProductEditScreen({
    super.key,
    required this.controller,
    required this.productService,
    required this.database,
    required this.details,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;
  final ProductDetails details;

  @override
  State<ProductEditScreen> createState() => _ProductEditScreenState();
}

class _ProductEditScreenState extends State<ProductEditScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;

  List<Category> _categories = [];
  String _selectedCategoryId = '';

  bool _isLoadingCategories = true;
  bool _isSaving = false;
  String? _loadError;

  String? get _businessId => widget.controller.session?.user.businessId;

  bool get _canUpdate => widget.controller.hasPermission('products.update');

  @override
  void initState() {
    super.initState();

    final product = widget.details.product;

    _nameController = TextEditingController(text: product.name);
    _descriptionController = TextEditingController(
      text: product.description ?? '',
    );
    _selectedCategoryId = product.categoryId ?? '';

    _loadCategories();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final businessId = _businessId;

    if (!_canUpdate || businessId == null || businessId.trim().isEmpty) {
      setState(() {
        _isLoadingCategories = false;
        _loadError = 'You do not have permission to edit this product.';
      });
      return;
    }

    try {
      final categories = await (widget.database.select(
        widget.database.categories,
      )..where((category) => category.businessId.equals(businessId))).get();

      if (!mounted) return;

      categories.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );

      setState(() {
        _categories = categories;
        _isLoadingCategories = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isLoadingCategories = false;
        _loadError = 'Unable to load categories. Please try again.';
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving || _isLoadingCategories) return;

    if (!_canUpdate) {
      _showMessage('You do not have permission to edit products.');
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final businessId = _businessId;
    if (businessId == null || businessId.trim().isEmpty) {
      _showMessage('Your business session is unavailable.');
      return;
    }

    final categoryId = _selectedCategoryId.isEmpty ? null : _selectedCategoryId;

    if (categoryId != null) {
      final selectedCategory = _categories
          .where((category) => category.id == categoryId)
          .firstOrNull;

      if (selectedCategory == null || !selectedCategory.isActive) {
        _showMessage('Choose an active category or select Uncategorized.');
        return;
      }
    }

    setState(() => _isSaving = true);

    try {
      final updated = await widget.productService.updateProduct(
        businessId: businessId,
        productId: widget.details.product.id,
        name: _nameController.text.trim(),
        categoryId: categoryId,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        imagePath: widget.details.product.imagePath,
      );

      if (!mounted) return;

      if (!updated) {
        _showMessage('Product could not be updated. It may no longer exist.');
        return;
      }

      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;

      _showMessage('Unable to save product changes. Please try again.');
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
    final theme = Theme.of(context);

    if (!_canUpdate) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Product')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'You do not have permission to edit products.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Product'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _buildBody(theme),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton.icon(
          onPressed: _isSaving || _isLoadingCategories ? null : _save,
          icon: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_isSaving ? 'Saving...' : 'Save Changes'),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoadingCategories) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 42),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _isLoadingCategories = true;
                    _loadError = null;
                  });
                  _loadCategories();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Product Information',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Update the product name, category, and description.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _nameController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.words,
                maxLength: 150,
                decoration: const InputDecoration(
                  labelText: 'Product Name',
                  hintText: 'Enter product name',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final name = value?.trim() ?? '';

                  if (name.isEmpty) {
                    return 'Product name is required.';
                  }

                  if (name.length < 2) {
                    return 'Name must contain at least 2 characters.';
                  }

                  if (name.length > 150) {
                    return 'Name cannot exceed 150 characters.';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _selectedCategoryId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  prefixIcon: Icon(Icons.category_outlined),
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('Uncategorized'),
                  ),
                  ..._categories.map(
                    (category) => DropdownMenuItem<String>(
                      value: category.id,
                      enabled: category.isActive,
                      child: Row(
                        children: [
                          Expanded(child: Text(category.name)),
                          if (!category.isActive)
                            Text(
                              'Inactive',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _selectedCategoryId = value);
                        }
                      },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 5,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Optional product description',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.description_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Product variants, prices, SKU, and stock settings '
                          'are not changed here. They will be edited '
                          'separately.',
                          style: theme.textTheme.bodySmall,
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
    );
  }
}
