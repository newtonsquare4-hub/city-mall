import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../services/notification_service.dart';
import '../messages/chat_screen.dart';
import 'business_profile_screen.dart';
import '../../models/business.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _service = NotificationService();
  List<AppNotification> _items = [];
  bool _loading = true;
  RealtimeChannel? _channel;

  @override
  void initState() { super.initState(); _load(); _subscribe(); }

  @override
  void dispose() { if(_channel!=null) Supabase.instance.client.removeChannel(_channel!); super.dispose(); }

  Future<void> _load() async {
    final list = await _service.fetchNotifications(limit: 50);
    if(mounted) setState(() { _items = list; _loading = false; });
  }

  void _subscribe() {
    _channel = _service.subscribe(() { _load(); });
  }

  Future<void> _open(AppNotification n) async {
    await _service.markAsRead(n.id);
    setState(() { _items = _items.map((e)=> e.id==n.id ? AppNotification(id:e.id, recipientId:e.recipientId, actorId:e.actorId, type:e.type, referenceId:e.referenceId, title:e.title, body:e.body, read:true, createdAt:e.createdAt, actorProfile:e.actorProfile): e).toList(); });
    if (n.type=='message' && n.referenceId!=null) {
      // referenceId is message id, need to find conversation? For simplicity go to inbox
      // Try to open conversation via actor
      if(mounted) Navigator.push(context, MaterialPageRoute(builder: (_)=> ChatScreen(otherParticipantName: n.actorProfile?['display_name'] ?? n.actorProfile?['username'] ?? 'User', otherParticipantId: n.actorId)));
    } else if (n.type=='follow') {
      // Go to actor profile
      try {
        final biz = await Supabase.instance.client.from('businesses').select().eq('user_id', n.actorId).maybeSingle();
        if(biz!=null && mounted) {
          Navigator.push(context, MaterialPageRoute(builder: (_)=> BusinessProfileScreen(business: Business.fromMap(biz))));
        } else {
          // fallback to profile via actor id - show snackbar
          if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n.message ?? 'Follow notification')));
        }
      } catch (_) {}
    } else {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n.message ?? 'Notification')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, elevation:0, leading: IconButton(icon: const Icon(Icons.arrow_back_rounded, color: Colors.black), onPressed: ()=>Navigator.pop(context)), title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.black)), actions: [TextButton(onPressed: () async { await _service.markAllRead(); _load(); }, child: const Text('Mark all read'))]),
      body: RefreshIndicator(onRefresh: _load, color: AppTheme.primary, child: _loading ? const Center(child: CircularProgressIndicator(color: AppTheme.primary)) : _items.isEmpty ? _empty() : ListView.separated(physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()), itemCount: _items.length, separatorBuilder: (_,__)=> const Divider(height:1, color: Color(0xFFF1F3F5)), itemBuilder: (_,i)=> _tile(_items[i]))),
    );
  }

  Widget _tile(AppNotification n) {
    final actorName = n.actorProfile?['display_name'] ?? n.actorProfile?['username'] ?? 'Someone';
    final avatar = n.actorProfile?['avatar_url']?.toString();
    IconData icon;
    Color col;
    switch(n.type){ case 'follow': icon=Icons.person_add_rounded; col=Colors.blue; break; case 'message': icon=Icons.chat_bubble_rounded; col=AppTheme.primary; break; case 'like': icon=Icons.favorite_rounded; col=Colors.red; break; case 'comment': icon=Icons.chat_rounded; col=Colors.orange; break; default: icon=Icons.notifications_rounded; col=Colors.grey; }
    return ListTile(
      leading: Stack(children: [
        CircleAvatar(radius: 24, backgroundColor: Colors.grey.shade100, backgroundImage: avatar!=null && avatar.isNotEmpty ? NetworkImage(avatar): null, child: avatar==null||avatar.isEmpty ? Text(actorName.isNotEmpty? actorName[0].toUpperCase(): '?', style: const TextStyle(fontWeight: FontWeight.bold)) : null),
        Positioned(bottom:0,right:0,child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: col, shape: BoxShape.circle, border: Border.all(color: Colors.white, width:2)), child: Icon(icon, size:10, color: Colors.white))),
      ]),
      title: Text(n.message ?? (n.type=='follow' ? '$actorName followed you' : '$actorName sent you a message'), style: TextStyle(fontWeight: n.read? FontWeight.w500: FontWeight.w800, fontSize:14)),
      subtitle: Text(_timeAgo(n.createdAt), style: TextStyle(color: Colors.grey.shade600, fontSize:12)),
      trailing: n.read ? null : Container(width:10,height:10,decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle)),
      onTap: ()=> _open(n),
    );
  }

  String _timeAgo(DateTime d){ final diff=DateTime.now().difference(d); if(diff.inMinutes<1) return 'just now'; if(diff.inMinutes<60) return '${diff.inMinutes}m ago'; if(diff.inHours<24) return '${diff.inHours}h ago'; if(diff.inDays<7) return '${diff.inDays}d ago'; return '${d.day}/${d.month}/${d.year}'; }

  Widget _empty()=> Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: const Color(0xFFF8F9FA), shape: BoxShape.circle), child: Icon(Icons.notifications_none_rounded, size:56, color: Colors.grey.shade300)), const SizedBox(height:16), const Text('No notifications yet', style: TextStyle(fontSize:18, fontWeight: FontWeight.w900)), const SizedBox(height:8), const Text('Follows and messages will appear here in real time.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),],),));
}
