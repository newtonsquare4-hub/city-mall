import 'package:supabase_flutter/supabase_flutter.dart';

class StorageCleanup {
  /// Hard delete any Supabase Storage object referenced by a public URL.
  /// Never throws – logs and continues. Works for media, avatars, products, etc.
  static Future<void> deleteByPublicUrl(String url) async {
    if (url.isEmpty) return;
    // Only handle Supabase Storage URLs
    if (!url.contains('/storage/v1/object/public/')) return;
    try {
      final supabase = Supabase.instance.client;
      // Extract bucket and path after /storage/v1/object/public/
      final marker = '/storage/v1/object/public/';
      final idx = url.indexOf(marker);
      if (idx == -1) return;
      final after = url.substring(idx + marker.length); // e.g. media/products/abc.jpg?t=123
      // Strip query params
      final clean = after.split('?').first;
      final slash = clean.indexOf('/');
      if (slash == -1) return;
      final bucket = clean.substring(0, slash);
      final path = clean.substring(slash + 1);
      if (path.isEmpty) return;
      // Attempt remove from detected bucket
      try {
        await supabase.storage.from(bucket).remove([path]);
      } catch (_) {
        // Fallback: try known buckets with same path if bucket detection failed
        for (final b in ['media', 'avatars', 'products']) {
          if (b == bucket) continue;
          try {
            await supabase.storage.from(b).remove([path]);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  static Future<void> deleteUrls(List<String?> urls) async {
    for (final u in urls) {
      if (u != null && u.isNotEmpty) await deleteByPublicUrl(u);
    }
  }
}
