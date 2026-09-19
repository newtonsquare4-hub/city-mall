import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../models/post.dart';
import '../core/app_theme.dart';
import '../features/discover/product_detail_screen.dart';
import '../features/profile/business_profile_screen.dart';
import '../services/social_interaction_service.dart';
import '../services/cart_service.dart';
import '../models/comment.dart';
import 'feed_video_player.dart';

class ProductPostCard extends StatefulWidget {
  final Post post;
  final int index;
  final bool playVideo;
  final VoidCallback? onImageError;

  const ProductPostCard({
    super.key, 
    required this.post, 
    required this.index,
    this.playVideo = false,
    this.onImageError,
  });

  @override
  State<ProductPostCard> createState() => _ProductPostCardState();
}

class _ProductPostCardState extends State<ProductPostCard> {
  final _supabase = Supabase.instance.client;
  final _socialService = SocialInteractionService();
  final _cartService = CartService();
  
  bool _isLiked = false;
  bool _isSaved = false;
  int _likesCount = 0;
  int _commentsCount = 0;
  bool _isLoading = true;
  bool _isAddingCart = false;
  
  late Stream<int> _likesStream;
  late Stream<int> _commentsStream;

  @override
  void initState() {
    super.initState();
    _likesCount = widget.post.likes;
    _commentsCount = widget.post.comments;
    
    _likesStream = _socialService.getLikesCountStream(widget.post.product.id);
    _commentsStream = _socialService.getCommentsCountStream(widget.post.product.id);
    
    _initEngagement();
  }

