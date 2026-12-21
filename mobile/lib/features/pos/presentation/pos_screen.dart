import 'package:flutter/material.dart';

import '../../../app/application_session_controller.dart';
import '../models/pos_catalog_item.dart';
import '../services/pos_catalog_service.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({
    required this.controller,
    required this.catalogService,
    super.key,
  });

  final ApplicationSessionController controller;
  final PosCatalogService catalogService;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  static const int _quantityStep = 1000;

  final TextEditingController _searchController = TextEditingController();

  List<PosCatalogItem> _items = const [];
  final Map<String, _CartLine> _cart = {};

  bool _isLoading = true;
  String? _errorMessage;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    final session = widget.controller.session;
    final branch = session?.activeBranch;

    if (session == null || branch == null) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'An authenticated branch is required to open POS.';
      });
      return;
    }

    final requestVersion = ++_requestVersion;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await widget.catalogService.getCatalog(
        businessId: session.user.businessId,
        branchId: branch.id,
        search: _searchController.text,
        limit: 100,
      );

      if (!mounted || requestVersion != _requestVersion) return;

      setState(() {
        _items = items;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  void _addToCart(PosCatalogItem item) {
    if (item.isOutOfStock) {
      _showMessage('This product is out of stock.');
      return;
    }

    final existing = _cart[item.variantId];
    final currentQuantity = existing?.quantityMilliunits ?? 0;

    final requestedQuantity = currentQuantity == 0
        ? _quantityStep
        : currentQuantity + _quantityStep;

    final availableStock = item.availableStockMilliunits;

    final newQuantity = item.trackStock
        ? requestedQuantity.clamp(0, availableStock ?? 0).toInt()
        : requestedQuantity;

    if (newQuantity <= currentQuantity) {
      _showMessage('Available stock limit reached.');
      return;
    }

    setState(() {
      _cart[item.variantId] = _CartLine(
        item: item,
        quantityMilliunits: newQuantity,
      );
    });

    _showMessage(
      existing == null ? 'Added to cart.' : 'Cart quantity updated.',
    );
  }

  void _changeQuantity(String variantId, int change) {
    final existing = _cart[variantId];
    if (existing == null) return;

    final requestedQuantity = existing.quantityMilliunits + change;

    if (requestedQuantity <= 0) {
      setState(() {
        _cart.remove(variantId);
      });
      return;
    }

    final item = existing.item;
    final availableStock = item.availableStockMilliunits;

    if (item.trackStock && requestedQuantity > (availableStock ?? 0)) {
      _showMessage('Available stock limit reached.');
      return;
    }

    setState(() {
      _cart[variantId] = _CartLine(
        item: item,
        quantityMilliunits: requestedQuantity,
      );
    });
  }

  void _removeFromCart(String variantId) {
    setState(() {
      _cart.remove(variantId);
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  BigInt get _subtotalPaisa {
    var subtotal = BigInt.zero;

    for (final line in _cart.values) {
      final numerator =
          BigInt.from(line.item.sellingPricePaisa) *
          BigInt.from(line.quantityMilliunits);

      final lineTotal = (numerator + BigInt.from(500)) ~/ BigInt.from(1000);

      subtotal += lineTotal;
    }

    return subtotal;
  }

  int get _cartLineCount => _cart.length;

  String _formatPaisa(int paisa) {
    return _formatBigIntPaisa(BigInt.from(paisa));
  }

  String _formatBigIntPaisa(BigInt paisa) {
    final rupees = paisa ~/ BigInt.from(100);
    final remainder = (paisa % BigInt.from(100)).toString().padLeft(2, '0');

    return 'Rs. $rupees.$remainder';
  }

  String _formatStock(int milliunits) {
    final whole = milliunits ~/ 1000;
    final fraction = (milliunits % 1000).toString().padLeft(3, '0');
    return '$whole.$fraction';
  }

  void _showCart() {
    if (_cart.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, sheetSetState) {
            void updateCart(VoidCallback action) {
              setState(action);
              sheetSetState(() {});
            }

            final lines = _cart.values.toList();

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Shopping Cart',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '${_cart.length} lines',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: _cart.isEmpty
                          ? const Center(child: Text('Your cart is empty.'))
                          : ListView.separated(
                              itemCount: lines.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 20),
                              itemBuilder: (context, index) {
                                final line = lines[index];
                                final item = line.item;

                                final lineTotal = _lineTotalPaisa(line);

                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEAF2F8),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.inventory_2_outlined,
                                        color: Color(0xFF164E75),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.productName,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            item.variantName,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            _formatPaisa(
                                              item.sellingPricePaisa,
                                            ),
                                            style: const TextStyle(
                                              color: Color(0xFF164E75),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              _QuantityButton(
                                                icon: Icons.remove,
                                                onPressed: () {
                                                  updateCart(
                                                    () => _changeQuantity(
                                                      item.variantId,
                                                      -_quantityStep,
                                                    ),
                                                  );
                                                },
                                              ),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                    ),
                                                child: Text(
                                                  _formatStock(
                                                    line.quantityMilliunits,
                                                  ),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              _QuantityButton(
                                                icon: Icons.add,
                                                onPressed: () {
                                                  updateCart(
                                                    () => _changeQuantity(
                                                      item.variantId,
                                                      _quantityStep,
                                                    ),
                                                  );
                                                },
                                              ),
                                              const Spacer(),
                                              IconButton(
                                                tooltip: 'Remove item',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onPressed: () {
                                                  updateCart(
                                                    () => _removeFromCart(
                                                      item.variantId,
                                                    ),
                                                  );
                                                },
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: Colors.redAccent,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _formatBigIntPaisa(lineTotal),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                    const Divider(),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Subtotal',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          _formatBigIntPaisa(_subtotalPaisa),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF164E75),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _cart.isEmpty
                            ? null
                            : () {
                                Navigator.of(sheetContext).pop();
                                _showMessage(
                                  'Cart saved. Checkout will be added in the next stage.',
                                );
                              },
                        child: const Text('Continue shopping'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  BigInt _lineTotalPaisa(_CartLine line) {
    final numerator =
        BigInt.from(line.item.sellingPricePaisa) *
        BigInt.from(line.quantityMilliunits);

    return (numerator + BigInt.from(500)) ~/ BigInt.from(1000);
  }

  @override
  Widget build(BuildContext context) {
    final branch = widget.controller.session?.activeBranch;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Point of Sale',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh catalogue',
            onPressed: _isLoading ? null : _loadCatalog,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (branch != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                color: const Color(0xFFEAF2F8),
                child: Row(
                  children: [
                    const Icon(Icons.store_outlined, color: Color(0xFF164E75)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        branch.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF164E75),
                        ),
                      ),
                    ),
                    Text(
                      '${_items.length} products',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onChanged: (_) => _loadCatalog(),
                decoration: InputDecoration(
                  hintText: 'Search products, variants or SKU',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            _loadCatalog();
                          },
                          icon: const Icon(Icons.close),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
            ),
            Expanded(child: _buildContent()),
          ],
        ),
      ),
      bottomNavigationBar: _cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _showCart,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.shopping_cart_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'View cart ($_cartLineCount)',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        _formatBigIntPaisa(_subtotalPaisa),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 44,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              const Text(
                'Unable to load products',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loadCatalog,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 52,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 12),
              const Text(
                'No products found',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _searchController.text.isEmpty
                    ? 'Active products will appear here when they are available for sale.'
                    : 'Try a different product name, variant or SKU.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1100
            ? 5
            : width >= 750
            ? 4
            : width >= 500
            ? 3
            : 2;

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          itemCount: _items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: width < 360 ? 0.82 : 0.92,
          ),
          itemBuilder: (context, index) {
            final item = _items[index];
            final cartLine = _cart[item.variantId];

            return _PosProductCard(
              item: item,
              quantityMilliunits: cartLine?.quantityMilliunits ?? 0,
              formatPaisa: _formatPaisa,
              formatStock: _formatStock,
              onTap: () => _addToCart(item),
            );
          },
        );
      },
    );
  }
}

class _CartLine {
  const _CartLine({required this.item, required this.quantityMilliunits});

  final PosCatalogItem item;
  final int quantityMilliunits;
}

class _QuantityButton extends StatelessWidget {
  const _QuantityButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton.filledTonal(
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        iconSize: 17,
        icon: Icon(icon),
      ),
    );
  }
}

class _PosProductCard extends StatelessWidget {
  const _PosProductCard({
    required this.item,
    required this.quantityMilliunits,
    required this.formatPaisa,
    required this.formatStock,
    required this.onTap,
  });

  final PosCatalogItem item;
  final int quantityMilliunits;
  final String Function(int) formatPaisa;
  final String Function(int) formatStock;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outOfStock = item.isOutOfStock;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: outOfStock ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 38,
                        color: Colors.blueGrey.shade300,
                      ),
                      if (quantityMilliunits > 0)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: CircleAvatar(
                            radius: 12,
                            backgroundColor: const Color(0xFF164E75),
                            child: const Icon(
                              Icons.check,
                              size: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                item.productName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                item.variantName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              if (item.sku != null && item.sku!.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'SKU: ${item.sku}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                formatPaisa(item.sellingPricePaisa),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF164E75),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              if (!item.trackStock)
                const Text(
                  'Stock not tracked',
                  style: TextStyle(fontSize: 10, color: Colors.blueGrey),
                )
              else
                Text(
                  outOfStock
                      ? 'Out of stock'
                      : 'Stock: ${formatStock(item.availableStockMilliunits ?? 0)} ${item.unit}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: outOfStock ? Colors.red : Colors.green.shade700,
                  ),
                ),
              if (quantityMilliunits > 0) ...[
                const SizedBox(height: 5),
                Text(
                  'In cart: ${formatStock(quantityMilliunits)}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF164E75),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
