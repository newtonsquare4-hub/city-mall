import 'package:flutter/material.dart';
import 'package:badges/badges.dart' as badges;
import '../core/app_theme.dart';
import '../services/cart_service.dart';
import '../features/cart/cart_screen.dart';

class CartIconButton extends StatelessWidget {
  final Color iconColor;
  final Color? badgeColor;
  const CartIconButton({super.key, this.iconColor = Colors.black, this.badgeColor});

  @override
  Widget build(BuildContext context) {
    final cartService = CartService();
    return StreamBuilder<int>(
      stream: cartService.watchCartCount(),
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        final iconBtn = IconButton(
          icon: Icon(Icons.shopping_cart_outlined, color: iconColor, size: 24),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen())),
        );
        if (count == 0) return iconBtn;
        return badges.Badge(
          position: badges.BadgePosition.topEnd(top: 6, end: 6),
          showBadge: true,
          badgeContent: Text(count > 99 ? '99+' : count.toString(), style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
          badgeStyle: badges.BadgeStyle(badgeColor: badgeColor ?? AppTheme.primary, padding: const EdgeInsets.all(4)),
          child: iconBtn,
        );
      },
    );
  }
}
