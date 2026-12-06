import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/report.dart';
import '../models/product.dart';
import '../models/story.dart';

class AdminService {
  final _supabase = Supabase.instance.client;

  /// Verifies whether the authenticated user has Admin or Moderator privileges
  Future<bool> checkIsAdmin() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return false;

    try {
      final res = await _supabase.rpc('is_admin', params: {'check_user_id': uid});
      if (res is bool) return res;
      final resList = await _supabase.from('user_roles').select().eq('user_id', uid);
      final roles = (resList as List).map((r) => r['role']?.toString().toLowerCase()).toList();
      return roles.contains('admin') || roles.contains('moderator') || roles.contains('super_admin');
    } catch (e) {
      debugPrint('Admin check error: $e');
      return false;
    }
  }

  /// 1. OVERVIEW STATISTICS
  Future<Map<String, dynamic>> fetchOverviewStats() async {
    try {
      final usersRes = await _supabase.from('profiles').select('*', const FetchOptions(count: CountOption.exact, head: true));
      final suspendedRes = await _supabase.from('profiles').select('*', const FetchOptions(count: CountOption.exact, head: true)).eq('status', 'suspended');
      final bizRes = await _supabase.from('businesses').select('*', const FetchOptions(count: CountOption.exact, head: true));
      final pendingVerifRes = await _supabase.from('businesses').select('*', const FetchOptions(count: CountOption.exact, head: true)).eq('verification_status', 'pending');
      final prodsRes = await _supabase.from('products').select('*', const FetchOptions(count: CountOption.exact, head: true));
      final storiesRes = await _supabase.from('stories').select('*', const FetchOptions(count: CountOption.exact, head: true)).gt('expires_at', DateTime.now().toIso8601String());
      final reportsRes = await _supabase.from('reports').select('*', const FetchOptions(count: CountOption.exact, head: true));
      final pendingReportsRes = await _supabase.from('reports').select('*', const FetchOptions(count: CountOption.exact, head: true)).eq('status', 'pending');
      final auditRes = await _supabase.from('admin_audit_logs').select('*', const FetchOptions(count: CountOption.exact, head: true));

      // AI Usage
      double totalAiCost = 0.0;
      int totalAiCalls = 0;
      try {
        final aiLogs = await _supabase.from('ai_usage_logs').select('estimated_cost_usd');
        final list = aiLogs as List;
        totalAiCalls = list.length;
        totalAiCost = list.fold<double>(0.0, (sum, item) => sum + ((item['estimated_cost_usd'] as num?)?.toDouble() ?? 0.0));
      } catch (_) {}

      return {
        'total_users': usersRes.count ?? 0,
        'suspended_users': suspendedRes.count ?? 0,
        'total_businesses': bizRes.count ?? 0,
        'pending_verifications': pendingVerifRes.count ?? 0,
        'total_products': prodsRes.count ?? 0,
        'active_stories': storiesRes.count ?? 0,
        'total_reports': reportsRes.count ?? 0,
        'pending_reports': pendingReportsRes.count ?? 0,
        'audit_logs_count': auditRes.count ?? 0,
        'total_ai_calls': totalAiCalls,
        'total_ai_cost_usd': totalAiCost,
      };
    } catch (e) {
      debugPrint('fetchOverviewStats error: $e');
      return {
        'total_users': 0,
        'suspended_users': 0,
        'total_businesses': 0,
        'pending_verifications': 0,
        'total_products': 0,
        'active_stories': 0,
        'total_reports': 0,
        'pending_reports': 0,
        'audit_logs_count': 0,
        'total_ai_calls': 0,
        'total_ai_cost_usd': 0.0,
      };
    }
  }

  /// 2. USER MANAGEMENT
  Future<List<Map<String, dynamic>>> fetchUsers({String? search, String? statusFilter, int page = 0}) async {
    try {
      var query = _supabase.from('profiles').select();
      if (statusFilter != null && statusFilter != 'all') {
        query = query.eq('status', statusFilter);
      }
      if (search != null && search.trim().isNotEmpty) {
        final term = search.trim();
        query = query.or('display_name.ilike.%$term%,username.ilike.%$term%,full_name.ilike.%$term%');
      }

      final res = await query.order('created_at', ascending: false).range(page * 15, (page + 1) * 15 - 1);
      return List<Map<String, dynamic>>.from(res as List);
    } catch (e) {
      debugPrint('fetchUsers error: $e');
      return [];
    }
  }

  Future<bool> suspendUser(String userId, String reason) async {
    final adminId = _supabase.auth.currentUser?.id;
    if (adminId == null) return false;

    try {
      try {
        await _supabase.rpc('admin_suspend_user', params: {
          'target_user_id': userId,
          'p_reason': reason,
        });
      } catch (_) {
        await _supabase.from('profiles').update({
          'status': 'suspended',
          'suspension_reason': reason,
          'suspended_at': DateTime.now().toIso8601String(),
        }).eq('id', userId);

        await logAuditAction(
          actionType: 'suspend_user',
          targetType: 'user',
          targetId: userId,
          reason: reason,
        );
      }
      return true;
    } catch (e) {
      debugPrint('suspendUser error: $e');
      return false;
    }
  }

  Future<bool> restoreUser(String userId, String reason) async {
    final adminId = _supabase.auth.currentUser?.id;
    if (adminId == null) return false;

    try {
      try {
        await _supabase.rpc('admin_restore_user', params: {
          'target_user_id': userId,
          'p_reason': reason,
        });
      } catch (_) {
        await _supabase.from('profiles').update({
          'status': 'active',
          'suspension_reason': null,
          'suspended_at': null,
        }).eq('id', userId);

        await logAuditAction(
          actionType: 'restore_user',
          targetType: 'user',
          targetId: userId,
          reason: reason,
        );
      }
      return true;
    } catch (e) {
      debugPrint('restoreUser error: $e');
      return false;
    }
  }

  /// 3. BUSINESS MANAGEMENT
  Future<List<Map<String, dynamic>>> fetchBusinesses({String? search, String? verificationFilter, int page = 0}) async {
    try {
      var query = _supabase.from('businesses').select('*, products(id)');
      if (verificationFilter != null && verificationFilter != 'all') {
        query = query.eq('verification_status', verificationFilter);
      }
      if (search != null && search.trim().isNotEmpty) {
        final term = search.trim();
        query = query.or('name.ilike.%$term%,category.ilike.%$term%,location.ilike.%$term%');
      }

      final res = await query.order('created_at', ascending: false).range(page * 15, (page + 1) * 15 - 1);
      final list = List<Map<String, dynamic>>.from(res as List);
      for (final item in list) {
        if (item['products'] is List) {
          item['product_count'] = (item['products'] as List).length;
        } else {
          item['product_count'] = 0;
        }
      }
      return list;
    } catch (e) {
      debugPrint('fetchBusinesses error: $e');
      return [];
    }
  }

  Future<bool> updateBusinessVerification(String businessId, String status, String reason) async {
    try {
      try {
        await _supabase.rpc('admin_verify_business', params: {
          'target_business_id': businessId,
          'p_status': status,
          'p_reason': reason,
        });
      } catch (_) {
        await _supabase.from('businesses').update({
          'verification_status': status,
          'is_verified': status == 'verified',
        }).eq('id', businessId);

        await logAuditAction(
          actionType: 'verify_business',
          targetType: 'business',
          targetId: businessId,
          reason: '$status: $reason',
        );
      }
      return true;
    } catch (e) {
      debugPrint('updateBusinessVerification error: $e');
      return false;
    }
  }

  /// 4. REPORTS & CONTENT MODERATION
  Future<List<ReportModel>> fetchReports({String? statusFilter, String? categoryFilter, int page = 0}) async {
    try {
      var query = _supabase.from('reports').select();
      if (statusFilter != null && statusFilter != 'all') {
        query = query.eq('status', statusFilter);
      }
      if (categoryFilter != null && categoryFilter != 'all') {
        query = query.eq('reason', categoryFilter);
      }

      final res = await query.order('created_at', ascending: false).range(page * 15, (page + 1) * 15 - 1);
      return (res as List).map((r) => ReportModel.fromMap(r)).toList();
    } catch (e) {
      debugPrint('fetchReports error: $e');
      return [];
    }
  }

  Future<bool> resolveReport({
    required ReportModel report,
    required String actionTaken, // 'dismiss', 'remove_content', 'suspend_account'
    required String newStatus, // 'resolved', 'dismissed'
    required String notes,
  }) async {
    final adminId = _supabase.auth.currentUser?.id;
    if (adminId == null) return false;

    try {
      if (actionTaken == 'remove_content') {
        if (report.targetType == 'product') {
          await _supabase.from('products').update({'is_removed': true, 'removal_reason': notes}).eq('id', report.targetId);
        } else if (report.targetType == 'story') {
          await _supabase.from('stories').update({'is_removed': true, 'removal_reason': notes}).eq('id', report.targetId);
        } else if (report.targetType == 'comment') {
          await _supabase.from('comments').delete().eq('id', report.targetId);
        }
      } else if (actionTaken == 'suspend_account') {
        await suspendUser(report.targetId, notes);
      }

      await _supabase.from('reports').update({
        'status': newStatus,
        'moderation_decision': actionTaken,
        'resolution_notes': notes,
        'assigned_admin_id': adminId,
        'resolved_at': DateTime.now().toIso8601String(),
      }).eq('id', report.id);

      await logAuditAction(
        actionType: 'resolve_report',
        targetType: report.targetType,
        targetId: report.targetId,
        reason: '$actionTaken: $notes',
      );

      return true;
    } catch (e) {
      debugPrint('resolveReport error: $e');
      return false;
    }
  }

  /// 5. PRODUCTS MANAGEMENT
  Future<List<Product>> fetchProducts({String? search, int page = 0}) async {
    try {
      var query = _supabase.from('products').select('*, businesses(*)');
      if (search != null && search.trim().isNotEmpty) {
        final term = search.trim();
        query = query.or('name.ilike.%$term%,description.ilike.%$term%,category.ilike.%$term%');
      }

      final res = await query.order('created_at', ascending: false).range(page * 15, (page + 1) * 15 - 1);
      return (res as List).map((p) => Product.fromMap(p)).toList();
    } catch (e) {
      debugPrint('fetchProducts error: $e');
      return [];
    }
  }

  Future<bool> removeProduct(String productId, String reason) async {
    try {
      await _supabase.from('products').update({'is_removed': true, 'removal_reason': reason}).eq('id', productId);
      await logAuditAction(actionType: 'remove_product', targetType: 'product', targetId: productId, reason: reason);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// 6. STORIES MANAGEMENT
  Future<List<Story>> fetchStories({int page = 0}) async {
    try {
      final res = await _supabase
          .from('stories')
          .select('*, businesses(*), profiles:user_id(*), products(*)')
          .order('created_at', ascending: false)
          .range(page * 15, (page + 1) * 15 - 1);

      return (res as List).map((s) => Story.fromMap(s)).toList();
    } catch (e) {
      debugPrint('fetchStories error: $e');
      return [];
    }
  }

  /// 7. AUDIT LOGS
  Future<List<Map<String, dynamic>>> fetchAuditLogs({int page = 0}) async {
    try {
      final res = await _supabase
          .from('admin_audit_logs')
          .select()
          .order('created_at', ascending: false)
          .range(page * 15, (page + 1) * 15 - 1);

      return List<Map<String, dynamic>>.from(res as List);
    } catch (e) {
      debugPrint('fetchAuditLogs error: $e');
      return [];
    }
  }

  Future<void> logAuditAction({
    required String actionType,
    required String targetType,
    required String targetId,
    String? reason,
  }) async {
    final adminId = _supabase.auth.currentUser?.id;
    if (adminId == null) return;

    try {
      await _supabase.from('admin_audit_logs').insert({
        'admin_id': adminId,
        'action_type': actionType,
        'target_type': targetType,
        'target_id': targetId,
        'reason': reason,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  /// 8. ADMINISTRATORS & ROLES MANAGEMENT
  Future<List<Map<String, dynamic>>> fetchUserRoles() async {
    try {
      final res = await _supabase
          .from('user_roles')
          .select('*, profiles:user_id(id, display_name, username, avatar_url, full_name)')
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res as List);
    } catch (e) {
      debugPrint('fetchUserRoles error: $e');
      return [];
    }
  }

  Future<bool> grantUserRole(String targetUserId, String role) async {
    try {
      await _supabase.from('user_roles').upsert({
        'user_id': targetUserId,
        'role': role,
      });
      await logAuditAction(
        actionType: 'grant_role',
        targetType: 'user',
        targetId: targetUserId,
        reason: 'Granted role: $role',
      );
      return true;
    } catch (e) {
      debugPrint('grantUserRole error: $e');
      return false;
    }
  }

  Future<bool> revokeUserRole(String targetUserId, String role) async {
    try {
      await _supabase
          .from('user_roles')
          .delete()
          .match({'user_id': targetUserId, 'role': role});

      await logAuditAction(
        actionType: 'revoke_role',
        targetType: 'user',
        targetId: targetUserId,
        reason: 'Revoked role: $role',
      );
      return true;
    } catch (e) {
      debugPrint('revokeUserRole error: $e');
      return false;
    }
  }

  /// 9. BROADCAST ANNOUNCEMENTS & NOTIFICATIONS
  Future<bool> sendBroadcastNotification({
    required String title,
    required String body,
    required String targetGroup,
  }) async {
    final adminId = _supabase.auth.currentUser?.id;
    if (adminId == null) return false;

    try {
      var query = _supabase.from('profiles').select('id');
      if (targetGroup == 'merchants') {
        query = _supabase.from('businesses').select('user_id');
      }

      final res = await query;
      final List recipients = res as List;

      final List<Map<String, dynamic>> notificationsList = [];
      for (final r in recipients) {
        final uid = (r['id'] ?? r['user_id'])?.toString();
        if (uid != null && uid.isNotEmpty) {
          notificationsList.add({
            'recipient_id': uid,
            'actor_id': adminId,
            'type': 'system_announcement',
            'title': title,
            'body': body,
            'read': false,
            'created_at': DateTime.now().toIso8601String(),
          });
        }
      }

      if (notificationsList.isNotEmpty) {
        for (var i = 0; i < notificationsList.length; i += 50) {
          final end = (i + 50 < notificationsList.length) ? i + 50 : notificationsList.length;
          await _supabase.from('notifications').insert(notificationsList.sublist(i, end));
        }
      }

      await logAuditAction(
        actionType: 'send_broadcast',
        targetType: 'system',
        targetId: targetGroup,
        reason: 'Broadcast: $title',
      );

      return true;
    } catch (e) {
      debugPrint('sendBroadcastNotification error: $e');
      return false;
    }
  }

  /// 10. ANALYTICS & TRENDS
  Future<Map<String, dynamic>> fetchAnalyticsData() async {
    try {
      final now = DateTime.now();
      final last7Days = now.subtract(const Duration(days: 7)).toIso8601String();
      final last30Days = now.subtract(const Duration(days: 30)).toIso8601String();

      final newUsers7dRes = await _supabase.from('profiles').select('*', const FetchOptions(count: CountOption.exact, head: true)).gte('created_at', last7Days);
      final newUsers30dRes = await _supabase.from('profiles').select('*', const FetchOptions(count: CountOption.exact, head: true)).gte('created_at', last30Days);

      final newBiz7dRes = await _supabase.from('businesses').select('*', const FetchOptions(count: CountOption.exact, head: true)).gte('created_at', last7Days);
      final newBiz30dRes = await _supabase.from('businesses').select('*', const FetchOptions(count: CountOption.exact, head: true)).gte('created_at', last30Days);

      final newProds7dRes = await _supabase.from('products').select('*', const FetchOptions(count: CountOption.exact, head: true)).gte('created_at', last7Days);
      final newProds30dRes = await _supabase.from('products').select('*', const FetchOptions(count: CountOption.exact, head: true)).gte('created_at', last30Days);

      final reportsResolvedRes = await _supabase.from('reports').select('*', const FetchOptions(count: CountOption.exact, head: true)).eq('status', 'resolved');

      return {
        'users_7d': newUsers7dRes.count ?? 0,
        'users_30d': newUsers30dRes.count ?? 0,
        'biz_7d': newBiz7dRes.count ?? 0,
        'biz_30d': newBiz30dRes.count ?? 0,
        'prods_7d': newProds7dRes.count ?? 0,
        'prods_30d': newProds30dRes.count ?? 0,
        'reports_resolved': reportsResolvedRes.count ?? 0,
      };
    } catch (e) {
      debugPrint('fetchAnalyticsData error: $e');
      return {
        'users_7d': 0, 'users_30d': 0, 'biz_7d': 0, 'biz_30d': 0,
        'prods_7d': 0, 'prods_30d': 0, 'reports_resolved': 0,
      };
    }
  }

  /// 11. SYSTEM HEALTH CHECK
  Future<Map<String, dynamic>> checkSystemHealth() async {
    final Stopwatch sw = Stopwatch()..start();
    bool dbHealthy = false;
    bool authHealthy = false;
    bool storageHealthy = false;

    try {
      await _supabase.from('profiles').select('id').limit(1);
      dbHealthy = true;
    } catch (_) {}

    authHealthy = _supabase.auth.currentUser != null;

    try {
      await _supabase.storage.from('media').list();
      storageHealthy = true;
    } catch (_) {}

    sw.stop();

    return {
      'database_healthy': dbHealthy,
      'auth_healthy': authHealthy,
      'storage_healthy': storageHealthy,
      'latency_ms': sw.elapsedMilliseconds,
      'checked_at': DateTime.now().toIso8601String(),
    };
  }
}
