import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/application_session_controller.dart';
import '../../../core/database/app_database.dart';
import '../../barcode_qr/services/product_code_service.dart';
import '../models/product_list_item.dart';
import '../services/product_service.dart';
import 'product_create_screen.dart';
import 'product_details_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({
    super.key,
    required this.controller,
    required this.productService,
    required this.database,
  });

  final ApplicationSessionController controller;
  final ProductService productService;
  final AppDatabase database;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  static const int _pageSize = 20;
  static const String _allCategories = '__all__';

  final TextEditingController _searchController = TextEditingController();

  Timer? _searchDebounce;

  List<ProductListItem> _products = [];
  List<Category> _categories = [];

  String _categoryFilter = _allCategories;
  String _statusFilter = 'active';

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;

  String? _errorMessage;
  int _requestVersion = 0;

  String? get _businessId => widget.controller.session?.user.businessId;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitialData());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Your authenticated business session is unavailable.';
        });
      }
      return;
    }

    try {
      final categories = await widget.database.getCategoriesForBusiness(
        businessId,
      );

      if (!mounted) return;

      setState(() {
        _categories = categories
            .where((category) => category.isActive)
            .toList();
      });

      await _loadProducts();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load products: $error';
      });
    }
  }

  Future<void> _loadProducts({bool reset = true}) async {
    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) return;
    if (!reset && (_isLoadingMore || _isLoading)) return;

    final requestVersion = ++_requestVersion;
    final offset = reset ? 0 : _products.length;

    setState(() {
      if (reset) {
        _isLoading = true;
        _isLoadingMore = false;
        _errorMessage = null;
      } else {
        _isLoadingMore = true;
      }
    });

    try {
      final products = await widget.productService.getProducts(
        businessId: businessId,
        search: _searchController.text,
        categoryId: _categoryFilter == _allCategories ? null : _categoryFilter,
        isActive: switch (_statusFilter) {
          'active' => true,
          'inactive' => false,
          _ => null,
        },
        limit: _pageSize,
        offset: offset,
      );

      if (!mounted || requestVersion != _requestVersion) return;

      setState(() {
        if (reset) {
          _products = List<ProductListItem>.of(products);
        } else {
          _products.addAll(products);
        }

        _hasMore = products.length == _pageSize;
        _isLoading = false;
        _isLoadingMore = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;

      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        _errorMessage = 'Unable to load products: $error';
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();

    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _loadProducts(),
    );
  }

  void _onCategoryChanged(String? value) {
    if (value == null) return;

    setState(() {
      _categoryFilter = value;
    });

    _loadProducts();
  }

  void _onStatusChanged(String? value) {
    if (value == null) return;

    setState(() {
      _statusFilter = value;
    });

    _loadProducts();
  }

  Future<void> _refresh() async {
    await _loadProducts();
  }

  Future<void> _openCreateProduct() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ProductCreateScreen(
          controller: widget.controller,
          productService: widget.productService,
          database: widget.database,
        ),
      ),
    );

    if (!mounted || created != true) return;

    _searchDebounce?.cancel();
    _searchController.clear();

    setState(() {
      _categoryFilter = _allCategories;
      _statusFilter = 'active';
    });

    await _loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.hasPermission('products.view')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Products')),
        body: const Center(
          child: Text('You do not have permission to view products.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Products',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (widget.controller.hasPermission('products.create'))
            IconButton(
              onPressed: _openCreateProduct,
              icon: const Icon(Icons.add),
              tooltip: 'Add product',
            ),
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh products',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search products or SKU...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                _searchDebounce?.cancel();
                                _loadProducts();
                                setState(() {});
                              },
                              icon: const Icon(Icons.clear),
                              tooltip: 'Clear search',
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _categoryFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: _allCategories,
                              child: Text('All categories'),
                            ),
                            ..._categories.map(
                              (category) => DropdownMenuItem(
                                value: category.id,
                                child: Text(
                                  category.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: _onCategoryChanged,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _statusFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Status',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'active',
                              child: Text('Active'),
                            ),
                            DropdownMenuItem(
                              value: 'inactive',
                              child: Text('Inactive'),
                            ),
                            DropdownMenuItem(
                              value: 'all',
                              child: Text('All products'),
                            ),
                          ],
                          onChanged: _onStatusChanged,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: _buildProductList()),
          ],
        ),
      ),
    );
  }

  Widget _buildProductList() {
    if (_isLoading && _products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null && _products.isEmpty) {
      return _buildMessage(
        icon: Icons.error_outline,
        title: 'Unable to load products',
        message: _errorMessage!,
        action: FilledButton.icon(
          onPressed: _loadInitialData,
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      );
    }

    if (_products.isEmpty) {
      return _buildMessage(
        icon: Icons.inventory_2_outlined,
        title: 'No products found',
        message:
            _searchController.text.isNotEmpty ||
                _categoryFilter != _allCategories
            ? 'Try changing your search or filters.'
            : 'Your product catalogue is currently empty.',
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _products.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index == _products.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: _isLoadingMore
                    ? const CircularProgressIndicator()
                    : OutlinedButton(
                        onPressed: () => _loadProducts(reset: false),
                        child: const Text('Load more'),
                      ),
              ),
            );
          }

          return _buildProductCard(_products[index]);
        },
      ),
    );
  }

  Future<void> _openProductDetails(ProductListItem item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailsScreen(
          controller: widget.controller,
          productService: widget.productService,
          productCodeService: ProductCodeService(widget.database),
          database: widget.database,
          productId: item.product.id,
        ),
      ),
    );
  }

  Widget _buildProductCard(ProductListItem item) {
    final product = item.product;
    final category = item.category;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProductDetails(item),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2F8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: Color(0xFF164E75),
                  size: 25,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      category?.name ?? 'Uncategorized',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    if (product.description?.isNotEmpty == true) ...[
                      const SizedBox(height: 5),
                      Text(
                        product.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusIndicator(isActive: product.isActive),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.grey.shade500),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (action != null) ...[const SizedBox(height: 20), action],
          ],
        ),
      ),
    );
  }
}

class _StatusIndicator extends StatelessWidget {
  const _StatusIndicator({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final color = isActive ? Colors.green.shade700 : Colors.grey.shade700;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isActive ? 'Active' : 'Inactive',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
