import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/post.dart';
import '../models/business.dart';
import '../services/app_location.dart';
import '../services/post_sync_service.dart';
import '../services/category_service.dart';
import '../core/location_hierarchy.dart';

/// Centralized home feed data service.
///
/// Responsibilities:
///  - Serve cached posts instantly on open (cache-first).
///  - Fetch pages with a narrow column projection + cursor-based pagination.
///  - Batch-load current-user like state to avoid N+1 queries.
///  - Own a single Supabase Realtime channel (INSERT/DELETE/UPDATE on products)
///    with automatic dedup, insert-at-top, delete handling and clean disposal.
class PostFeedService {
  static const int _pageSize = 12;
  static const Duration _cacheTtl = Duration(minutes: 30);

  final _supabase = Supabase.instance.client;

  // In-memory feed for the active (category, location) filter.
  final List<Post> _posts = [];
  final Set<String> _postIds = {};

  String? _category;
  String? _location;
  String? _cursor; // last post created_at used as pagination cursor
  bool _hasMore = true;
  bool _fetching = false;
  bool _disposed = false;

  RealtimeChannel? _channel;
  String? _channelCategory;
  String? _channelLocation;

  SharedPreferences? _prefs;
  bool _initialized = false;

  // Notifiers exposed to the UI so the screen drives rebuilds.
  final ValueNotifier<List<Post>> postsNotifier = ValueNotifier<List<Post>>(
    <Post>[],
  );
  final ValueNotifier<bool> isFetchingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isFetchingMoreNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> hasMoreNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<String?> errorNotifier = ValueNotifier<String?>(null);

  PostFeedService() {
    PostSyncService.deletedPostIdNotifier.addListener(_onGlobalPostDeleted);
    PostSyncService.deletionFailedNotifier.addListener(
      _onGlobalPostDeletionFailed,
    );
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _prefs = await SharedPreferences.getInstance();
  }

  void _onGlobalPostDeleted() {
    final deletedId = PostSyncService.deletedPostIdNotifier.value;
    if (deletedId == null) return;
    if (_postIds.contains(deletedId)) {
      _posts.removeWhere((p) => p.id == deletedId);
      _postIds.remove(deletedId);
      postsNotifier.value = List.unmodifiable(_posts);
      _persistCache();
    }
  }

  void _onGlobalPostDeletionFailed() {
    final post = PostSyncService.deletionFailedNotifier.value;
    if (post == null) return;
    if (!_postIds.contains(post.id)) {
      final p = Post(
        id: post.id,
        business: Business(
          id: post.businessId,
          name: post.businessName,
          logoUrl: '',
          category: post.category,
          location: post.location,
          description: '',
        ),
        product: post,
        timestamp: (post.updatedAt ?? DateTime.now()).toIso8601String(),
        createdAt: post.updatedAt ?? DateTime.now(),
      );
      _posts.insert(0, p);
      _postIds.add(post.id);
      postsNotifier.value = List.unmodifiable(_posts);
      _persistCache();
    }
  }

  void dispose() {
    _disposed = true;
    PostSyncService.deletedPostIdNotifier.removeListener(_onGlobalPostDeleted);
    PostSyncService.deletionFailedNotifier.removeListener(
      _onGlobalPostDeletionFailed,
    );
    _unsubscribeChannel();
    _channelCategory = null;
    _channelLocation = null;
    postsNotifier.dispose();
    isFetchingNotifier.dispose();
    isFetchingMoreNotifier.dispose();
    hasMoreNotifier.dispose();
    errorNotifier.dispose();
  }

  // -----------------------------------------------------------------------
  // Filter / cache lifecycle
  // -----------------------------------------------------------------------

  String _cacheKey() =>
      postFeedCacheKey(_category ?? 'All', _location ?? 'All');

  /// Return cached posts for the active filter immediately (may be empty).
  List<Post> get cachedPosts => List.unmodifiable(_posts);

