import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../services/support_service.dart';

class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key});
  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  final _support = SupportService();
  final _categories = ['Account & Profile','Posting Products','Messages','Following','Saved Items','Location/Map','Reporting a problem','Other'];
  String _selectedCategory = 'Account & Profile';
  final _messageCtrl = TextEditingController();
  bool _isSubmitting = false;
  String? _success;

  final Map<String, List<Map<String,String>>> _faqs = {
    'Account & Profile': [
      {'q':'How do I edit my profile?','a':'Go to Profile > Edit Profile. Change your display name, username, bio and avatar. Avatar uploads to Supabase Storage and persists across devices.'},
      {'q':'My avatar not updating?','a':'Ensure you granted photo permissions. The image is uploaded to the avatars bucket and saved to your profile. Try logging out/in.'},
    ],
    'Posting Products': [
      {'q':'How do I post a product?','a':'Tap Create, select business/location, add photos, fill details and post. It appears on Home, Discover and Map.'},
      {'q':'How do I delete a product?','a':'Profile > My Products > tap ••• > Delete. This permanently deletes the product and its image from storage and removes it everywhere.'},
    ],
    'Messages': [
      {'q':'Where is my chat history?','a':'Profile > Messages shows all conversations grouped by participant, with last message, time and unread count. Open a conversation to see full history.'},
      {'q':'Real-time?','a':'Yes, via Supabase Realtime. New messages appear without refresh.'},
    ],
    'Following': [
      {'q':'How does following work?','a':'Visit a business profile and Follow. Follower/following counts update live. A notification is sent to the followed user.'},
      {'q':'Can I follow myself?','a':'No. Duplicate follows are blocked by a unique constraint.'},
    ],
    'Saved Items': [
      {'q':'Saved items not showing?','a':'Saved items are tied to your account. If the product was deleted, the stale save is auto-removed.'},
      {'q':'How to unsave?','a':'Tap the bookmark again on product/detail or Saved Items. UI and DB update immediately.'},
    ],
    'Location/Map': [
      {'q':'Map not showing businesses?','a':'Only products with latitude/longitude appear on Map. Ensure business location has coordinates.'},
    ],
    'Reporting a problem': [
      {'q':'How to report a problem?','a':'Use the form below. Choose category, describe issue (min 10 chars) and submit. It is saved to support_requests with your user ID.'},
    ],
    'Other': [
      {'q':'Contact support?','a':'Use Report a Problem below. We review support_requests in Supabase.'},
    ],
  };

  Future<void> _submit() async {
    final msg = _messageCtrl.text.trim();
    if (msg.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide at least 10 characters')));
      return;
    }
    setState(() { _isSubmitting = true; _success = null; });
    try {
      await _support.submitReport(category: _selectedCategory, message: msg);
      setState(() { _success = 'Report submitted successfully. We will review it shortly.'; _messageCtrl.clear(); });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted'), backgroundColor: Colors.green));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e'), backgroundColor: AppTheme.error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() { _messageCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, elevation: 0, leading: IconButton(icon: const Icon(Icons.arrow_back_rounded, color: Colors.black), onPressed: ()=>Navigator.pop(context)), title: const Text('Help Center', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.black))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text('Frequently Asked Questions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          // Category chips
          Wrap(spacing: 8, runSpacing: 8, children: _categories.map((c) => ChoiceChip(label: Text(c, style: const TextStyle(fontSize: 12)), selected: _selectedCategory==c, onSelected: (_)=> setState(()=>_selectedCategory=c))).toList()),
          const SizedBox(height: 16),
          ...(_faqs[_selectedCategory] ?? []).map((qa) => Card(margin: const EdgeInsets.only(bottom: 12), elevation: 0, color: const Color(0xFFF8F9FA), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), child: ExpansionTile(title: Text(qa['q']!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)), children: [Padding(padding: const EdgeInsets.fromLTRB(16,0,16,12), child: Text(qa['a']!, style: TextStyle(color: Colors.grey.shade700, height: 1.4)))],))),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),
          const Text('Report a Problem', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text('Include category and details. Your user ID is automatically attached.', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(value: _selectedCategory, decoration: InputDecoration(labelText: 'Category', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), items: _categories.map((c)=> DropdownMenuItem(value:c, child: Text(c))).toList(), onChanged: (v)=> setState(()=> _selectedCategory=v ?? _selectedCategory)),
          const SizedBox(height: 12),
          TextField(controller: _messageCtrl, maxLines: 5, maxLength: 1000, decoration: InputDecoration(hintText: 'Describe the problem in detail (min 10 characters)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true, fillColor: const Color(0xFFF8F9FA))),
          if (_success != null) Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade200)), child: Row(children: [const Icon(Icons.check_circle, color: Colors.green, size: 20), const SizedBox(width: 8), Expanded(child: Text(_success!, style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.w600)))],)),
          SizedBox(width: double.infinity, height: 48, child: ElevatedButton(onPressed: _isSubmitting? null: _submit, style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: _isSubmitting? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2,color: Colors.white)): const Text('Submit Report', style: TextStyle(fontWeight: FontWeight.w800)))),
        ],
      ),
    );
  }
}
