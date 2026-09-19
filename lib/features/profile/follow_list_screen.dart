import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../services/follow_service.dart';
import '../../services/profile_service.dart';
import '../profile/business_profile_screen.dart';
import '../../models/business.dart';

class FollowListScreen extends StatefulWidget {
  final String userId;
  final String displayName;
  final bool showFollowers; // true = followers, false = following
  const FollowListScreen({super.key, required this.userId, required this.displayName, required this.showFollowers});

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  final _supabase = Supabase.instance.client;
  final _followService = FollowService();
  final _profileService = ProfileService();

  bool _isLoading = true;
  List<Profile> _profiles = [];
  Map<String, bool> _followingState = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final ids = widget.showFollowers
          ? await _followService.followerIds(widget.userId)
          : await _followService.followingIds(widget.userId);
      if (ids.isEmpty) {
        if (mounted) setState(() { _profiles = []; _isLoading = false; });
        return;
      }
      // Fetch real profiles
      final res = await _supabase.from('profiles').select().inFilter('id', ids);
      final profiles = (res as List).map((e) => Profile.fromMap(e)).toList();
      // Preserve order of ids, include fallback for users without profile row
      final map = {for (var p in profiles) p.id: p};
      final ordered = <Profile>[];
      for (var id in ids) {
        if (map.containsKey(id)) {
          ordered.add(map[id]!);
        } else {
          // Fallback to auth metadata via businesses or minimal profile
          ordered.add(Profile(id: id, displayName: 'Mova User', username: null, avatarUrl: null));
        }
      }
      // Fetch current user's following state for each profile (to show Follow/Following)
      final me = _supabase.auth.currentUser?.id;
      if (me != null && me != widget.userId) {
        // Check which of these profiles current user follows (for button state if viewing others?)
        // Not needed for this screen's list, but we can populate
      }
      if (mounted) setState(() { _profiles = ordered; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Future<void> _openProfile(Profile p) async {
    try {
      final bizRes = await _supabase.from('businesses').select().eq('user_id', p.id).maybeSingle();
      if (bizRes != null && mounted) {
        final biz = Business.fromMap(bizRes);
        Navigator.push(context, MaterialPageRoute(builder: (_) => BusinessProfileScreen(business: biz)));
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => _UserProfileView(profile: p)));
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8F9FA) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: ()=> Navigator.pop(context)),
        title: Text(widget.showFollowers ? 'Followers' : 'Following', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppTheme.primary,
        child: isDesktop
            ? Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: _buildContent(isDesktop)))
            : _buildContent(isDesktop),
      ),
    );
  }

  Widget _buildContent(bool isDesktop) {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    if (_error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!), const SizedBox(height: 12), ElevatedButton(onPressed: _load, child: const Text('Retry'))]));
    if (_profiles.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(widget.showFollowers ? Icons.people_outline_rounded : Icons.person_add_outlined, size: 56, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(widget.showFollowers ? 'No followers yet' : 'Not following anyone', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(widget.showFollowers ? '${widget.displayName} has no followers yet.' : 'Following list is empty.', style: const TextStyle(color: Colors.grey), textAlign: TextAlign.center),
          ]),
        ),
      );
    }
    return Container(
      decoration: isDesktop ? BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade100)) : null,
      margin: isDesktop ? const EdgeInsets.all(24) : EdgeInsets.zero,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _profiles.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade100),
        itemBuilder: (context, i) {
          final p = _profiles[i];
          final name = p.displayName?.isNotEmpty == true ? p.displayName! : (p.username ?? 'Mova User');
          final handle = p.username != null ? '@${p.username}' : p.id.substring(0, 8);
          return ListTile(
            leading: CircleAvatar(
              radius: 22,
              backgroundColor: Colors.grey.shade100,
              backgroundImage: p.avatarUrl != null && p.avatarUrl!.isNotEmpty ? NetworkImage(p.avatarUrl!) : null,
              child: p.avatarUrl == null || p.avatarUrl!.isEmpty ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: const TextStyle(fontWeight: FontWeight.w800)) : null,
            ),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text(handle, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey, size: 18),
            onTap: () => _openProfile(p),
          );
        },
      ),
    );
  }
}

class _UserProfileView extends StatefulWidget {
  final Profile profile;
  const _UserProfileView({required this.profile});
  @override
  State<_UserProfileView> createState() => _UserProfileViewState();
}

class _UserProfileViewState extends State<_UserProfileView> {
  final _followService = FollowService();
  final _supabase = Supabase.instance.client;
  bool _isFollowing = false;
  bool _loading = true;
  int _followers = 0;
  int _following = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.profile.id;
    try {
      final isF = await _followService.isFollowing(id);
      final f1 = await _followService.followersCount(id);
      final f2 = await _followService.followingCount(id);
      if (mounted) setState(() { _isFollowing = isF; _followers = f1; _following = f2; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    final me = _supabase.auth.currentUser?.id;
    if (me == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in'))); return; }
    if (me == widget.profile.id) return;
    final was = _isFollowing;
    setState(() { _isFollowing = !was; _followers += !was ? 1 : -1; });
    try {
      final now = await _followService.toggleFollow(widget.profile.id);
      if (mounted && now != !was) setState(() { _isFollowing = now; _followers += now ? 1 : -1; if (!was && !now) _followers--; });
    } catch (e) {
      if (mounted) setState(() { _isFollowing = was; _followers += was ? 1 : -1; });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final me = _supabase.auth.currentUser?.id;
    final isSelf = me == p.id;
    final name = p.displayName?.isNotEmpty == true ? p.displayName! : (p.username ?? 'Mova User');
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, elevation: 0, leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: ()=> Navigator.pop(context)), title: Text(name, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900))),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                CircleAvatar(radius: 48, backgroundColor: Colors.grey.shade100, backgroundImage: p.avatarUrl != null && p.avatarUrl!.isNotEmpty ? NetworkImage(p.avatarUrl!) : null, child: p.avatarUrl == null || p.avatarUrl!.isEmpty ? Text(name[0].toUpperCase(), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900)) : null),
                const SizedBox(height: 16),
                Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                if (p.username != null) Text('@${p.username}', style: TextStyle(color: Colors.grey.shade600)),
                if (p.bio != null && p.bio!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(p.bio!, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade800))),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('$_followers', style: const TextStyle(fontWeight: FontWeight.w900)), const Text(' Followers  •  '), Text('$_following', style: const TextStyle(fontWeight: FontWeight.w900)), const Text(' Following')]),
                const SizedBox(height: 20),
                if (!isSelf)
                  SizedBox(width: double.infinity, height: 48, child: ElevatedButton.icon(onPressed: _toggle, icon: Icon(_isFollowing ? Icons.check_rounded : Icons.person_add_rounded, size: 18), label: Text(_isFollowing ? 'Following' : 'Follow', style: const TextStyle(fontWeight: FontWeight.w800)), style: ElevatedButton.styleFrom(backgroundColor: _isFollowing ? const Color(0xFFF1F3F5) : AppTheme.primary, foregroundColor: _isFollowing ? Colors.black87 : Colors.white, side: _isFollowing ? BorderSide(color: Colors.grey.shade300) : BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))))),
              ]),
            ),
    );
  }
}