  /// Persist the current in-memory feed to local storage.
  Future<void> _persistCache() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setString(
        _cacheKey(),
        jsonEncode({
          'posts': _posts.map((p) => p.toCacheMap()).toList(),
          'savedAt': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  /// Load cached posts into memory if present and not stale. Returns them.
  Future<List<Post>> _loadCache() async {
    final prefs = _prefs;
    if (prefs == null) return <Post>[];
    final raw = prefs.getString(_cacheKey());
    if (raw == null || raw.isEmpty) return <Post>[];
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = (decoded['savedAt'] as num?)?.toInt() ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - savedAt >
          _cacheTtl.inMilliseconds) {
        return <Post>[];
      }
      final list = (decoded['posts'] as List? ?? <dynamic>[])
          .cast<Map<String, dynamic>>()
          .map((m) => Post.fromCacheMap(m))
          .toList();
      _posts.clear();
      _postIds.clear();
      _posts.addAll(list);
      _postIds.addAll(list.map((p) => p.id));
      postsNotifier.value = List.unmodifiable(_posts);
      return list;
    } catch (_) {
      return <Post>[];
    }
  }

  // -----------------------------------------------------------------------
  // Fetching
  // -----------------------------------------------------------------------

  List<String> _categoryKeywords = [];

  /// Build the base products query selecting only columns the home feed needs.
  PostgrestTransformBuilder<List<Map<String, dynamic>>> _postsQuery({
    String? cursor,
  }) {
    var q = _supabase.from('products').select('*, businesses(*), profiles(*)');
    q = q.neq('visibility', 'archived');
    if (_category != null && _category != 'All' && _category!.isNotEmpty) {
      if (_categoryKeywords.isNotEmpty) {
        final orFilter = _categoryKeywords
            .take(12)
            .map((k) => 'category.ilike.%$k%')
            .join(',');
        q = q.or(orFilter);
      } else {
        q = q.ilike('category', '%$_category%');
      }
    }

    final locState = AppLocation.currentState;
    if (locState.mode == LocationMode.myLocation &&
        locState.latitude != null &&
        locState.longitude != null) {
      final bbox = AppLocation.getBoundingBox(
        locState.latitude!,
        locState.longitude!,
        locState.radiusKm,
      );
      q = q
          .gte('latitude', bbox['minLat']!)
          .lte('latitude', bbox['maxLat']!)
          .gte('longitude', bbox['minLng']!)
          .lte('longitude', bbox['maxLng']!);
    } else if (_location != null &&
        _location != 'All' &&
        _location!.isNotEmpty) {
      final filterValues = LocationHierarchy.getFilterValues(_location!);
      if (filterValues.isNotEmpty) {
        final orFilter = filterValues
            .map((v) => 'location.ilike.%$v%,businesses.location.ilike.%$v%')
            .join(',');
        q = q.or(orFilter);
      } else {
        q = q.or(
          'location.ilike.%$_location%,businesses.location.ilike.%$_location%',
        );
      }
    }

    if (cursor != null) {
      q = q.filter('created_at', 'lt', cursor);
    }
    return q.order('created_at', ascending: false).limit(_pageSize);
  }

  /// Fallback flat query if foreign key join `businesses(*)` fails.
  PostgrestTransformBuilder<List<Map<String, dynamic>>> _postsFlatQuery({
    String? cursor,
  }) {
    var q = _supabase.from('products').select('*');
    q = q.neq('visibility', 'archived');
    if (_category != null && _category != 'All' && _category!.isNotEmpty) {
      if (_categoryKeywords.isNotEmpty) {
        final orFilter = _categoryKeywords
            .take(12)
            .map((k) => 'category.ilike.%$k%')
            .join(',');
        q = q.or(orFilter);
      } else {
        q = q.ilike('category', '%$_category%');
      }
    }

    final locState = AppLocation.currentState;
    if (locState.mode == LocationMode.myLocation &&
        locState.latitude != null &&
        locState.longitude != null) {
      final bbox = AppLocation.getBoundingBox(
        locState.latitude!,
        locState.longitude!,
        locState.radiusKm,
      );
      q = q
          .gte('latitude', bbox['minLat']!)
          .lte('latitude', bbox['maxLat']!)
          .gte('longitude', bbox['minLng']!)
          .lte('longitude', bbox['maxLng']!);
    } else if (_location != null &&
        _location != 'All' &&
        _location!.isNotEmpty) {
      final filterValues = LocationHierarchy.getFilterValues(_location!);
      if (filterValues.isNotEmpty) {
        final orFilter = filterValues
            .map((v) => 'location.ilike.%$v%')
            .join(',');
        q = q.or(orFilter);
      } else {
        q = q.ilike('location', '%$_location%');
      }
    }

    if (cursor != null) {
      q = q.filter('created_at', 'lt', cursor);
    }
    return q.order('created_at', ascending: false).limit(_pageSize);
  }

  Future<List<Post>> _fetchPageRows({String? cursor}) async {
    try {
      final res = await _postsQuery(cursor: cursor);
      final rawPosts = (res as List).map((p) => Post.fromMap(p)).toList();
      return _applyFilters(rawPosts);
    } catch (e) {
      debugPrint(
        'PostFeedService joined query error: $e, falling back to flat query...',
      );
      try {
        final res = await _postsFlatQuery(cursor: cursor);
        final rawPosts = (res as List).map((p) => Post.fromMap(p)).toList();
        return _applyFilters(rawPosts);
      } catch (e2) {
        debugPrint('PostFeedService flat query error: $e2');
        rethrow;
      }
    }
  }

  List<Post> _applyFilters(List<Post> posts) {
    var result = posts;

    // 1. GPS / Distance Filtering
    final locState = AppLocation.currentState;
    if (locState.mode == LocationMode.myLocation &&
        locState.latitude != null &&
        locState.longitude != null) {
      result = result.where((p) {
        final pLat = p.product.latitude ?? p.business.latitude;
        final pLng = p.product.longitude ?? p.business.longitude;
        if (pLat == null || pLng == null) return true;
        final dist = AppLocation.calculateDistanceKm(
          locState.latitude!,
          locState.longitude!,
          pLat,
          pLng,
        );
        return dist <= locState.radiusKm;
      }).toList();

      result.sort((a, b) {
        final aLat = a.product.latitude ?? a.business.latitude;
        final aLng = a.product.longitude ?? a.business.longitude;
        final bLat = b.product.latitude ?? b.business.latitude;
        final bLng = b.product.longitude ?? b.business.longitude;
        if (aLat == null || aLng == null) return 1;
        if (bLat == null || bLng == null) return -1;
        final distA = AppLocation.calculateDistanceKm(
          locState.latitude!,
          locState.longitude!,
          aLat,
          aLng,
        );
        final distB = AppLocation.calculateDistanceKm(
          locState.latitude!,
          locState.longitude!,
          bLat,
          bLng,
        );
        return distA.compareTo(distB);
      });
    }

    // 2. Category Filter (Unified Taxonomy)
    if (_category != null && _category != 'All' && _category!.isNotEmpty) {
      final catLower = _category!.toLowerCase();
      result = result.where((p) {
        final prodCat = p.product.category.toLowerCase();
        if (prodCat.contains(catLower) || catLower.contains(prodCat))
          return true;
        for (final kw in _categoryKeywords) {
          final kwLower = kw.toLowerCase();
          if (prodCat.contains(kwLower) || kwLower.contains(prodCat))
            return true;
        }
        return false;
      }).toList();
    }

    // 3. Registered Business Location Filter (Requirement 2: Uses actual registered business location)
    if (_location != null && _location != 'All' && _location!.isNotEmpty) {
      final locLower = _location!.toLowerCase();
      final filterValues = LocationHierarchy.getFilterValues(
        _location!,
      ).map((v) => v.toLowerCase()).toList();

      result = result.where((p) {
        final bizLoc = p.business.location.toLowerCase();
        final prodLoc = p.product.location.toLowerCase();

        if (bizLoc.isNotEmpty) {
          if (bizLoc.contains(locLower) || locLower.contains(bizLoc))
            return true;
          if (filterValues.any(
            (fv) => bizLoc.contains(fv) || fv.contains(bizLoc),
          ))
            return true;
        }

        if (prodLoc.isNotEmpty) {
          if (prodLoc.contains(locLower) || locLower.contains(prodLoc))
            return true;
          if (filterValues.any(
            (fv) => prodLoc.contains(fv) || fv.contains(prodLoc),
          ))
            return true;
        }

        return false;
      }).toList();
    }

    return result;
  }

  /// Attach current-user like state for a batch of products in a single query
  /// instead of one query per post (avoids the N+1 problem).
  Future<Map<String, bool>> _batchLikeState(List<String> productIds) async {
    final userId = _supabase.auth.currentUser?.id;
    final result = <String, bool>{};
    if (productIds.isEmpty || userId == null) return result;
    try {
      final rows = await _supabase
          .from('product_likes')
          .select('product_id')
          .filter('product_id', 'in', productIds)
          .eq('user_id', userId);
      for (final row in (rows as List)) {
        result[row['product_id']?.toString() ?? ''] = true;
      }
    } catch (e) {
      debugPrint('PostFeedService batch like error: $e');
    }
    return result;
  }

  /// Fetch a page of posts, merge into the feed, attach like state, and cache.
  ///
  /// [reset] clears the feed first (page 0 / refresh). [cursor] drives
  /// cursor-based pagination for subsequent pages.
  Future<List<Post>> fetchPage({bool reset = false, String? cursor}) async {
    if (_fetching) return List.unmodifiable(_posts);
    _fetching = true;
    isFetchingNotifier.value = reset;
    isFetchingMoreNotifier.value = !reset;
    errorNotifier.value = null;
    try {
      if (reset) {
        _cursor = null;
        _hasMore = true;
        hasMoreNotifier.value = true;
        _posts.clear();
        _postIds.clear();
      }

      final newPosts = await _fetchPageRows(cursor: cursor);
      if (newPosts.isEmpty) {
        _hasMore = false;
        hasMoreNotifier.value = false;
        return List.unmodifiable(_posts);
      }

      // Attach current-user like state in one batch query.
      final likeState = await _batchLikeState(
        newPosts.map((p) => p.product.id).toList(),
      );

      for (final p in newPosts) {
        if (_postIds.contains(p.id)) continue;
        p.isLiked = likeState[p.product.id] ?? false;
        _posts.add(p);
        _postIds.add(p.id);
      }

      // Advance cursor to the last post's created_at for the next page.
      _cursor =
          newPosts.last.createdAt?.toIso8601String() ?? newPosts.last.timestamp;
      if (newPosts.length < _pageSize) {
        _hasMore = false;
      }
      hasMoreNotifier.value = _hasMore;

      postsNotifier.value = List.unmodifiable(_posts);
      await _persistCache();
      return List.unmodifiable(_posts);
    } catch (e, st) {
      final isPostgrest =
          e.toString().contains('PostgrestException') ||
          e.toString().contains('PGRST');
      final isNetwork =
          e.toString().contains('Network') ||
          e.toString().contains('SocketException') ||
          e.toString().contains('timeout');
      final isPermission =
          e.toString().contains('permission') ||
          e.toString().contains('403') ||
          e.toString().contains('401');
      debugPrint(
        'PostFeedService.fetchPage error: $e\n${isPostgrest ? 'POSTGREST_ERROR' : ''}${isNetwork ? 'NETWORK_ERROR' : ''}${isPermission ? 'PERMISSION_ERROR' : ''}\n$st',
      );
      errorNotifier.value = isNetwork
          ? 'Network error. Check your connection and pull to refresh.'
          : isPermission
          ? 'Permission denied. Feed unavailable.'
          : 'Failed to load feed. Pull to refresh.';
      rethrow;
    } finally {
      _fetching = false;
      isFetchingNotifier.value = false;
      isFetchingMoreNotifier.value = false;
    }
  }

  /// Recompute the pagination cursor from the oldest post in the feed so
  /// loadMore continues from the right place after merges.
  void _recomputeCursor() {
    if (_posts.isEmpty) {
      _cursor = null;
      return;
    }
    _cursor = _posts.last.createdAt?.toIso8601String() ?? _posts.last.timestamp;
  }

  /// Set combined filters and fetch fresh page 0 from Supabase.
  Future<List<Post>> setFiltersAndFetch({
    required String category,
    required String location,
  }) async {
    _category = category;
    _location = location;
    if (_category != null && _category != 'All' && _category!.isNotEmpty) {
      try {
        _categoryKeywords = await CategoryService().getFilterKeywords(
          _category!,
        );
      } catch (_) {
        _categoryKeywords = [];
      }
    } else {
      _categoryKeywords = [];
    }
    _fetching = false;
    _cursor = null;
    _hasMore = true;
    hasMoreNotifier.value = true;
    _posts.clear();
    _postIds.clear();

    // Check cache for this specific filter set
    await _loadCache();
    postsNotifier.value = List.unmodifiable(_posts);

    // Fetch fresh Page 0 from Supabase with these combined filters
    return fetchPage(reset: true);
  }

  /// Load the first page for the given filters.
  Future<List<Post>> initialize({
    required String category,
    required String location,
  }) async {
    return setFiltersAndFetch(category: category, location: location);
  }

  /// Fetch page 0 and merge any posts not already in the feed at the top.
  /// Does not clear existing posts and does not reset scroll position.
  Future<List<Post>> syncLatest() async {
    if (_fetching) return List.unmodifiable(_posts);
    _fetching = true;
    isFetchingNotifier.value = true;
    errorNotifier.value = null;
    try {
      final newPosts = await _fetchPageRows(cursor: null);
      if (newPosts.isEmpty) {
        _recomputeCursor();
        hasMoreNotifier.value = false;
        return List.unmodifiable(_posts);
      }
      final likeState = await _batchLikeState(
        newPosts.map((p) => p.product.id).toList(),
      );
      final unseen = <Post>[];
      for (final p in newPosts) {
        if (_postIds.contains(p.id)) continue;
        p.isLiked = likeState[p.product.id] ?? false;
        unseen.add(p);
      }
      if (unseen.isNotEmpty) {
        // unseen is newest-first; insert at top preserving that order.
        _posts.insertAll(0, unseen);
        _postIds.addAll(unseen.map((p) => p.id));
        _recomputeCursor();
        _hasMore = true;
        hasMoreNotifier.value = true;
        postsNotifier.value = List.unmodifiable(_posts);
        await _persistCache();
      } else {
        _recomputeCursor();
        if (newPosts.length < _pageSize) {
          _hasMore = false;
          hasMoreNotifier.value = false;
        }
      }
      return List.unmodifiable(_posts);
    } catch (e, st) {
      final isPostgrest =
          e.toString().contains('PostgrestException') ||
          e.toString().contains('PGRST');
      final isNetwork =
          e.toString().contains('Network') ||
          e.toString().contains('SocketException') ||
          e.toString().contains('timeout');
      final isPermission =
          e.toString().contains('permission') ||
          e.toString().contains('403') ||
          e.toString().contains('401');
      debugPrint(
        'PostFeedService.syncLatest error: $e\n${isPostgrest ? 'POSTGREST_ERROR' : ''}${isNetwork ? 'NETWORK_ERROR' : ''}${isPermission ? 'PERMISSION_ERROR' : ''}\n$st',
      );
      errorNotifier.value = isNetwork
          ? 'Network error. Check your connection and pull to refresh.'
          : isPermission
          ? 'Permission denied. Feed unavailable.'
          : 'Failed to refresh feed.';
      rethrow;
    } finally {
      _fetching = false;
      isFetchingNotifier.value = false;
    }
  }

  /// Pull-to-refresh: merge newer posts on top without clearing the feed or
  /// resetting scroll position.
  Future<List<Post>> refresh() async => syncLatest();

  Future<List<Post>> loadMore() async {
    if (!_hasMore || _fetching || _cursor == null)
      return List.unmodifiable(_posts);
    return fetchPage(reset: false, cursor: _cursor);
  }

  // -----------------------------------------------------------------------
  // Realtime
  // -----------------------------------------------------------------------

  void _handleInsert(Post post, void Function(Post) onInsert) {
    if (_disposed || _postIds.contains(post.id)) return;
    _posts.insert(0, post);
    _postIds.add(post.id);
    postsNotifier.value = List.unmodifiable(_posts);
    _persistCache();
    onInsert(post);
  }

  void _handleDelete(String id, void Function(String) onDelete) {
    if (_disposed) return;
    final initialLength = _posts.length;
    _posts.removeWhere((p) => p.id == id);
    if (_posts.length < initialLength) {
      _postIds.remove(id);
      postsNotifier.value = List.unmodifiable(_posts);
      _persistCache();
      onDelete(id);
    }
  }

  Future<Post> _resolvePostFromRecord(Map<String, dynamic> record) async {
    final map = Map<String, dynamic>.from(record);
    final bizId = map['business_id']?.toString();
    if (map['businesses'] == null && bizId != null && bizId.isNotEmpty) {
      try {
        final bizRes = await _supabase
            .from('businesses')
            .select()
            .eq('id', bizId)
            .maybeSingle();
        if (bizRes != null) {
          map['businesses'] = bizRes;
        }
      } catch (_) {}
    }
    return Post.fromMap(map);
  }

  /// Subscribe (once per filter set) to products realtime changes.
  /// Re-subscribes when the filter set changes or the channel was lost.
  void subscribeRealtime({
    required String category,
    required String location,
    required void Function(Post post) onInsert,
    required void Function(String id) onDelete,
    required void Function() onError,
  }) {
    if (_channelCategory == category &&
        _channelLocation == location &&
        _channel != null) {
      return; // already subscribed for this filter
    }
    _unsubscribeChannel();
    _channelCategory = category;
    _channelLocation = location;

    final channel = _supabase.channel('public:products:home_feed');

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'products',
          callback: (payload) async {
            final record = payload.newRecord;
            final visibility = record['visibility']?.toString();
            if (visibility == 'archived') return;
            if (_category != null &&
                _category != 'All' &&
                _category!.isNotEmpty) {
              final cat = record['category']?.toString() ?? '';
              if (!cat.toLowerCase().contains(_category!.toLowerCase())) return;
            }
            if (_location != null &&
                _location != 'All' &&
                _location!.isNotEmpty) {
              final loc = record['location']?.toString() ?? '';
              if (!loc.toLowerCase().contains(_location!.toLowerCase())) return;
            }
            final post = await _resolvePostFromRecord(record);
            _handleInsert(post, onInsert);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'products',
          callback: (payload) {
            final id = payload.oldRecord['id']?.toString();
            if (id == null) return;
            _handleDelete(id, onDelete);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'products',
          callback: (payload) async {
            final record = payload.newRecord;
            final id = record['id']?.toString();
            if (id == null) return;
            final visibility = record['visibility']?.toString();
            final stillVisible =
                (visibility == null ||
                    visibility == 'home_discover' ||
                    visibility.isEmpty) &&
                (_category == null ||
                    _category == 'All' ||
                    record['category'] == _category) &&
                (_location == null ||
                    _location == 'All' ||
                    (record['location']?.toString() ?? '')
                        .toLowerCase()
                        .contains(_location!.toLowerCase()));
            if (stillVisible) {
              final post = await _resolvePostFromRecord(record);
              if (_postIds.contains(id)) {
                final idx = _posts.indexWhere((p) => p.id == id);
                if (idx != -1) {
                  final old = _posts[idx];
                  final updated = Post(
                    id: old.id,
                    business: post.business.name.isNotEmpty
                        ? post.business
                        : old.business,
                    product: post.product,
                    timestamp: post.timestamp,
                    createdAt: post.createdAt,
                    likes: old.likes,
                    comments: old.comments,
                    isLiked: old.isLiked,
                    isSaved: old.isSaved,
                  );
                  _posts[idx] = updated;
                  postsNotifier.value = List.unmodifiable(_posts);
                  onInsert(updated);
                }
              } else {
                _handleInsert(post, onInsert);
              }
            } else {
              _handleDelete(id, onDelete);
            }
          },
        );

    channel.subscribe();
    _channel = channel;
  }

  void _unsubscribeChannel() {
    if (_channel != null) {
      _supabase.removeChannel(_channel!);
      _channel = null;
    }
  }

  /// Re-subscribe after a network interruption / app resume.
  void ensureSubscribed({
    required String category,
    required String location,
    required void Function(Post post) onInsert,
    required void Function(String id) onDelete,
    required void Function() onError,
  }) {
    subscribeRealtime(
      category: category,
      location: location,
      onInsert: onInsert,
      onDelete: onDelete,
      onError: onError,
    );
  }

  String? get cursor => _cursor;
  bool get hasMoreFeed => _hasMore;
  bool get isDisposed => _disposed;
}