  Future<void> _initEngagement() async {
    try {
      final results = await Future.wait([
        _socialService.isLiked(widget.post.product.id),
        _socialService.isSaved(widget.post.product.id),
        _socialService.getLikeCount(widget.post.product.id),
      ]);

      if (mounted) {
        setState(() {
          _isLiked = results[0] as bool;
          _isSaved = results[1] as bool;
          _likesCount = results[2] as int;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggleLike() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    setState(() {
      _isLiked = !_isLiked;
      _likesCount += _isLiked ? 1 : -1;
    });
    try {
      final successLiked = await _socialService.toggleLike(widget.post.product.id);
      if (successLiked != _isLiked) {
        setState(() => _isLiked = successLiked);
      }
    } catch (e) {
      setState(() {
        _isLiked = !_isLiked;
        _likesCount += _isLiked ? 1 : -1;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn\'t update like')));
    }
  }

  void _toggleSave() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    setState(() => _isSaved = !_isSaved);
    try {
      final successSaved = await _socialService.toggleSave(widget.post.product.id);
      if (successSaved != _isSaved) setState(() => _isSaved = successSaved);
    } catch (e) {
      setState(() => _isSaved = !_isSaved);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn\'t save product')));
    }
  }

  Future<void> _handleAddToCart() async {
    if (_isAddingCart) return;
    final user = _supabase.auth.currentUser;
    if (user == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in to add to cart')));
      return;
    }
    setState(() => _isAddingCart = true);
    try {
      await _cartService.addToCart(widget.post.product);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${widget.post.product.name} added to cart'),
            backgroundColor: AppTheme.teal,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    } finally {
      if (mounted) setState(() => _isAddingCart = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 1100;
    return Container(
      margin: EdgeInsets.only(bottom: isDesktop ? 0 : 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isDesktop ? BorderRadius.circular(16) : null,
      ),
      clipBehavior: isDesktop ? Clip.antiAlias : Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Business Header – clean, tappable
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => BusinessProfileScreen(business: widget.post.business))),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.grey.shade200, width: 1)),
                    child: CircleAvatar(
                      radius: 19,
                      backgroundColor: Colors.grey.shade100,
                      backgroundImage: widget.post.business.logoUrl.isNotEmpty ? NetworkImage(widget.post.business.logoUrl) : null,
                      onBackgroundImageError: widget.post.business.logoUrl.isNotEmpty ? (e, s) => debugPrint('avatar error: $e') : null,
                      child: widget.post.business.logoUrl.isEmpty ? Text(widget.post.business.name.isNotEmpty ? widget.post.business.name[0].toUpperCase() : '?', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)) : null,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => BusinessProfileScreen(business: widget.post.business))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(child: Text(widget.post.business.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, letterSpacing: -0.2), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          if (widget.post.business.isVerified) ...[const SizedBox(width: 4), const Icon(Icons.verified_rounded, color: Colors.blue, size: 14)],
                        ]),
                        Row(children: [
                          Icon(Icons.location_on_rounded, size: 11, color: Colors.grey.shade500),
                          const SizedBox(width: 2),
                          Expanded(child: Text(widget.post.business.location.isNotEmpty ? widget.post.business.location : widget.post.product.location, style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        ]),
                      ],
                    ),
                  ),
                ),
                IconButton(icon: const Icon(Icons.more_horiz_rounded, size: 20, color: Colors.black54), onPressed: () {}, visualDensity: VisualDensity.compact),
              ],
            ),
          ),

          // 2. Media – clean, properly sized, no excessive space
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onDoubleTap: _toggleLike,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ProductDetailScreen(product: widget.post.product))),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 1.0,
                    child: Container(
                      color: const Color(0xFFF8F9FA),
                      child: widget.post.product.isVideo
                          ? FeedVideoPlayer(videoUrl: widget.post.product.videoUrl!, play: widget.playVideo, onError: widget.onImageError)
                          : Image.network(
                              widget.post.product.imageUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              gaplessPlayback: true,
                              loadingBuilder: (context, child, loadingProgress) {
                                if (loadingProgress == null) return child;
                                return Center(child: CircularProgressIndicator(value: loadingProgress.expectedTotalBytes != null ? loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes! : null, strokeWidth: 2, color: AppTheme.primary.withValues(alpha: 0.3)));
                              },
                              errorBuilder: (context, error, stackTrace) {
                                if (widget.onImageError != null) WidgetsBinding.instance.addPostFrameCallback((_) => widget.onImageError!());
                                return const Center(child: Icon(Icons.broken_image_outlined, color: Colors.grey, size: 36));
                              },
                            ),
                    ),
                  ),
                  if (widget.post.product.isVideo)
                    Positioned(
                      bottom: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(100)),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow_rounded, color: Colors.white, size: 13), SizedBox(width: 3), Text('Video', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))]),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 3. Action bar – polished, evenly spaced, proper Material icons
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isDesktop ? 6 : 2, vertical: 2),
            child: Row(
              children: [
                _actionButton(icon: _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: _isLiked ? AppTheme.primary : const Color(0xFF1A1A1A), onTap: _toggleLike, semantic: _isLiked ? 'Unlike' : 'Like'),
                _actionButton(icon: Icons.chat_bubble_outline_rounded, onTap: () => _showCommentsSheet(context), semantic: 'Comment'),
                _actionButton(icon: Icons.send_rounded, onTap: () { Share.share('Check out ${widget.post.product.name} at ${widget.post.business.name} on Mova!\nPrice: ${AppTheme.formatCurrency(widget.post.product.price)}\nLocation: ${widget.post.product.location}', subject: 'Mova Discovery'); }, semantic: 'Share'),
                _actionButton(icon: Icons.shopping_cart_outlined, onTap: _handleAddToCart, isLoading: _isAddingCart, semantic: 'Add to Cart'),
                const Spacer(),
                _actionButton(icon: _isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: _isSaved ? AppTheme.teal : const Color(0xFF1A1A1A), onTap: _toggleSave, semantic: 'Save'),
              ],
            ),
          ),

          // 4. Product info – clear hierarchy: name + price immediately visible
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_isLoading)
                  StreamBuilder<int>(
                    stream: _likesStream,
                    initialData: _likesCount,
                    builder: (context, snapshot) {
                      final count = snapshot.data ?? 0;
                      if (count == 0) return const SizedBox.shrink();
                      return Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('$count ${count == 1 ? 'like' : 'likes'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF1A1A1A))));
                    },
                  ),
                // Name + Price row – price primary, name strong
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(widget.post.product.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, letterSpacing: -0.3, color: Color(0xFF1A1A1A), height: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 12),
                    Text(AppTheme.formatCurrency(widget.post.product.price), style: const TextStyle(fontWeight: FontWeight.w900, color: AppTheme.primary, fontSize: 15.5, letterSpacing: -0.3)),
                  ],
                ),
                const SizedBox(height: 4),
                // Business line
                Row(children: [
                  Icon(Icons.storefront_rounded, size: 12, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Expanded(child: Text(widget.post.business.name, style: TextStyle(color: Colors.grey.shade700, fontSize: 12, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  Icon(Icons.location_on_rounded, size: 12, color: Colors.grey.shade500),
                  const SizedBox(width: 2),
                  Flexible(child: Text(widget.post.product.location, style: TextStyle(color: Colors.grey.shade600, fontSize: 11, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
                if (widget.post.product.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(widget.post.product.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: const Color(0xFF2D2D2D), fontSize: 13, height: 1.35, fontWeight: FontWeight.w400)),
                ],
                const SizedBox(height: 10),
                // Badges: category, stock, service
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (widget.post.product.category.isNotEmpty) _metaChip(widget.post.product.category, const Color(0xFFEFF6FF), const Color(0xFF1D4ED8), Icons.sell_rounded),
                    _metaChip('In stock', const Color(0xFFECFDF5), const Color(0xFF047857), Icons.check_circle_rounded),
                    if (widget.post.product.category.toLowerCase() == 'services') _metaChip('Service', const Color(0xFFFFF7ED), const Color(0xFF9A3412), Icons.handyman_rounded),
                  ],
                ),
                const SizedBox(height: 12),
                // Prominent Add to Cart – uses existing cart functionality, visually obvious
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: _isAddingCart ? null : _handleAddToCart,
                    icon: _isAddingCart ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.shopping_cart_outlined, size: 18),
                    label: Text(_isAddingCart ? 'Adding...' : 'Add to Cart', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                StreamBuilder<int>(
                  stream: _commentsStream,
                  initialData: _commentsCount,
                  builder: (context, snapshot) {
                    final count = snapshot.data ?? 0;
                    return GestureDetector(
                      onTap: () => _showCommentsSheet(context),
                      child: Text(count == 0 ? 'Be the first to comment' : 'View all $count comments', style: TextStyle(color: Colors.grey.shade500, fontSize: 12.5, fontWeight: FontWeight.w500)),
                    );
                  },
                ),
                const SizedBox(height: 4),
                Text(widget.post.timestamp.isNotEmpty ? widget.post.timestamp : 'Just now', style: TextStyle(color: Colors.grey.shade400, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.2)),
              ],
            ),
          ),
          Divider(height: 1, color: Colors.grey.shade100, thickness: 8),
        ],
      ),
    );
  }

  Widget _actionButton({required IconData icon, Color color = const Color(0xFF1A1A1A), required VoidCallback onTap, bool isLoading = false, String? semantic}) {
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Semantics(
        label: semantic,
        button: true,
        child: InkWell(
          onTap: isLoading ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            child: isLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(icon, color: color, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _metaChip(String label, Color bg, Color fg, IconData icon) {
    if (label.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(100), border: Border.all(color: fg.withValues(alpha: 0.12))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 11, color: fg),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  void _showCommentsSheet(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 1100;
    if (isDesktop) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.of(ctx).size.height * 0.82),
            child: ClipRRect(borderRadius: BorderRadius.circular(20), child: _CommentsBottomSheet(productId: widget.post.product.id, onCommentCountChanged: (count) => setState(() => _commentsCount = count))),
          ),
        ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CommentsBottomSheet(productId: widget.post.product.id, onCommentCountChanged: (count) => setState(() => _commentsCount = count)),
    );
  }
}

class _CommentsBottomSheet extends StatefulWidget {
  final String productId;
  final Function(int) onCommentCountChanged;
  const _CommentsBottomSheet({required this.productId, required this.onCommentCountChanged});
  @override
  State<_CommentsBottomSheet> createState() => _CommentsBottomSheetState();
}

class _CommentsBottomSheetState extends State<_CommentsBottomSheet> {
  final _supabase = Supabase.instance.client;
  final _socialService = SocialInteractionService();
  final _controller = TextEditingController();
  bool _isSubmitting = false;
  String? get _currentUserId => _supabase.auth.currentUser?.id;
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  Future<void> _postComment() async {
    if (_controller.text.trim().isEmpty) return;
    setState(() => _isSubmitting = true);
    try { await _socialService.addComment(widget.productId, _controller.text); _controller.clear(); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to post comment'))); } finally { if (mounted) setState(() => _isSubmitting = false); }
  }
  Future<void> _deleteComment(String commentId) async {
    try { await _socialService.deleteComment(commentId); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to delete comment'))); }
  }
  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7, minChildSize: 0.5, maxChildSize: 0.95,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        child: Column(children: [
          const SizedBox(height: 12), Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))), const SizedBox(height: 12),
          const Text('Comments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), const Divider(),
          Expanded(child: StreamBuilder<List<Comment>>(stream: _socialService.getCommentsStream(widget.productId), builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            final comments = snapshot.data ?? [];
            WidgetsBinding.instance.addPostFrameCallback((_) => widget.onCommentCountChanged(comments.length));
            if (comments.isEmpty) return const Center(child: Text('No comments yet', style: TextStyle(color: Colors.grey)));
            return ListView.builder(controller: scrollController, padding: const EdgeInsets.all(20), itemCount: comments.length, itemBuilder: (context, index) {
              final comment = comments[index]; final isOwn = comment.userId == _currentUserId;
              return Padding(padding: const EdgeInsets.only(bottom: 20), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 18, backgroundColor: Colors.grey.shade100, child: Text(comment.userId.substring(0, 1).toUpperCase())),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(comment.userProfile?['full_name'] ?? 'User ${comment.userId.substring(0, 4)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)), const SizedBox(height: 4), Text(comment.content, style: const TextStyle(fontSize: 14))])),
                if (isOwn) IconButton(icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.grey), onPressed: () => _deleteComment(comment.id)),
              ]));
            });
          })),
          const Divider(),
          Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.of(context).viewInsets.bottom + 20), child: Row(children: [
            const CircleAvatar(radius: 18, child: Icon(Icons.person_rounded, size: 18)),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _controller, decoration: InputDecoration(hintText: 'Add a comment...', border: InputBorder.none, fillColor: Colors.grey.shade50, filled: true, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none)))),
            TextButton(onPressed: _isSubmitting ? null : _postComment, child: _isSubmitting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Post', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary))),
          ])),
        ]),
      ),
    );
  }
}
