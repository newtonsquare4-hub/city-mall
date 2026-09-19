import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/product.dart';
import '../../services/profile_service.dart';
import '../../services/follow_service.dart';
import '../../services/notification_service.dart';
import '../../services/chat_service.dart';
import '../../services/storage_service.dart';
import '../../widgets/feed_video_player.dart';
import '../auth/welcome_screen.dart';
import 'edit_profile_screen.dart';
import 'saved_screen.dart';
import 'follow_list_screen.dart';
import 'my_products_screen.dart';
import '../messages/inbox_screen.dart';
import '../discover/product_detail_screen.dart';
import 'help_center_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _profileService = ProfileService();
  final _followService = FollowService();
  final _notifService = NotificationService();
  final _picker = ImagePicker();

  Profile? _profile;
  bool _isLoading = true;
  String? _error;
  int _followers = 0;
  int _following = 0;
  int _postCount = 0;
  int _savedCount = 0;
  int _unreadNotifs = 0;
  int _unreadMessages = 0;

  List<Product> _myProducts = [];
  List<Product> _savedProducts = [];
  bool _isLoadingPosts = true;
  bool _isLoadingSaved = true;
  bool _isUploadingAvatar = false;

  late TabController _tabController;
  RealtimeChannel? _profileChannel;
  RealtimeChannel? _followChannel;
  RealtimeChannel? _notifChannel;
  RealtimeChannel? _msgChannel;
  RealtimeChannel? _prodChannel;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _initAll();
    _setupRealtime();
  }

  Future<void> _initAll() async {
    await Future.wait([
      _fetchProfile(),
      _fetchFollowCounts(),
      _fetchPostCount(),
      _fetchSavedCount(),
      _fetchUnread(),
      _fetchMyProducts(),
      _fetchSavedProducts(),
    ]);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchProfile() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        setState(() => _error = 'Not signed in');
        return;
      }
      final p = await _profileService.fetchOrCreateMyProfile();
      if (mounted) setState(() => _profile = p);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _fetchFollowCounts() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final f = await _followService.followersCount(uid);
      final g = await _followService.followingCount(uid);
      if (mounted) setState(() { _followers = f; _following = g; });
    } catch (_) {}
  }

  Future<void> _fetchPostCount() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final res = await _supabase.from('products').select('id').eq('user_id', uid);
      if (mounted) setState(() => _postCount = (res as List).length);
    } catch (_) { if (mounted) setState(()=> _postCount = 0); }
  }

  Future<void> _fetchSavedCount() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      // try saved_products then saves
      List? res;
      try { res = await _supabase.from('saved_products').select('id').eq('user_id', uid) as List; }
      catch (_) { try { res = await _supabase.from('saves').select('id').eq('user_id', uid) as List; } catch(_) { res = []; } }
      if (mounted) setState(()=> _savedCount = res?.length ?? 0);
    } catch (_) {}
  }

  Future<void> _fetchUnread() async {
    try {
      final n = await _notifService.unreadCount();
      // messages unread via conversations
      int msgUnread = 0;
      try {
        final uid = _supabase.auth.currentUser?.id;
        if (uid != null) {
          // Count messages where conversation has unread via chat_service
          final convs = await ChatService().getConversations();
          msgUnread = convs.fold<int>(0, (sum, c)=> sum + c.unreadCount);
          if (msgUnread==0) {
            // fallback direct messages table
            final res = await _supabase.from('messages').select('id').neq('sender_id', uid).filter('read_at', 'is', null);
            msgUnread = (res as List).length;
          }
        }
      } catch (_) {}
      if (mounted) setState(() { _unreadNotifs = n; _unreadMessages = msgUnread; });
    } catch (_) {}
  }

  Future<void> _fetchMyProducts() async {
    setState(()=> _isLoadingPosts = true);
    final uid = _supabase.auth.currentUser?.id;
    if (uid==null) { setState(()=> _isLoadingPosts=false); return; }
    try {
      final res = await _supabase.from('products').select().eq('user_id', uid).order('created_at', ascending:false);
      final list = (res as List).map((p)=> Product.fromMap(p)).toList();
      if (mounted) setState(() { _myProducts = list; _isLoadingPosts = false; });
    } catch (e) { if (mounted) setState(()=> _isLoadingPosts=false); }
  }

  Future<void> _fetchSavedProducts() async {
    setState(()=> _isLoadingSaved = true);
    final uid = _supabase.auth.currentUser?.id;
    if (uid==null) { setState(()=>_isLoadingSaved=false); return; }
    try {
      // Try saved_products
      List<Product> products = [];
      try {
        final res = await _supabase.from('saved_products').select('products(*)').eq('user_id', uid);
        final raw = res as List;
        // cleanup stale where products == null
        for (var item in raw) {
          if (item['products']==null) {
            // delete stale
            try { await _supabase.from('saved_products').delete().eq('user_id', uid).eq('product_id', item['product_id']); } catch(_){}
          } else {
            products.add(Product.fromMap(item['products']));
          }
        }
      } catch (e) {
        // fallback saves table
        try {
          final res2 = await _supabase.from('saves').select('products(*)').eq('user_id', uid);
          for (var item in res2 as List) {
            if (item['products']==null) { try { await _supabase.from('saves').delete().eq('user_id', uid).eq('product_id', item['product_id']); } catch(_){} }
            else products.add(Product.fromMap(item['products']));
          }
        } catch (_) {}
      }
      if (mounted) setState(() { _savedProducts = products; _savedCount = products.length; _isLoadingSaved=false; });
    } catch (e) { if(mounted) setState(()=> _isLoadingSaved=false); }
  }

  void _setupRealtime() {
    final uid = _supabase.auth.currentUser?.id;
    if (uid==null) return;
    // profile changes
    _profileChannel = _supabase.channel('profile:$uid').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table:'profiles', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column:'id', value: uid), callback: (_)=> _fetchProfile()).subscribe();
    _followChannel = _supabase.channel('follows:$uid').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table:'follows', callback: (_)=> _fetchFollowCounts()).subscribe();
    _notifChannel = _supabase.channel('notifs:$uid').onPostgresChanges(event: PostgresChangeEvent.all, schema:'public', table:'notifications', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column:'recipient_id', value: uid), callback: (_)=> _fetchUnread()).subscribe();
    _msgChannel = _supabase.channel('msgs:$uid').onPostgresChanges(event: PostgresChangeEvent.all, schema:'public', table:'messages', callback: (_)=> _fetchUnread()).subscribe();
    _prodChannel = _supabase.channel('products:$uid').onPostgresChanges(event: PostgresChangeEvent.all, schema:'public', table:'products', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column:'user_id', value: uid), callback: (payload){
      if (payload.eventType==PostgresChangeEvent.delete) {
        final id = payload.oldRecord['id']?.toString();
        if (id!=null && mounted) setState(()=> _myProducts.removeWhere((p)=> p.id==id));
        _fetchPostCount();
      } else {
        _fetchMyProducts(); _fetchPostCount();
      }
    }).subscribe();
    // also watch saved changes
    _supabase.channel('saved:$uid').onPostgresChanges(event: PostgresChangeEvent.all, schema:'public', table:'saved_products', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column:'user_id', value: uid), callback: (_)=> _fetchSavedProducts()).subscribe();
  }

  @override
  void dispose() {
    _tabController.dispose();
    if (_profileChannel!=null) _supabase.removeChannel(_profileChannel!);
    if (_followChannel!=null) _supabase.removeChannel(_followChannel!);
    if (_notifChannel!=null) _supabase.removeChannel(_notifChannel!);
    if (_msgChannel!=null) _supabase.removeChannel(_msgChannel!);
    if (_prodChannel!=null) _supabase.removeChannel(_prodChannel!);
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar() async {
    try {
      final XFile? picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 800);
      if (picked==null) return;
      setState(()=> _isUploadingAvatar = true);
      final url = await _profileService.uploadAvatar(picked);
      if (url!=null) {
        await _profileService.updateProfile(avatarUrl: url);
        await _fetchProfile();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile picture updated'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload failed: $e'), backgroundColor: AppTheme.error));
    } finally {
      if(mounted) setState(()=> _isUploadingAvatar=false);
    }
  }

  Future<void> _deleteProduct(Product p) async {
    final ok = await showDialog<bool>(context: context, builder: (c)=> AlertDialog(title: const Text('Delete post?'), content: const Text('Permanently delete the product and all its media? It will never reappear in Home, Discover, Map, Saved or search.'), actions: [TextButton(onPressed: ()=> Navigator.pop(c,false), child: const Text('Cancel')), TextButton(onPressed: ()=> Navigator.pop(c,true), child: const Text('Delete', style: TextStyle(color: Colors.red))) ]));
    if (ok!=true) return;
    final removed = p;
    // Optimistic: remove immediately — no empty card, no blank space
    setState(()=> _myProducts.removeWhere((e)=> e.id==p.id));
    try {
      // 1. Hard DB delete — owner only (RLS)
      await _supabase.from('products').delete().eq('id', p.id).eq('user_id', _supabase.auth.currentUser!.id);
      final check = await _supabase.from('products').select('id').eq('id', p.id).maybeSingle();
      if (check != null) throw Exception('Delete blocked by policy');
      // 2. Hard storage delete — never reappear
      await StorageCleanup.deleteUrls([removed.imageUrl, removed.videoUrl]);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post deleted permanently')));
      _fetchPostCount();
      // Ensure stale saves/notifications cleaned via DB trigger; local saved list also proactively filtered
      _fetchSavedProducts();
    } catch (e) {
      // Only restore if DB still has the row — if DB delete succeeded, keep removed even if storage failed
      try {
        final exists = await _supabase.from('products').select('id').eq('id', p.id).maybeSingle();
        if (exists != null && mounted) {
          setState(()=> _myProducts.add(removed));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post deleted (media cleanup pending)')));
          _fetchPostCount();
        }
      } catch (_) {
        if (mounted) {
          setState(()=> _myProducts.add(removed));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
        }
      }
    }
  }

  Future<void> _unsave(Product p) async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid==null) return;
    setState(()=> _savedProducts.removeWhere((e)=> e.id==p.id));
    try {
      try { await _supabase.from('saved_products').delete().match({'user_id': uid, 'product_id': p.id}); }
      catch (_) { await _supabase.from('saves').delete().match({'user_id': uid, 'product_id': p.id}); }
      _fetchSavedCount();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Removed from saved')));
    } catch (e) {
      _fetchSavedProducts();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Sign out?', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(onPressed: ()=> Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: ()=> Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _supabase.auth.signOut();
    } catch (e) {
      debugPrint('signOut error: $e');
    }
    if (!mounted) return;
    // Clear session and prevent back navigation to authenticated pages
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_)=> const WelcomeScreen()), (r)=> false);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    final user = _supabase.auth.currentUser;
    if (user==null) {
      return Scaffold(appBar: AppBar(title: const Text('Profile')), body: Center(child: ElevatedButton(onPressed: ()=> Navigator.pushReplacement(context, MaterialPageRoute(builder: (_)=> const WelcomeScreen())), child: const Text('Sign in'))));
    }
    if (_isLoading) {
      return Scaffold(backgroundColor: isDesktop? const Color(0xFFF8F9FA): Colors.white, appBar: AppBar(backgroundColor: Colors.white, title: const Text('mova', style: TextStyle(fontWeight: FontWeight.w900))), body: const Center(child: CircularProgressIndicator(color: AppTheme.primary)));
    }
    if (_error!=null) {
      return Scaffold(appBar: AppBar(title: const Text('Profile')), body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!), const SizedBox(height:12), ElevatedButton(onPressed: _initAll, child: const Text('Retry'))])));
    }

    final displayName = _profile?.displayName?.isNotEmpty==true ? _profile!.displayName! : (user.userMetadata?['full_name']?.toString() ?? user.email?.split('@').first ?? 'Mova User');
    final username = _profile?.username?.isNotEmpty==true ? _profile!.username! : (user.userMetadata?['handle']?.toString() ?? '');
    final bio = _profile?.bio ?? user.userMetadata?['bio']?.toString() ?? '';
    final avatar = _profile?.avatarUrl ?? user.userMetadata?['avatar_url']?.toString();

    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8F9FA) : Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, elevation:0, title: const Text('mova', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: -1.2)), centerTitle:false, actions: [IconButton(icon: const Icon(Icons.settings_outlined, color: Colors.black), onPressed: ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const SettingsScreen()))), const SizedBox(width:8)]),
      body: RefreshIndicator(onRefresh: _initAll, color: AppTheme.primary, child: isDesktop ? _buildDesktop(displayName, username, bio, avatar) : _buildMobile(displayName, username, bio, avatar)),
    );
  }

  Widget _avatar(String? avatarUrl, String displayName, double radius, {bool showEdit = true}) {
    return GestureDetector(
      onTap: showEdit ? _pickAndUploadAvatar : null,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppTheme.primary.withOpacity(0.12), width: 3)),
            child: CircleAvatar(
              radius: radius,
              backgroundColor: Colors.grey.shade100,
              backgroundImage: avatarUrl!=null && avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
              onBackgroundImageError: avatarUrl!=null && avatarUrl.isNotEmpty ? (_,__){} : null,
              child: avatarUrl==null || avatarUrl.isEmpty ? Text(displayName.isNotEmpty? displayName[0].toUpperCase(): '?', style: TextStyle(fontSize: radius*0.6, fontWeight: FontWeight.w900)) : null,
            ),
          ),
          if (_isUploadingAvatar) Positioned.fill(child: Container(decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle), child: const Center(child: SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white))))),
          if (showEdit && !_isUploadingAvatar) Positioned(bottom:0,right:0,child: Container(padding: const EdgeInsets.all(6), decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle), child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size:14))),
        ],
      ),
    );
  }

  Widget _buildMobile(String displayName, String username, String bio, String? avatar) {
    return NestedScrollView(
      headerSliverBuilder: (context, inner) => [
        SliverToBoxAdapter(
          child: Column(
            children: [
              const SizedBox(height: 16),
              _avatar(avatar, displayName, 48),
              const SizedBox(height: 14),
              Text(displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              if (username.isNotEmpty) Text('@$username', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
              if (bio.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(24,8,24,0), child: Text(bio, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700, height:1.4))),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                  decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(16)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    _stat('Posts', _postCount.toString()),
                    _divider(),
                    GestureDetector(onTap: ()=> _showFollowers(true), child: _stat('Followers', _followers.toString())),
                    _divider(),
                    GestureDetector(onTap: ()=> _showFollowers(false), child: _stat('Following', _following.toString())),
                    _divider(),
                    _stat('Saved', _savedCount.toString()),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const EditProfileScreen())).then((v){ if(v==true) _fetchProfile(); }), icon: const Icon(Icons.edit_rounded, size:16), label: const Text('Edit Profile', style: TextStyle(fontWeight: FontWeight.w800)), style: OutlinedButton.styleFrom(foregroundColor: Colors.black87, side: BorderSide(color: Colors.grey.shade300), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
                  const SizedBox(width:12),
                  Expanded(child: ElevatedButton.icon(onPressed: ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const InboxScreen())), icon: Stack(children: [const Icon(Icons.chat_bubble_rounded, size:16), if(_unreadMessages>0) Positioned(right:0, top:0, child: Container(width:8,height:8,decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)))]), label: Text(_unreadMessages>0 ? 'Messages ($_unreadMessages)' : 'Messages', style: const TextStyle(fontWeight: FontWeight.w800, fontSize:13)), style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
                ]),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(children: [
                  Expanded(child: _actionCard(Icons.notifications_rounded, 'Notifications', _unreadNotifs>0 ? '$_unreadNotifs unread' : 'No new', _unreadNotifs>0, ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const NotificationsScreen())).then((_)=> _fetchUnread()))),
                  const SizedBox(width:12),
                  Expanded(child: _actionCard(Icons.help_rounded, 'Help Center', 'FAQs & report', false, ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const HelpCenterScreen())))),
                ]),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: InkWell(
                  onTap: _signOut,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(color: AppTheme.error.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.error.withValues(alpha: 0.15))),
                    child: Row(children: [
                      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppTheme.error, shape: BoxShape.circle), child: const Icon(Icons.logout_rounded, size: 14, color: Colors.white)),
                      const SizedBox(width: 12),
                      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.error, fontSize: 14)), Text('Sign out of your account', style: TextStyle(color: AppTheme.error, fontSize: 11))])),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.error),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
        SliverPersistentHeader(pinned: true, delegate: _TabDelegate(child: Container(color: Colors.white, child: TabBar(controller: _tabController, labelColor: AppTheme.primary, unselectedLabelColor: Colors.grey, indicatorColor: AppTheme.primary, indicatorWeight:3, labelStyle: const TextStyle(fontWeight: FontWeight.w800), tabs: [Tab(text: 'My Posts ($_postCount)'), Tab(text: 'Saved ($_savedCount)')])))),
      ],
      body: TabBarView(controller: _tabController, children: [
        _postsTab(),
        _savedTab(),
      ]),
    );
  }

  Widget _buildDesktop(String displayName, String username, String bio, String? avatar) {
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 360, child: Column(children: [
                Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0,4))]), child: Column(children: [
                  _avatar(avatar, displayName, 56),
                  const SizedBox(height:12),
                  Text(displayName, style: const TextStyle(fontSize:22, fontWeight: FontWeight.w900)),
                  if (username.isNotEmpty) Text('@$username', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
                  if (bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top:8), child: Text(bio, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700, height:1.4))),
                  const SizedBox(height:16),
                  Container(padding: const EdgeInsets.symmetric(vertical:12, horizontal:8), decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [_stat('Posts', _postCount.toString()), _divider(), GestureDetector(onTap: ()=> _showFollowers(true), child: _stat('Followers', _followers.toString())), _divider(), GestureDetector(onTap: ()=> _showFollowers(false), child: _stat('Following', _following.toString()))])),
                  const SizedBox(height:16),
                  SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const EditProfileScreen())).then((v){ if(v==true) _fetchProfile(); }), icon: const Icon(Icons.edit_rounded, size:16), label: const Text('Edit Profile', style: TextStyle(fontWeight: FontWeight.w800)), style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
                  const SizedBox(height:8),
                  SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const InboxScreen())), icon: const Icon(Icons.chat_bubble_rounded, size:16), label: Text(_unreadMessages>0 ? 'Messages ($_unreadMessages)' : 'Messages'), style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
                ])),
                const SizedBox(height:16),
                Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)), child: Column(children: [
                  _menuRow(Icons.notifications_rounded, 'Notifications', _unreadNotifs>0 ? '$_unreadNotifs unread' : 'All caught up', _unreadNotifs>0, ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const NotificationsScreen())).then((_)=> _fetchUnread())),
                  const Divider(height:16),
                  _menuRow(Icons.help_rounded, 'Help Center', 'FAQs & report', false, ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const HelpCenterScreen()))),
                  const Divider(height:16),
                  _menuRow(Icons.settings_outlined, 'Settings', 'App preferences', false, ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const SettingsScreen()))),
                  const Divider(height:16),
                  _menuRow(Icons.logout_rounded, 'Log out', 'Sign out of mova', false, _signOut, color: AppTheme.error),
                ])),
              ])),
              const SizedBox(width:24),
              Expanded(child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)), child: Column(children: [
                TabBar(controller: _tabController, labelColor: AppTheme.primary, unselectedLabelColor: Colors.grey, indicatorColor: AppTheme.primary, labelStyle: const TextStyle(fontWeight: FontWeight.w800), tabs: [Tab(text: 'My Posts ($_postCount)'), Tab(text: 'Saved ($_savedCount)')]),
                SizedBox(height: 600, child: TabBarView(controller: _tabController, children: [_postsTab(), _savedTab()])),
              ]))),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value) => Column(children: [Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)), const SizedBox(height:2), Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize:11, fontWeight: FontWeight.w700))]);
  Widget _divider() => Container(width:1, height:24, color: Colors.grey.shade200);
  Widget _actionCard(IconData icon, String title, String subtitle, bool hasBadge, VoidCallback onTap) => InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(border: Border.all(color: hasBadge? AppTheme.primary.withOpacity(0.3): Colors.grey.shade200), borderRadius: BorderRadius.circular(12), color: hasBadge? AppTheme.primary.withOpacity(0.06): Colors.white), child: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: hasBadge? AppTheme.primary: Colors.grey.shade100, shape: BoxShape.circle), child: Icon(icon, size:16, color: hasBadge? Colors.white: Colors.black87)), const SizedBox(width:10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize:13)), Text(subtitle, style: TextStyle(color: hasBadge? AppTheme.primary: Colors.grey.shade600, fontSize:11, fontWeight: FontWeight.w600))])), if(hasBadge) Container(width:8,height:8,decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle)),])));

  Widget _menuRow(IconData icon, String title, String subtitle, bool hasBadge, VoidCallback onTap, {Color? color}) => InkWell(onTap: onTap, child: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: (color?? Colors.black87).withOpacity(0.08), shape: BoxShape.circle), child: Icon(icon, size:16, color: color?? Colors.black87)), const SizedBox(width:12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color?? Colors.black87)), Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize:11))])), if(hasBadge) Container(width:8,height:8,decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle)), const Icon(Icons.chevron_right_rounded, size:18, color: Colors.grey)]));

  void _showFollowers(bool followers) {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;
    final name = _profile?.displayName ?? _profile?.username ?? 'User';
    Navigator.push(context, MaterialPageRoute(builder: (_) => FollowListScreen(userId: uid, displayName: name, showFollowers: followers)));
  }

  void _showFollowersForUser(String userId, String displayName, bool followers) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => FollowListScreen(userId: userId, displayName: displayName, showFollowers: followers)));
  }

  Widget _mediaThumb(Product p) {
    if (p.isVideo) {
      return Stack(fit: StackFit.expand, children: [
        FeedVideoPlayer(videoUrl: p.videoUrl!, play: false, showControls: false),
        Center(child: Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Colors.black45, shape: BoxShape.circle), child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20))),
        Positioned(top:6, left:6, child: Container(padding: const EdgeInsets.symmetric(horizontal:6, vertical:2), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)), child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.videocam_rounded, color: Colors.white, size:10), SizedBox(width:2), Text('VIDEO', style: TextStyle(color: Colors.white, fontSize:9, fontWeight: FontWeight.w800))]))),
      ]);
    }
    return Image.network(p.imageUrl, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_,__,___)=> Container(color: Colors.grey.shade100, child: const Icon(Icons.broken_image_outlined)));
  }

  Widget _postsTab() {
    if (_isLoadingPosts) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    if (_myProducts.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.inventory_2_outlined, size:56, color: Colors.grey.shade300), const SizedBox(height:12), const Text('No posts yet', style: TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height:6), const Text('Your products will appear here and on Home/Discover/Map', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)), const SizedBox(height:16), OutlinedButton(onPressed: _fetchMyProducts, child: const Text('Refresh'))]))); 
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: Responsive.isDesktop(context)?3:2, crossAxisSpacing:12, mainAxisSpacing:12, childAspectRatio: 0.72),
      itemCount: _myProducts.length,
      itemBuilder: (c,i){
        final p = _myProducts[i];
        return Stack(
          children: [
            GestureDetector(
              onTap: ()=> Navigator.push(c, MaterialPageRoute(builder: (_)=> ProductDetailScreen(product: p))),
              child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade100)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(12)), child: _mediaThumb(p))),
                Padding(padding: const EdgeInsets.all(8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, maxLines:1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize:13)), Text('TSh ${p.price.toInt()}', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize:13))])),
              ])),
            ),
            Positioned(top:6, right:6, child: PopupMenuButton<String>(onSelected: (v){ if(v=='delete') _deleteProduct(p); }, itemBuilder: (_)=> [const PopupMenuItem(value:'delete', child: Text('Delete', style: TextStyle(color: Colors.red)))], child: Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle), child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size:16)))),
          ],
        );
      },
    );
  }

  Widget _savedTab() {
    if (_isLoadingSaved) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    if (_savedProducts.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.bookmark_border_rounded, size:56, color: Colors.grey.shade300), const SizedBox(height:12), const Text('No saved items', style: TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height:6), const Text('Products you save will appear here', style: TextStyle(color: Colors.grey)), const SizedBox(height:16), ElevatedButton(onPressed: ()=> Navigator.push(context, MaterialPageRoute(builder: (_)=> const SavedScreen())), child: const Text('View Saved'))])));
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: Responsive.isDesktop(context)?3:2, crossAxisSpacing:12, mainAxisSpacing:12, childAspectRatio: 0.72),
      itemCount: _savedProducts.length,
      itemBuilder: (c,i){
        final p = _savedProducts[i];
        return Stack(
          children: [
            GestureDetector(
              onTap: ()=> Navigator.push(c, MaterialPageRoute(builder: (_)=> ProductDetailScreen(product: p))),
              child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade100)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(12)), child: _mediaThumb(p))),
                Padding(padding: const EdgeInsets.all(8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, maxLines:1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize:13)), Text('TSh ${p.price.toInt()}', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize:13))])),
              ])),
            ),
            Positioned(top:6, right:6, child: InkWell(onTap: ()=> _unsave(p), child: Container(padding: const EdgeInsets.all(6), decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle), child: const Icon(Icons.bookmark_rounded, color: Colors.white, size:16)))),
          ],
        );
      },
    );
  }
}

class _TabDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  _TabDelegate({required this.child});
  @override double get minExtent => 48;
  @override double get maxExtent => 48;
  @override Widget build(BuildContext c, double o, bool overlaps) => SizedBox.expand(child: child);
  @override bool shouldRebuild(covariant SliverPersistentHeaderDelegate old) => false;
}
