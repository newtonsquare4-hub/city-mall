import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/cart_item.dart';
import '../../services/cart_service.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _cartService = CartService();

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear cart?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('Remove all items from your cart?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _cartService.clearCart();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cart cleared')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8F9FA) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Shopping Cart', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
        centerTitle: true,
        actions: [
          StreamBuilder<List<CartItem>>(
            stream: _cartService.watchCartItems(),
            builder: (context, snap) {
              final hasItems = (snap.data?.isNotEmpty ?? false);
              if (!hasItems) return const SizedBox.shrink();
              return TextButton(
                onPressed: () => _confirmClear(context),
                child: const Text('Clear', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800)),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<CartItem>>(
        stream: _cartService.watchCartItems(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return _buildEmptyState(isDesktop);
          }
          final subtotal = CartService.calcSubtotal(items);
          final totalQty = CartService.calcTotalQty(items);

          if (isDesktop) {
            return _buildDesktopLayout(items, subtotal, totalQty);
          }

          return _buildMobileLayout(items, subtotal, totalQty);
        },
      ),
    );
  }

  Widget _buildMobileLayout(List<CartItem> items, double subtotal, int totalQty) {
    final grouped = CartService.groupByBusiness(items);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final entry in grouped.entries) ...[
                _buildBusinessSectionMobile(entry.value, entry.key),
                const SizedBox(height: 16),
              ],
              _buildCheckoutNote(),
              const SizedBox(height: 100),
            ],
          ),
        ),
        _buildSummaryBar(subtotal, totalQty, false),
      ],
    );
  }

  Widget _buildDesktopLayout(List<CartItem> items, double subtotal, int totalQty) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Cart Items Table
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('Items (${items.length})', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                              const Spacer(),
                              const Text('Price', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(width: 80),
                              const Text('Quantity', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(width: 80),
                              const Text('Subtotal', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 13)),
                            ],
                          ),
                          const Divider(height: 40),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const Divider(height: 40),
                            itemBuilder: (context, index) => _buildCartRowDesktop(items[index]),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildCheckoutNote(),
                  ],
                ),
              ),
              const SizedBox(width: 32),
              // Right: Order Summary
              SizedBox(
                width: 340,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Order Summary', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Items', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)),
                          Text('$totalQty', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Subtotal', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)),
                          Text(AppTheme.formatCurrency(subtotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const Divider(height: 40),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Amount', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                          Text(AppTheme.formatCurrency(subtotal), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.primary)),
                        ],
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton(
                        onPressed: _showCheckoutInfo,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          minimumSize: const Size(double.infinity, 56),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Checkout', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Continue Shopping', style: TextStyle(fontWeight: FontWeight.w800)),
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

  Widget _buildBusinessSectionMobile(List<CartItem> items, String groupKey) {
    final businessName = items.first.businessName;
    final businessLocation = items.first.businessLocation;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Icon(Icons.storefront_rounded, size: 18, color: AppTheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(businessName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    Text(businessLocation.isEmpty ? 'Local seller' : businessLocation, style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                  ]),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: Colors.grey.shade100),
          ...items.map((item) => _buildCartRowMobile(item)),
        ],
      ),
    );
  }

  Widget _buildCartRowMobile(CartItem item) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildItemImage(item, 72),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.productName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 6),
              Text(AppTheme.formatCurrency(item.price), style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primary, fontSize: 14)),
              const SizedBox(height: 4),
              Text('Subtotal: ${AppTheme.formatCurrency(item.subtotal)}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ]),
          ),
          Column(
            children: [
              _buildQtyControls(item),
              const SizedBox(height: 8),
              _buildRemoveBtn(item),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCartRowDesktop(CartItem item) {
    return Row(
      children: [
        _buildItemImage(item, 80),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.productName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.storefront_rounded, size: 12, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(item.businessName, style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 24),
        Text(AppTheme.formatCurrency(item.price), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(width: 50),
        _buildQtyControls(item),
        const SizedBox(width: 50),
        Text(AppTheme.formatCurrency(item.subtotal), style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primary)),
        const SizedBox(width: 24),
        _buildRemoveBtn(item),
      ],
    );
  }

  Widget _buildItemImage(CartItem item, double size) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: size,
        height: size,
        color: Colors.grey.shade100,
        child: item.productImage.isNotEmpty
            ? Image.network(
                item.productImage,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.grey),
              )
            : const Icon(Icons.image_outlined, color: Colors.grey),
      ),
    );
  }

  Widget _buildQtyControls(CartItem item) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _qtyBtn(Icons.remove_rounded, () => _cartService.decrementQuantity(item.id, item.quantity)),
        Container(
          width: 36,
          alignment: Alignment.center,
          child: Text('${item.quantity}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
        ),
        _qtyBtn(Icons.add_rounded, () => _cartService.incrementQuantity(item.id, item.quantity)),
      ],
    );
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, size: 16),
      ),
    );
  }

  Widget _buildRemoveBtn(CartItem item) {
    return IconButton(
      icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
      onPressed: () => _cartService.removeItem(item.id),
      tooltip: 'Remove item',
    );
  }

  Widget _buildCheckoutNote() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFECB3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 20, color: Color(0xFF8D6E00)),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Mova does not process payments. Contact sellers via messages to complete transactions.',
              style: TextStyle(fontSize: 13, color: Color(0xFF5D4037), fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryBar(double subtotal, int totalQty, bool isDesktop) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, isDesktop ? 16 : 32),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -4))],
      ),
      child: Row(
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$totalQty items', style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w700)),
            Text(AppTheme.formatCurrency(subtotal), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
          ]),
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton(
              onPressed: _showCheckoutInfo,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                minimumSize: const Size(0, 52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Checkout', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }

  void _showCheckoutInfo() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Checkout not enabled — contact sellers via messages to complete orders.')),
    );
  }

  Widget _buildEmptyState(bool isDesktop) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: AppTheme.primary.withOpacity(0.08), shape: BoxShape.circle),
              child: const Icon(Icons.shopping_cart_outlined, size: 48, color: AppTheme.primary),
            ),
            const SizedBox(height: 24),
            const Text('Your cart is empty', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
            const SizedBox(height: 8),
            const Text(
              'Browse real products and tap "Add to Cart" to save them here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 14),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                minimumSize: const Size(200, 56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Start Shopping', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}
