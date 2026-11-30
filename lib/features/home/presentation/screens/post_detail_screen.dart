import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/screens/profile_screen.dart';
import '../../../auth/presentation/screens/public_profile_screen.dart';
import '../../../auth/presentation/widgets/auth_assets.dart';
import '../../data/models/community_post.dart';
import '../widgets/community_post_card.dart';
import '../widgets/share_post_sheet.dart';
import 'create_post_screen.dart';
import 'journey_timeline_screen.dart';

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    required this.postId,
    this.initialPost,
    super.key,
  });

  final String postId;
  final CommunityPost? initialPost;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  static const Color _canvasColor = Color(0xFFFFFFFF);
  static const Color _dividerColor = Color(0xFFECEAE6);
  static const Color _composerFillColor = Color(0xFFF7F6F3);
  static const Color _composerBorderColor = Color(0xFFE6E3DD);
  static const Color _inkPrimary = Color(0xFF0F1419);
  static const Color _inkBody = Color(0xFF3A3F47);
  static const Color _inkMuted = Color(0xFF6B7280);

  static const List<Color> _avatarPalette = [
    Color(0xFF2D6A4F),
    Color(0xFF1D4E89),
    Color(0xFF9C4A1A),
    Color(0xFF5A3E7A),
    Color(0xFF0F766E),
    Color(0xFF8B2E4B),
  ];

  final TextEditingController _inputController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();

  // Instant 0ms optimistic comment vote overrides keyed by comment.id
  final Map<String, _OptimisticVote> _optimisticCommentVotes = {};

  CommunityPost? _post;
  List<PostComment> _comments = [];
  int _totalComments = 0;
  bool _isLoadingPost = true;
  bool _isLoadingComments = true;
  bool _isSending = false;
  bool _hasChanges = false;
  String? _error;
  String _myAlias = 'You';
  PostComment? _replyingTo;
  String _sortBy = 'newest'; // newest | oldest | mostUpvoted | leastUpvoted

  String get _sortLabel {
    switch (_sortBy) {
      case 'mostUpvoted':
        return 'Most Upvoted';
      case 'leastUpvoted':
        return 'Least Upvoted';
      case 'oldest':
        return 'Oldest';
      case 'newest':
      default:
        return 'Newest';
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialPost != null) {
      _post = widget.initialPost;
      _totalComments = widget.initialPost!.comments;
      _isLoadingPost = false;
    }
    _loadAll(showCommentsLoader: true);
    _loadMyAlias();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  Color _avatarColorFor(String name) {
    if (name.isEmpty) return _avatarPalette.first;
    final sum = name.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return _avatarPalette[sum % _avatarPalette.length];
  }

  String _initialFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  Future<void> _loadMyAlias() async {
    try {
      final res = await ApiService.instance.getMyProfile();
      final alias =
          (res['user'] as Map<String, dynamic>?)?['alias']?.toString();
      if (alias != null && alias.isNotEmpty && mounted) {
        setState(() => _myAlias = alias);
      }
    } catch (_) {}
  }

  Future<void> _loadAll({bool showCommentsLoader = false}) async {
    await Future.wait([
      _loadPost(),
      _loadComments(showLoader: showCommentsLoader),
    ]);
  }

  Future<void> _loadPost() async {
    if (_post == null) {
      setState(() {
        _isLoadingPost = true;
        _error = null;
      });
    }

    try {
      final res = await ApiService.instance.getPostById(widget.postId);
      final raw = res['post'] as Map<String, dynamic>?;
      if (raw == null) throw Exception('Post not found');
      final fresh = CommunityPost.fromJson(raw);

      if (!mounted) return;
      setState(() {
        _post = fresh;
        _totalComments = fresh.comments;
        _isLoadingPost = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingPost = false;
        if (_post == null) {
          _error = 'Could not load post: $e';
        }
      });
    }
  }

  Future<void> _loadComments({bool showLoader = false}) async {
    if (showLoader) {
      setState(() => _isLoadingComments = true);
    }
    try {
      final data = await ApiService.instance.getComments(
        widget.postId,
        sort: _sortBy,
      );
      final raw = (data['comments'] as List<dynamic>?) ?? [];
      final parsed = raw
          .map((e) => PostComment.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      final newTotal = (data['totalCount'] as num?)?.toInt() ?? parsed.length;
      setState(() {
        _comments = parsed;
        _totalComments = newTotal;
        _optimisticCommentVotes.clear();
        if (_post != null) {
          _post = _post!.copyWith(comments: newTotal);
        }
        _isLoadingComments = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingComments = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load comments: $e')),
      );
    }
  }

  Future<void> _handleVotePost(String type) async {
    final post = _post;
    if (post == null) return;

    final prevVote = post.userVote;
    final prevCount = post.votes;
    int delta = 0;
    String? nextVote;

    if (type == 'up') {
      if (prevVote == 'up') {
        nextVote = null;
        delta = -1;
      } else if (prevVote == 'down') {
        nextVote = 'up';
        delta = 2;
      } else {
        nextVote = 'up';
        delta = 1;
      }
    } else {
      if (prevVote == 'down') {
        nextVote = null;
        delta = 1;
      } else if (prevVote == 'up') {
        nextVote = 'down';
        delta = -2;
      } else {
        nextVote = 'down';
        delta = -1;
      }
    }

    setState(() {
      _post = post.copyWith(
        votes: prevCount + delta,
        userVote: nextVote,
        clearUserVote: nextVote == null,
      );
      _hasChanges = true;
    });

    try {
      final res = await ApiService.instance.votePost(post.id, type);
      final fresh = CommunityPost.fromJson(res['post'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _post = fresh.copyWith(comments: _totalComments);
        _hasChanges = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _post = post.copyWith(
          votes: prevCount,
          userVote: prevVote,
          clearUserVote: prevVote == null,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Vote failed: $e')),
      );
    }
  }

  Future<void> _handleSharePost() async {
    final post = _post;
    if (post == null) return;

    if (post.isSharedByMe) {
      final confirm = await showRemoveShareDialog(context);
      if (!confirm || !mounted) return;
      try {
        await ApiService.instance.unsharePost(post.id);
        _hasChanges = true;
        await _loadPost();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shared post removed')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Remove failed: $e')),
        );
      }
      return;
    }

    final caption = await showSharePostSheet(
      context: context,
      userAlias: _myAlias,
      post: post,
    );
    if (caption == null || !mounted) return;

    try {
      await ApiService.instance.toggleSharePost(post.id, caption: caption);
      _hasChanges = true;
      await _loadPost();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shared to the feed & your profile!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Share failed: $e')),
      );
    }
  }

  Future<void> _handleEditPost() async {
    final post = _post;
    if (post == null) return;

    final updated = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(builder: (_) => CreatePostScreen(editingPost: post)),
    );
    if (updated != null && mounted) {
      _hasChanges = true;
      await _loadPost();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post updated!')),
      );
    }
  }

  Future<void> _handleDeletePost() async {
    final post = _post;
    if (post == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _canvasColor,
        title: const Text(
          'Delete post?',
          style: TextStyle(color: _inkPrimary, fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'This will permanently delete your post.',
          style: TextStyle(color: _inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: _inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await ApiService.instance.deletePost(post.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post deleted')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _openJourney() async {
    final post = _post;
    if (post == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => JourneyTimelineScreen(postId: post.id),
      ),
    );
    if (changed == true && mounted) {
      _hasChanges = true;
      await _loadPost();
    }
  }

  void _openUserByUid(String uid, String alias, {bool isMe = false}) {
    HapticFeedback.selectionClick();
    if (isMe) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      );
      return;
    }
    if (uid.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
          uid: uid,
          initialAlias: alias,
        ),
      ),
    );
  }

  Future<void> _sendComment() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending) return;

    HapticFeedback.lightImpact();
    setState(() => _isSending = true);
    try {
      await ApiService.instance.addComment(
        postId: widget.postId,
        body: text,
        parentCommentId: _replyingTo?.id,
      );
      _inputController.clear();
      setState(() {
        _replyingTo = null;
        _hasChanges = true;
      });
      await _loadComments(showLoader: false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to comment: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _voteComment(PostComment comment, String type) async {
    if (type == 'up') {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }

    final current = _optimisticCommentVotes[comment.id] ??
        _OptimisticVote(comment.votes, comment.userVote);

    int delta = 0;
    String? nextVote;

    if (type == 'up') {
      if (current.userVote == 'up') {
        nextVote = null;
        delta = -1;
      } else if (current.userVote == 'down') {
        nextVote = 'up';
        delta = 2;
      } else {
        nextVote = 'up';
        delta = 1;
      }
    } else {
      if (current.userVote == 'down') {
        nextVote = null;
        delta = 1;
      } else if (current.userVote == 'up') {
        nextVote = 'down';
        delta = -2;
      } else {
        nextVote = 'down';
        delta = -1;
      }
    }

    setState(() {
      _optimisticCommentVotes[comment.id] = _OptimisticVote(
        current.votes + delta,
        nextVote,
      );
    });

    try {
      await ApiService.instance.voteComment(comment.id, type);
      await _loadComments(showLoader: false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticCommentVotes.remove(comment.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Vote error: $e')),
      );
    }
  }

  Future<void> _deleteComment(
    PostComment comment, {
    required bool isReply,
  }) async {
    HapticFeedback.selectionClick();
    final hasReplies = !isReply && comment.replies.isNotEmpty;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _canvasColor,
        title: Text(
          isReply ? 'Delete reply?' : 'Delete comment?',
          style: const TextStyle(
            color: _inkPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          hasReplies
              ? 'This will permanently delete your comment and all its replies.'
              : 'Are you sure you want to permanently delete this ${isReply ? 'reply' : 'comment'}?',
          style: const TextStyle(color: _inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: _inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await ApiService.instance.deleteComment(comment.id);
      _hasChanges = true;
      await _loadComments(showLoader: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isReply ? 'Reply deleted' : 'Comment deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete error: $e')),
      );
    }
  }

  void _showSortSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _canvasColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0DDD8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 4, 18, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sort comments',
                    style: TextStyle(
                      color: _inkPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ),
              _buildSortOption(
                ctx,
                value: 'newest',
                label: 'Newest First',
                icon: Icons.schedule_rounded,
              ),
              _buildSortOption(
                ctx,
                value: 'mostUpvoted',
                label: 'Most Upvoted',
                icon: Icons.arrow_upward_rounded,
              ),
              _buildSortOption(
                ctx,
                value: 'leastUpvoted',
                label: 'Least Upvoted',
                icon: Icons.arrow_downward_rounded,
              ),
              _buildSortOption(
                ctx,
                value: 'oldest',
                label: 'Oldest First',
                icon: Icons.history_rounded,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSortOption(
    BuildContext sheetContext, {
    required String value,
    required String label,
    required IconData icon,
  }) {
    final selected = _sortBy == value;
    return ListTile(
      leading: Icon(
        icon,
        size: 20,
        color: selected ? AppColors.primary : _inkMuted,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: selected ? AppColors.primary : _inkPrimary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          fontSize: 14.5,
        ),
      ),
      trailing: selected
          ? const Icon(
              Icons.check_rounded,
              size: 19,
              color: AppColors.primary,
            )
          : null,
      onTap: () {
        Navigator.of(sheetContext).pop();
        if (_sortBy == value) return;
        HapticFeedback.selectionClick();
        setState(() => _sortBy = value);
        _loadComments(showLoader: true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final post = _post;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_hasChanges);
      },
      child: Scaffold(
        backgroundColor: _canvasColor,
        body: Column(
          children: [
            // 1. Crisp solid-white top bar
            _buildTopBar(topInset),

            // 2. Post + Comments stream
            Expanded(
              child: _isLoadingPost
                  ? const Center(child: _SpinningDocaLogo(size: 30))
                  : _error != null || post == null
                      ? _buildErrorState()
                      : Column(
                          children: [
                            Expanded(
                              child: RefreshIndicator(
                                color: AppColors.primary,
                                backgroundColor: _canvasColor,
                                onRefresh: () =>
                                    _loadAll(showCommentsLoader: false),
                                child: ListView(
                                  physics: const BouncingScrollPhysics(
                                    parent: AlwaysScrollableScrollPhysics(),
                                  ),
                                  padding: const EdgeInsets.only(bottom: 24),
                                  children: [
                                    // Full-width Editorial Post Card
                                    CommunityPostCard(
                                      key: ValueKey('original_${post.id}'),
                                      alias: post.alias,
                                      timeAgo: post.timeAgo,
                                      status: post.status,
                                      title: post.title,
                                      body: post.body,
                                      votes: post.votes,
                                      userVote: post.userVote,
                                      comments: _totalComments,
                                      sharesCount: post.sharesCount,
                                      isSharedByMe: post.isSharedByMe,
                                      stepNumber: post.stepNumber,
                                      journeyCount: post.journeyCount,
                                      images: post.images,
                                      isSensitive: post.isSensitive,
                                      canManage: post.isOwner,
                                      onEdit: _handleEditPost,
                                      onDelete: _handleDeletePost,
                                      onAuthorTap: () => _openUserByUid(
                                        post.authorUid,
                                        post.alias,
                                        isMe: post.isOwner,
                                      ),
                                      onViewJourney: _openJourney,
                                      onUpvote: () => _handleVotePost('up'),
                                      onDownvote: () => _handleVotePost('down'),
                                      onComment: () =>
                                          _commentFocusNode.requestFocus(),
                                      onShare: _handleSharePost,
                                    ),

                                    const Divider(
                                      height: 1,
                                      thickness: 0.9,
                                      color: _dividerColor,
                                    ),

                                    // Comments Header Row
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        14,
                                        16,
                                        6,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            'Comments ($_totalComments)',
                                            style: const TextStyle(
                                              color: _inkPrimary,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                          const Spacer(),
                                          GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: _showSortSheet,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  _sortLabel,
                                                  style: const TextStyle(
                                                    color: AppColors.primary,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(width: 2),
                                                const Icon(
                                                  Icons
                                                      .keyboard_arrow_down_rounded,
                                                  size: 16,
                                                  color: AppColors.primary,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    if (_isLoadingComments)
                                      const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 34),
                                        child: Center(
                                          child: _SpinningDocaLogo(size: 26),
                                        ),
                                      )
                                    else if (_comments.isEmpty)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 38,
                                          horizontal: 28,
                                        ),
                                        child: Text(
                                          'No comments yet. Start the conversation!',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: _inkMuted,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      )
                                    else
                                      ...List.generate(_comments.length, (i) {
                                        return Column(
                                          children: [
                                            _buildCommentThread(_comments[i]),
                                            if (i < _comments.length - 1)
                                              const Divider(
                                                height: 1,
                                                thickness: 0.75,
                                                color: _dividerColor,
                                              ),
                                          ],
                                        );
                                      }),
                                  ],
                                ),
                              ),
                            ),

                            // Replying indicator
                            if (_replyingTo != null) _buildReplyingBanner(),

                            // Clean pill composer bar
                            _buildComposerBar(),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(double topInset) {
    return Container(
      padding: EdgeInsets.fromLTRB(6, topInset + 6, 12, 10),
      decoration: const BoxDecoration(
        color: _canvasColor,
        border: Border(
          bottom: BorderSide(color: _dividerColor, width: 0.85),
        ),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop(_hasChanges);
              },
              borderRadius: BorderRadius.circular(20),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: _inkPrimary,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: Text(
              'Post',
              style: TextStyle(
                color: _inkPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showSortSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F5F2),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE8E5DF), width: 0.9),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _sortLabel,
                    style: const TextStyle(
                      color: _inkPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: _inkMuted,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error ?? 'Post not found',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => _loadAll(showCommentsLoader: true),
              child: const Text(
                'Try again',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyingBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFFFFFAF5),
        border: Border(top: BorderSide(color: _dividerColor, width: 0.85)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Replying to ${_replyingTo!.alias}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _replyingTo = null);
            },
            child: const Padding(
              padding: EdgeInsets.all(5),
              child: Icon(
                Icons.close_rounded,
                size: 17,
                color: _inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposerBar() {
    return Container(
      decoration: const BoxDecoration(
        color: _canvasColor,
        border: Border(top: BorderSide(color: _dividerColor, width: 0.85)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  decoration: BoxDecoration(
                    color: _composerFillColor,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: _composerBorderColor,
                      width: 0.9,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  child: TextField(
                    controller: _inputController,
                    focusNode: _commentFocusNode,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(
                      color: _inkPrimary,
                      fontSize: 14,
                      height: 1.35,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      hintText: _replyingTo != null
                          ? 'Write a reply...'
                          : 'Add a supportive comment...',
                      hintStyle: TextStyle(
                        color: _inkMuted.withValues(alpha: 0.78),
                        fontSize: 13.5,
                      ),
                    ),
                    onSubmitted: (_) => _sendComment(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _inputController,
                builder: (_, value, _) {
                  final enabled = !_isSending && value.text.trim().isNotEmpty;
                  return Material(
                    color:
                        enabled ? AppColors.primary : const Color(0xFFEBE8E2),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: enabled ? _sendComment : null,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: _isSending
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  Icons.arrow_upward_rounded,
                                  color: enabled
                                      ? Colors.white
                                      : _inkMuted.withValues(alpha: 0.65),
                                  size: 20,
                                ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommentThread(PostComment comment) {
    final hasReplies = comment.replies.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSingleComment(comment, isReply: false),
          if (hasReplies) ...[
            const SizedBox(height: 6),
            ...List.generate(comment.replies.length, (index) {
              final reply = comment.replies[index];
              final isLast = index == comment.replies.length - 1;

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 30,
                      child: CustomPaint(
                        painter: _PostDetailReplyLinePainter(
                          isLast: isLast,
                          color: const Color(0xFFE0DDD6),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: _buildSingleComment(reply, isReply: true),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildSingleComment(PostComment c, {required bool isReply}) {
    final avatarColor = _avatarColorFor(c.alias);
    final avatarSize = isReply ? 26.0 : 32.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _openUserByUid(c.authorUid, c.alias, isMe: c.isOwner),
          child: Container(
            width: avatarSize,
            height: avatarSize,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: avatarColor.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              _initialFor(c.alias),
              style: TextStyle(
                color: avatarColor,
                fontSize: isReply ? 11.5 : 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: GestureDetector(
                      onTap: () => _openUserByUid(
                        c.authorUid,
                        c.alias,
                        isMe: c.isOwner,
                      ),
                      child: Text(
                        c.alias,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _inkPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          letterSpacing: -0.15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '·  ${c.timeAgo}',
                    style: const TextStyle(
                      color: _inkMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  if (c.isOwner)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _deleteComment(c, isReply: isReply),
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: 8,
                          top: 2,
                          bottom: 2,
                        ),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: 17,
                          color: _inkMuted.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                c.body,
                style: const TextStyle(
                  color: _inkBody,
                  fontSize: 14,
                  height: 1.46,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildVotePill(c),
                  const SizedBox(width: 14),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _replyingTo = c);
                      _commentFocusNode.requestFocus();
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Text(
                        'Reply',
                        style: TextStyle(
                          color: _inkMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVotePill(PostComment c) {
    final override = _optimisticCommentVotes[c.id];
    final votes = override?.votes ?? c.votes;
    final userVote = override != null ? override.userVote : c.userVote;

    final isUp = userVote == 'up';
    final isDown = userVote == 'down';
    const downTint = Color(0xFF5B6CE2);

    final pillBg = isUp
        ? AppColors.primary.withValues(alpha: 0.09)
        : isDown
            ? downTint.withValues(alpha: 0.09)
            : const Color(0xFFF6F5F2);

    final pillBorder = isUp
        ? AppColors.primary.withValues(alpha: 0.22)
        : isDown
            ? downTint.withValues(alpha: 0.22)
            : const Color(0xFFEAE7E1);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pillBorder, width: 0.85),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _voteComment(c, 'up'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Icon(
                Icons.arrow_upward_rounded,
                size: 16,
                color: isUp ? AppColors.primary : const Color(0xFF535862),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '$votes',
              style: TextStyle(
                color: isUp
                    ? AppColors.primary
                    : isDown
                        ? downTint
                        : _inkPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _voteComment(c, 'down'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Icon(
                Icons.arrow_downward_rounded,
                size: 16,
                color: isDown ? downTint : const Color(0xFF535862),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptimisticVote {
  const _OptimisticVote(this.votes, this.userVote);

  final int votes;
  final String? userVote;
}

class _PostDetailReplyLinePainter extends CustomPainter {
  const _PostDetailReplyLinePainter({
    required this.isLast,
    required this.color,
  });

  final bool isLast;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double lineX = 15;
    const double curveY = 24;
    const double radius = 9;

    final branchPath = Path()
      ..moveTo(lineX, 0)
      ..lineTo(lineX, curveY - radius)
      ..quadraticBezierTo(lineX, curveY, lineX + radius, curveY)
      ..lineTo(size.width - 2, curveY);

    canvas.drawPath(branchPath, paint);

    if (!isLast) {
      canvas.drawLine(
        const Offset(lineX, curveY - radius),
        Offset(lineX, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PostDetailReplyLinePainter oldDelegate) {
    return oldDelegate.isLast != isLast || oldDelegate.color != color;
  }
}

class _SpinningDocaLogo extends StatefulWidget {
  const _SpinningDocaLogo({this.size = 30});

  final double size;

  @override
  State<_SpinningDocaLogo> createState() => _SpinningDocaLogoState();
}

class _SpinningDocaLogoState extends State<_SpinningDocaLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image(
          image: AuthAssets.docaLogo,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Icon(
            Icons.healing_rounded,
            size: widget.size,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
