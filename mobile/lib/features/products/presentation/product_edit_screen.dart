import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../models/product_details.dart';
import '../services/product_image_storage_service.dart';
import '../services/product_service.dart';

class ProductEditScreen extends StatefulWidget {
  const ProductEditScreen({
    super.key,
    required this.controller,
    required this.productService,
    required this.database,
    required this.details,
    this.imageStorageService,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;
  final ProductDetails details;
  final ProductImageStorageService? imageStorageService;

  @override
  State<ProductEditScreen> createState() => _ProductEditScreenState();
}

class _ProductEditScreenState extends State<ProductEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ProductImageStorageService _imageStorageService;

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;

  late final String? _originalImagePath;
  String? _selectedImagePath;
  String? _stagedImagePath;

  List<Category> _categories = [];
  String _selectedCategoryId = '';

  bool _isLoadingCategories = true;
  bool _isSaving = false;
  bool _isPickingImage = false;
  String? _loadError;

  String? get _businessId => widget.controller.session?.user.businessId;

  bool get _canUpdate => widget.controller.hasPermission('products.update');

  bool get _hasImage =>
      _selectedImagePath != null && _selectedImagePath!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();

    _imageStorageService =
        widget.imageStorageService ?? ProductImageStorageService();

    final product = widget.details.product;

    _nameController = TextEditingController(text: product.name);
    _descriptionController = TextEditingController(
      text: product.description ?? '',
    );

    _selectedCategoryId = product.categoryId ?? '';
    _originalImagePath = product.imagePath;
    _selectedImagePath = product.imagePath;

    _loadCategories();
  }

  @override
  void dispose() {
    // If editing was cancelled, clean up the newly staged image.
    // An active save operation owns its own cleanup lifecycle.
    final stagedImagePath = _stagedImagePath;

    if (!_isSaving && stagedImagePath != null) {
      unawaited(_deleteImageSafely(stagedImagePath));
    }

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

  Future<void> _showImageSourcePicker() async {
    if (_isSaving || _isPickingImage) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('Take a photo'),
                  onTap: () {
                    Navigator.of(sheetContext).pop(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  onTap: () {
                    Navigator.of(sheetContext).pop(ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || source == null) return;

    await _pickImage(source);
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isSaving || _isPickingImage) return;

    setState(() => _isPickingImage = true);

    String? newImagePath;

    try {
      newImagePath = await _imageStorageService.pickAndStore(source: source);

      if (!mounted) {
        await _deleteImageSafely(newImagePath);
        return;
      }

      if (newImagePath == null) return;

      final previousStagedImage = _stagedImagePath;

      setState(() {
        _selectedImagePath = newImagePath;
        _stagedImagePath = newImagePath;
      });

      if (previousStagedImage != null && previousStagedImage != newImagePath) {
        await _deleteImageSafely(previousStagedImage);
      }
    } catch (_) {
      if (newImagePath != null) {
        await _deleteImageSafely(newImagePath);
      }

      if (mounted) {
        _showMessage('Unable to select the image. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingImage = false);
      }
    }
  }

  void _removeImage() {
    if (_isSaving || _isPickingImage || !_hasImage) return;

    setState(() {
      _selectedImagePath = null;
    });
  }

  Future<void> _deleteImageSafely(String? imagePath) async {
    if (imagePath == null || imagePath.trim().isEmpty) return;

    try {
      await _imageStorageService.deleteOwnedImage(imagePath);
    } catch (_) {
      // Image cleanup must not invalidate a successful product update.
    }
  }

  Future<void> _save() async {
    if (_isSaving || _isLoadingCategories || _isPickingImage) return;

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
        imagePath: _selectedImagePath,
      );

      if (!updated) {
        if (!mounted) return;

        _showMessage('Product could not be updated. It may no longer exist.');
        return;
      }

      // The database update succeeded. It is now safe to clean up
      // images that are no longer referenced by this product.
      if (_originalImagePath != _selectedImagePath) {
        await _deleteImageSafely(_originalImagePath);
      }

      if (_stagedImagePath != null && _stagedImagePath != _selectedImagePath) {
        await _deleteImageSafely(_stagedImagePath);
      }

      _stagedImagePath = null;

      if (!mounted) return;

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
            onPressed: _isSaving || _isPickingImage ? null : _save,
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
          onPressed: _isSaving || _isLoadingCategories || _isPickingImage
              ? null
              : _save,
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
                'Update the product name, category, image, and description.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              _buildImageSection(theme),
              const SizedBox(height: 24),
              TextFormField(
                controller: _nameController,
                enabled: !_isSaving && !_isPickingImage,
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
                onChanged: _isSaving || _isPickingImage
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
                enabled: !_isSaving && !_isPickingImage,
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

  Widget _buildImageSection(ThemeData theme) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Product Image',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 112,
                  height: 112,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _isPickingImage
                      ? const Center(child: CircularProgressIndicator())
                      : !_hasImage
                      ? _buildImagePlaceholder(theme)
                      : Image.file(
                          File(_selectedImagePath!),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return _buildImagePlaceholder(theme);
                          },
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _hasImage
                            ? 'Product image selected'
                            : 'No product image',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _isSaving || _isPickingImage
                            ? null
                            : _showImageSourcePicker,
                        icon: Icon(
                          _hasImage
                              ? Icons.edit_outlined
                              : Icons.add_photo_alternate_outlined,
                        ),
                        label: Text(_hasImage ? 'Change image' : 'Add image'),
                      ),
                      if (_hasImage) ...[
                        const SizedBox(height: 4),
                        TextButton.icon(
                          onPressed: _isSaving || _isPickingImage
                              ? null
                              : _removeImage,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Remove image'),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Choose a photo from your gallery or take a new one.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePlaceholder(ThemeData theme) {
    return Center(
      child: Icon(
        Icons.inventory_2_outlined,
        size: 42,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
