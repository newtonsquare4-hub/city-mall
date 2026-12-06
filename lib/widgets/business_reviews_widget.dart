import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/app_theme.dart';
import '../models/business.dart';
import '../models/business_review.dart';
import '../models/business_rating_summary.dart';
import '../services/review_service.dart';
import 'user_avatar.dart';
import 'report_dialog.dart';

class BusinessReviewsWidget extends StatefulWidget {
  final Business business;
  final bool isOwner;

  const BusinessReviewsWidget({
    super.key,
    required this.business,
    required this.isOwner,
  });

  @override
  State<BusinessReviewsWidget> createState() => _BusinessReviewsWidgetState();
}

class _BusinessReviewsWidgetState extends State<BusinessReviewsWidget> {
  final _supabase = Supabase.instance.client;
  final _reviewService = ReviewService();

  List<BusinessReview> _reviews = [];
  BusinessRatingSummary _summary = BusinessRatingSummary();
  BusinessReview? _myReview;

  bool _isLoading = true;
  String _sortBy = 'recent'; // 'recent', 'highest', 'lowest'
  RealtimeChannel? _reviewsChannel;

  @override
  void initState() {
    super.initState();
    _loadReviewsData();
    _setupRealtime();
  }

  @override
  void dispose() {
    if (_reviewsChannel != null) {
      _supabase.removeChannel(_reviewsChannel!);
    }
    super.dispose();
  }

  void _setupRealtime() {
    _reviewsChannel = _supabase
        .channel('public:business_reviews:${widget.business.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'business_reviews',
          filter: 'business_id=eq.${widget.business.id}',
          callback: (payload) {
            if (!mounted) return;
            _loadReviewsDataSilently();
          },
        );
    _reviewsChannel?.subscribe();
  }

