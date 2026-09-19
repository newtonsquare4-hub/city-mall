import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/product.dart';
import '../../models/business.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../widgets/feed_video_player.dart';
import '../profile/business_profile_screen.dart';
import '../messages/chat_screen.dart';
import '../../services/social_interaction_service.dart';
import 'package:share_plus/share_plus.dart';
import '../map/map_screen.dart';
import '../../services/cart_service.dart';
import '../../widgets/cart_icon_button.dart';
import '../cart/cart_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _supabase = Supabase.instance.client;
  final _socialService = SocialInteractionService();
  final _cartService = CartService();
  
  Business? _business;
  bool _isLoadingBusiness = true;
  bool _isLiked = false;
  bool _isSaved = false;
  bool _isAddingToCart = false;

  @override
  void initState() {
    super.initState();
    _fetchBusiness();
    _initEngagement();
  }

  Future<void> _initEngagement() async {
    final liked = await _socialService.isLiked(widget.product.id);
    final saved = await _socialService.isSaved(widget.product.id);
    if (mounted) {
      setState(() {
        _isLiked = liked;
        _isSaved = saved;
      });
    }
  }

  void _toggleLike() async {
    setState(() => _isLiked = !_isLiked);
    await _socialService.toggleLike(widget.product.id);
  }

  void _toggleSave() async {
    setState(() => _isSaved = !_isSaved);
    await _socialService.toggleSave(widget.product.id);
  }

  void _share() {
    Share.share(
      'Check out ${widget.product.name} at ${widget.product.businessName} on Mova!\nPrice: Tsh ${widget.product.price.toInt()}',
      subject: 'Mova Discovery',
    );
  }

  Future<void> _addToCart() async {
    if (_isAddingToCart) return;
    final user = _supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in to add to cart')));
      return;
    }
    setState(() => _isAddingToCart = true);
    try {
      await _cartService.addToCart(widget.product);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${widget.product.name} added to cart'),
          backgroundColor: AppTheme.teal,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          action: SnackBarAction(label: 'View Cart', textColor: Colors.white, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen()))),
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add to cart: $e')));
    } finally {
      if (mounted) setState(() => _isAddingToCart = false);
    }
  }

  Future<void> _fetchBusiness() async {
    try {
      final response = await _supabase
          .from('businesses')
          .select()
          .eq('id', widget.product.businessId)
          .maybeSingle();
      
      if (mounted) {
        setState(() {
          if (response != null) {
            _business = Business.fromMap(response);
          }
          _isLoadingBusiness = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingBusiness = false);
      debugPrint('Error fetching business for product: $e');
    }
  }

  Widget _buildDesktopBody() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      color: Colors.grey.shade50,
                      child: widget.product.isVideo
                          ? FeedVideoPlayer(videoUrl: widget.product.videoUrl!, play: true)
                          : Image.network(widget.product.imageUrl, fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, size: 40, color: Colors.grey))),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 32),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, children: [_metaTag(widget.product.category, AppTheme.teal.withOpacity(0.1), AppTheme.teal), _metaTag('Available today', Colors.green.shade50, Colors.green.shade700)]),
                    const SizedBox(height: 16),
                    Text(widget.product.name, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
                    const SizedBox(height: 8),
                    Text('Tsh ${widget.product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppTheme.primary)),
                    const SizedBox(height: 20),
                    const Text('Description', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text(widget.product.description.isEmpty ? 'No description provided.' : widget.product.description, style: TextStyle(fontSize: 15, color: Colors.grey.shade800, height: 1.6)),
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 16),
                    if (_isLoadingBusiness) _buildBusinessSkeleton() else if (_business != null) _buildBusinessCard(_business!) else _buildSimpleBusinessInfo(),
                    const SizedBox(height: 24),
                    Row(children: [
                      Expanded(child: ElevatedButton.icon(onPressed: _isAddingToCart ? null : _addToCart, icon: _isAddingToCart ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.shopping_cart_outlined), label: Text(_isAddingToCart ? 'Adding...' : 'Add to Cart'), style: ElevatedButton.styleFrom(backgroundColor: AppTheme.teal, minimumSize: const Size(0, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))))),
                      const SizedBox(width: 12),
                      Expanded(child: ElevatedButton.icon(onPressed: () async {
                        final currentUserId = _supabase.auth.currentUser?.id;
                        if (currentUserId == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in to message'))); return; }
                        String? ownerId = _business?.userId;
                        if ((ownerId == null || ownerId.isEmpty) && widget.product.businessId.isNotEmpty) {
                          try { final biz = await _supabase.from('businesses').select('user_id').eq('id', widget.product.businessId).maybeSingle(); ownerId = biz?['user_id']?.toString(); } catch (_) {}
                        }
                        if (ownerId == null || ownerId.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Seller not found'))); return; }
                        if (ownerId == currentUserId) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You cannot message yourself'))); return; }
                        if (!mounted) return;
                        Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(otherParticipantName: _business?.name ?? widget.product.businessName, otherParticipantId: ownerId)));
                      }, icon: const Icon(Icons.chat_bubble_outline_rounded), label: const Text('Message'), style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, minimumSize: const Size(0, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))))),
                      const SizedBox(width: 12),
                      InkWell(onTap: () { if (_business != null) Navigator.push(context, MaterialPageRoute(builder: (_) => MapScreen(targetBusiness: _business))); }, child: Container(height: 56, width: 56, decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.location_on_outlined))),
                    ]),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: () => Navigator.pop(context)),
          title: Text(widget.product.name, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800)),
          actions: [
            IconButton(icon: const Icon(Icons.ios_share, color: Colors.black), onPressed: _share),
            IconButton(icon: Icon(_isLiked ? Icons.favorite_rounded : Icons.favorite_border, color: _isLiked ? AppTheme.primary : Colors.black), onPressed: _toggleLike),
            IconButton(icon: Icon(_isSaved ? Icons.bookmark_rounded : Icons.bookmark_border, color: _isSaved ? AppTheme.teal : Colors.black), onPressed: _toggleSave),
            const CartIconButton(iconColor: Colors.black),
            const SizedBox(width: 8),
          ],
        ),
        body: _buildDesktopBody(),
      );
    }
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: () => Navigator.pop(context)),
        title: Text(widget.product.name, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share, color: Colors.black), 
            onPressed: _share,
          ),
          IconButton(
            icon: Icon(
              _isLiked ? Icons.favorite_rounded : Icons.favorite_border, 
              color: _isLiked ? AppTheme.primary : Colors.black,
            ), 
            onPressed: _toggleLike,
          ),
          IconButton(
            icon: Icon(
              _isSaved ? Icons.bookmark_rounded : Icons.bookmark_border, 
              color: _isSaved ? AppTheme.teal : Colors.black,
            ), 
            onPressed: _toggleSave,
          ),
          const CartIconButton(iconColor: Colors.black),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Main Product Media
            AspectRatio(
              aspectRatio: 1,
              child: widget.product.isVideo
                  ? FeedVideoPlayer(videoUrl: widget.product.videoUrl!, play: true)
                  : Image.network(
                      widget.product.imageUrl,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: Colors.grey.shade50,
                        child: const Center(child: Icon(Icons.broken_image_outlined, color: Colors.grey, size: 40)),
                      ),
                    ),
            ),

            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _metaTag(widget.product.category, AppTheme.teal.withOpacity(0.1), AppTheme.teal),
                      _metaTag('Available today', Colors.green.shade50, Colors.green.shade700),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(widget.product.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Text(
                    'Tsh ${widget.product.price.toInt().toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.primary),
                  ),
                  const SizedBox(height: 24),
                  
                  const Text('Description', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Text(
                    widget.product.description.isEmpty ? 'No description provided.' : widget.product.description,
                    style: TextStyle(fontSize: 15, color: Colors.grey.shade800, height: 1.5),
                  ),
                  
                  const SizedBox(height: 32),
                  const Divider(),
                  const SizedBox(height: 24),
                  
                  // Business Profile Card
                  if (_isLoadingBusiness)
                    _buildBusinessSkeleton()
                  else if (_business != null)
                    _buildBusinessCard(_business!)
                  else
                    _buildSimpleBusinessInfo(),

                  const SizedBox(height: 120),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
        ),
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isAddingToCart ? null : _addToCart,
                icon: _isAddingToCart ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.shopping_cart_outlined, size: 18),
                label: Text(_isAddingToCart ? 'Adding...' : 'Add to Cart'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.teal,
                  minimumSize: const Size(0, 56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () async {
                  final currentUserId = _supabase.auth.currentUser?.id;
                  if (currentUserId == null) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in to message')));
                    return;
                  }
                  // Resolve business owner user_id (not business.id)
                  String? ownerId = _business?.userId;
                  if ((ownerId == null || ownerId.isEmpty) && widget.product.businessId.isNotEmpty) {
                    try {
                      final biz = await _supabase.from('businesses').select('user_id').eq('id', widget.product.businessId).maybeSingle();
                      ownerId = biz?['user_id']?.toString();
                    } catch (_) {}
                  }
                  // Fallback: if product has user_id directly (legacy)
                  if ((ownerId == null || ownerId.isEmpty) && widget.product.businessId.isNotEmpty) {
                    // Try business's user_id via product's user_id field if available
                    ownerId = null;
                  }
                  if (ownerId == null || ownerId.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Seller not found')));
                    return;
                  }
                  if (ownerId == currentUserId) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You cannot message yourself')));
                    return;
                  }
                  if (!mounted) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ChatScreen(
                        otherParticipantName: _business?.name ?? widget.product.businessName,
                        otherParticipantId: ownerId,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Message'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  minimumSize: const Size(0, 56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            InkWell(
              onTap: () {
                if (_business != null) {
                  Navigator.push(
                    context, 
                    MaterialPageRoute(builder: (context) => MapScreen(targetBusiness: _business))
                  );
                }
              },
              child: Container(
                height: 56,
                width: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3F5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.location_on_outlined, size: 24),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaTag(String label, Color bg, Color text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        label,
        style: TextStyle(color: text, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _buildBusinessCard(Business business) {
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => BusinessProfileScreen(business: business))),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: Colors.grey.shade100,
              backgroundImage: business.logoUrl.isNotEmpty ? NetworkImage(business.logoUrl) : null,
              onBackgroundImageError: business.logoUrl.isNotEmpty ? (_, __) {} : null,
              child: business.logoUrl.isEmpty ? Text(business.name.isNotEmpty ? business.name[0].toUpperCase() : '?', style: const TextStyle(fontWeight: FontWeight.bold)) : null,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(business.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      if (business.isVerified) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.verified, color: Colors.blue, size: 16),
                      ],
                    ],
                  ),
                  Text(
                    business.category,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 12, color: Colors.grey),
                      const SizedBox(width: 2),
                      Text(business.location, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildSimpleBusinessInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const CircleAvatar(radius: 24, child: Icon(Icons.storefront)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.product.businessName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const Text('Local Business', style: TextStyle(color: Colors.grey, fontSize: 12)),
                Text(widget.product.location, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessSkeleton() {
    return Container(
      height: 80,
      width: double.infinity,
      decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(20)),
    );
  }
}