  Future<void> _loadReviewsDataSilently() async {
    try {
      final summary = await _reviewService.fetchRatingSummary(
        widget.business.id,
      );
      final list = await _reviewService.fetchReviews(
        widget.business.id,
        sortBy: _sortBy,
      );
      final myRev = await _reviewService.fetchMyReview(widget.business.id);

      if (mounted) {
        setState(() {
          _summary = summary;
          _reviews = list;
          _myReview = myRev;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadReviewsData() async {
    setState(() => _isLoading = true);
    try {
      final summary = await _reviewService.fetchRatingSummary(
        widget.business.id,
      );
      final list = await _reviewService.fetchReviews(
        widget.business.id,
        sortBy: _sortBy,
      );
      final myRev = await _reviewService.fetchMyReview(widget.business.id);

      if (mounted) {
        setState(() {
          _summary = summary;
          _reviews = list;
          _myReview = myRev;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showWriteReviewSheet([BusinessReview? existingReview]) {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in to leave a customer review'),
        ),
      );
      return;
    }

    if (widget.isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Business owners cannot review their own shop'),
        ),
      );
      return;
    }

    int selectedRating = existingReview?.rating ?? 5;
    final textController = TextEditingController(
      text: existingReview?.reviewText ?? '',
    );
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        existingReview != null
                            ? 'Edit Your Review'
                            : 'Write a Customer Review',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Text(
                    'Rate your experience with this shop. Honest reviews help local Tanzanian buyers.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 1 to 5 Star Rating Picker
                  Center(
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (idx) {
                            final starValue = idx + 1;
                            return IconButton(
                              iconSize: 36,
                              icon: Icon(
                                starValue <= selectedRating
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: starValue <= selectedRating
                                    ? AppTheme.goldDark
                                    : AppTheme.textFaint,
                              ),
                              onPressed: () {
                                setSheetState(() => selectedRating = starValue);
                              },
                            );
                          }),
                        ),
                        Text(
                          _ratingLabel(selectedRating),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AppTheme.goldDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  TextField(
                    controller: textController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText:
                          'Share details of your experience (quality, service, delivery)...',
                      hintStyle: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8F9FA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            setSheetState(() => isSubmitting = true);
                            final res = await _reviewService.submitReview(
                              businessId: widget.business.id,
                              rating: selectedRating,
                              reviewText: textController.text.trim(),
                            );

                            final bool success = res['success'] == true;
                            final String msg =
                                res['message']?.toString() ??
                                'Failed to submit review.';

                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(msg),
                                  backgroundColor: success
                                      ? Colors.green
                                      : AppTheme.error,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }

                            if (success) {
                              if (ctx.mounted) Navigator.pop(ctx);
                              _loadReviewsData();
                            } else {
                              setSheetState(() => isSubmitting = false);
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            existingReview != null
                                ? 'Update Review'
                                : 'Submit Review',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showOwnerResponseSheet(BusinessReview review) {
    final responseController = TextEditingController(
      text: review.ownerResponse ?? '',
    );
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Public Response from Shop Owner',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Replying to ${review.reviewerName}\'s ${review.rating}-star review:',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: responseController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText:
                          'Thank the customer or address their feedback professionally...',
                      filled: true,
                      fillColor: const Color(0xFFF8F9FA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            final text = responseController.text.trim();
                            if (text.isEmpty) return;
                            setSheetState(() => isSubmitting = true);
                            final ok = await _reviewService
                                .ownerRespondToReview(
                                  reviewId: review.id,
                                  responseText: text,
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (ok && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Response posted successfully'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                              _loadReviewsData();
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Post Response',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _ratingLabel(int stars) {
    switch (stars) {
      case 5:
        return '5 Stars — Excellent';
      case 4:
        return '4 Stars — Very Good';
      case 3:
        return '3 Stars — Average';
      case 2:
        return '2 Stars — Poor';
      case 1:
        return '1 Star — Terrible';
      default:
        return '$stars Stars';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. RATING SUMMARY HEADER & DISTRIBUTION BARS
        _buildSummaryHeader(),

        const SizedBox(height: 20),
        const Divider(height: 1, color: AppTheme.border),
        const SizedBox(height: 16),

        // 2. SORT & WRITE REVIEW BAR
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            DropdownButton<String>(
              value: _sortBy,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(
                  value: 'recent',
                  child: Text(
                    'Most Recent',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                DropdownMenuItem(
                  value: 'highest',
                  child: Text(
                    'Highest Rated',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
                DropdownMenuItem(
                  value: 'lowest',
                  child: Text(
                    'Lowest Rated',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() => _sortBy = v);
                  _loadReviewsData();
                }
              },
            ),
            if (!widget.isOwner)
              ElevatedButton.icon(
                onPressed: () => _showWriteReviewSheet(_myReview),
                icon: Icon(
                  _myReview != null
                      ? Icons.edit_rounded
                      : Icons.rate_review_rounded,
                  size: 16,
                ),
                label: Text(
                  _myReview != null ? 'Edit Review' : 'Write Review',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 16),

        // 3. REVIEWS LIST OR EMPTY STATE
        if (_isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(color: AppTheme.primary),
            ),
          )
        else if (_reviews.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceHover,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.rate_review_outlined,
                  size: 40,
                  color: AppTheme.textMuted,
                ),
                const SizedBox(height: 12),
                const Text(
                  'No Customer Reviews Yet',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Be the first customer to share feedback and review this shop!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                if (!widget.isOwner) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _showWriteReviewSheet(),
                    icon: const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: AppTheme.goldDark,
                    ),
                    label: const Text(
                      'Leave a Review',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _reviews.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, idx) => _buildReviewCard(_reviews[idx]),
          ),
      ],
    );
  }

  Widget _buildSummaryHeader() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Aggregate Rating
          Column(
            children: [
              Text(
                _summary.hasReviews
                    ? _summary.averageRating.toStringAsFixed(1)
                    : '—',
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.textPrimary,
                ),
              ),
              Row(
                children: List.generate(5, (idx) {
                  final starVal = idx + 1;
                  final avg = _summary.averageRating;
                  return Icon(
                    starVal <= avg
                        ? Icons.star_rounded
                        : (starVal - 0.5 <= avg
                              ? Icons.star_half_rounded
                              : Icons.star_outline_rounded),
                    color: _summary.hasReviews
                        ? AppTheme.goldDark
                        : AppTheme.textFaint,
                    size: 16,
                  );
                }),
              ),
              const SizedBox(height: 4),
              Text(
                _summary.hasReviews
                    ? '${_summary.totalReviews} ${_summary.totalReviews == 1 ? 'review' : 'reviews'}'
                    : 'No ratings yet',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          const SizedBox(width: 24),
          const SizedBox(
            height: 60,
            child: VerticalDivider(width: 1, color: AppTheme.borderLight),
          ),
          const SizedBox(width: 24),

          // Right: Distribution Bars (5 star to 1 star)
          Expanded(
            child: Column(
              children: [
                _distributionRow(5, _summary.stars5, _summary.totalReviews),
                _distributionRow(4, _summary.stars4, _summary.totalReviews),
                _distributionRow(3, _summary.stars3, _summary.totalReviews),
                _distributionRow(2, _summary.stars2, _summary.totalReviews),
                _distributionRow(1, _summary.stars1, _summary.totalReviews),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _distributionRow(int star, int count, int total) {
    final double pct = total > 0 ? count / total : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            '$star★',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 6,
                backgroundColor: AppTheme.surfaceHover,
                color: AppTheme.goldDark,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 20,
            child: Text(
              '$count',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.textMuted,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewCard(BusinessReview review) {
    final isMyReview = _supabase.auth.currentUser?.id == review.userId;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserAvatar(
                avatarUrl: review.reviewerProfile?['avatar_url']?.toString(),
                name: review.reviewerName,
                radius: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            review.reviewerName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                              color: AppTheme.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isMyReview) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'You',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Row(
                          children: List.generate(5, (idx) {
                            return Icon(
                              idx < review.rating
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 14,
                              color: idx < review.rating
                                  ? AppTheme.goldDark
                                  : AppTheme.textFaint,
                            );
                          }),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _timeAgo(review.createdAt),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Actions menu: Edit/Delete if mine; Flag if customer; Respond if owner
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: AppTheme.textMuted,
                ),
                onSelected: (val) async {
                  if (val == 'edit') {
                    _showWriteReviewSheet(review);
                  } else if (val == 'delete') {
                    final ok = await _reviewService.deleteReview(review.id);
                    if (ok && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Review deleted')),
                      );
                      _loadReviewsData();
                    }
                  } else if (val == 'respond') {
                    _showOwnerResponseSheet(review);
                  } else if (val == 'report') {
                    showReportDialog(
                      context: context,
                      targetType: 'comment',
                      targetId: review.id,
                      targetTitle: 'Review by ${review.reviewerName}',
                    );
                  }
                },
                itemBuilder: (context) => [
                  if (isMyReview) ...[
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit Review'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        'Delete Review',
                        style: TextStyle(color: AppTheme.error),
                      ),
                    ),
                  ],
                  if (widget.isOwner) ...[
                    const PopupMenuItem(
                      value: 'respond',
                      child: Text('Reply to Review'),
                    ),
                  ],
                  if (!isMyReview) ...[
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('Report Review'),
                    ),
                  ],
                ],
              ),
            ],
          ),

          if (review.reviewText != null && review.reviewText!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              review.reviewText!,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimary,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],

          // Public Owner Response Box
          if (review.ownerResponse != null &&
              review.ownerResponse!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        size: 14,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Response from ${widget.business.name}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 11.5,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    review.ownerResponse!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _timeAgo(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${d.day}/${d.month}/${d.year}';
  }
}
