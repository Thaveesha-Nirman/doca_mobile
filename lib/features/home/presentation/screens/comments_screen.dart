/// Screen for viewing, sorting, posting, editing, replying to, and voting on post comments.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/screens/profile_screen.dart';
import '../../../auth/presentation/screens/public_profile_screen.dart';
import '../../../auth/presentation/widgets/auth_assets.dart';
import '../../data/models/community_post.dart';
import 'post_detail_screen.dart';

class CommentsScreen extends StatefulWidget {
  const CommentsScreen({
    required this.post,
    this.onAuthorTap,
    super.key,
  });

  final CommunityPost post;
  final void Function(String uid)? onAuthorTap;

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  static const Color _bg = Color(0xFFFFFFFF);
  static const Color _surfaceSoft = Color(0xFFF4F4F5);
  static const Color _hairline = Color(0xFFEFEFEF);
  static const Color _threadLine = Color(0xFFE4E4E7);
  static const Color _ink = Color(0xFF111111);
  static const Color _inkSecondary = Color(0xFF52525B);
  static const Color _inkTertiary = Color(0xFF8E8E93);

  static const List<(Color bg, Color fg)> _avatarTones = [
    (Color(0xFFF2F0EC), Color(0xFF3F3A34)),
    (Color(0xFFEEF2F6), Color(0xFF2C3E50)),
    (Color(0xFFF5EFEA), Color(0xFF6B3E26)),
    (Color(0xFFEEF4F1), Color(0xFF264E3D)),
    (Color(0xFFF2F0F6), Color(0xFF473A5C)),
    (Color(0xFFF6EFF1), Color(0xFF633243)),
  ];

  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  // Instant 0ms optimistic comment vote overrides keyed by comment.id
  final Map<String, _OptimisticVote> _optimisticVotes = {};

  List<PostComment> _comments = [];
  int _totalCount = 0;
  bool _isLoading = true;
  bool _isSending = false;
  PostComment? _replyingTo;
  PostComment? _editingComment;
  String _sortBy = 'newest'; // newest | oldest | mostUpvoted | leastUpvoted

  String get _sortLabel {
    switch (_sortBy) {
      case 'mostUpvoted':
        return 'Most upvoted';
      case 'leastUpvoted':
        return 'Least upvoted';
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
    _totalCount = widget.post.comments;
    _loadComments(showLoader: true);
  }

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  (Color bg, Color fg) _avatarToneFor(String name) {
    if (name.isEmpty) return _avatarTones.first;
    final sum = name.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return _avatarTones[sum % _avatarTones.length];
  }

  String _initialFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  void _openPersonProfile({
    required String uid,
    required String alias,
    required bool isOwner,
  }) {
    HapticFeedback.selectionClick();
    _inputFocusNode.unfocus();

    if (widget.onAuthorTap != null && uid.isNotEmpty && !isOwner) {
      widget.onAuthorTap!(uid);
      return;
    }

    if (isOwner) {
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

  Future<void> _openPostDetail() async {
    HapticFeedback.selectionClick();
    _inputFocusNode.unfocus();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          postId: widget.post.id,
          initialPost: widget.post,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadComments(showLoader: false);
    }
  }

  Future<void> _loadComments({bool showLoader = false}) async {
    if (showLoader) {
      setState(() => _isLoading = true);
    }
    try {
      final data = await ApiService.instance.getComments(
        widget.post.id,
        sort: _sortBy,
      );
      final raw = (data['comments'] as List<dynamic>?) ?? [];
      final parsed = raw
          .map((e) => PostComment.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() {
        _comments = parsed;
        _totalCount = (data['totalCount'] as num?)?.toInt() ?? parsed.length;
        _optimisticVotes.clear();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load comments: $e')),
      );
    }
  }

  void _startReplying(PostComment target) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_editingComment != null) {
        _editingComment = null;
        _inputController.clear();
      }
      _replyingTo = target;
    });
    _inputFocusNode.requestFocus();
  }

  void _startEditing(PostComment target) {
    HapticFeedback.selectionClick();
    setState(() {
      _replyingTo = null;
      _editingComment = target;
      _inputController.text = target.body;
      _inputController.selection = TextSelection.fromPosition(
        TextPosition(offset: _inputController.text.length),
      );
    });
    _inputFocusNode.requestFocus();
  }

  void _cancelComposerMode() {
    HapticFeedback.selectionClick();
    final wasEditing = _editingComment != null;
    setState(() {
      _replyingTo = null;
      _editingComment = null;
      if (wasEditing) _inputController.clear();
    });
  }

  Future<void> _submitComposer() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending) return;

    final editing = _editingComment;
    if (editing != null) {
      // No actual change — just exit edit mode quietly
      if (text == editing.body.trim()) {
        _cancelComposerMode();
        _inputFocusNode.unfocus();
        return;
      }

      HapticFeedback.lightImpact();
      setState(() => _isSending = true);
      try {
        await ApiService.instance.updateComment(editing.id, text);
        _inputController.clear();
        if (!mounted) return;
        setState(() => _editingComment = null);
        _inputFocusNode.unfocus();
        await _loadComments(showLoader: false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comment updated')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update comment: $e')),
        );
      } finally {
        if (mounted) setState(() => _isSending = false);
      }
      return;
    }

    HapticFeedback.lightImpact();
    setState(() => _isSending = true);
    try {
      await ApiService.instance.addComment(
        postId: widget.post.id,
        body: text,
        parentCommentId: _replyingTo?.id,
      );
      _inputController.clear();
      setState(() => _replyingTo = null);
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

    final current = _optimisticVotes[comment.id] ??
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
      _optimisticVotes[comment.id] = _OptimisticVote(
        current.votes + delta,
        nextVote,
      );
    });

    try {
      await ApiService.instance.voteComment(comment.id, type);
      await _loadComments(showLoader: false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticVotes.remove(comment.id));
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
        backgroundColor: _bg,
        title: Text(
          isReply ? 'Delete reply?' : 'Delete comment?',
          style: const TextStyle(
            color: _ink,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        content: Text(
          hasReplies
              ? 'This will permanently delete your comment and all its replies.'
              : 'Are you sure you want to permanently delete this ${isReply ? 'reply' : 'comment'}?',
          style: const TextStyle(color: _inkSecondary, fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: _inkSecondary),
            ),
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
      if (_editingComment?.id == comment.id) {
        _editingComment = null;
        _inputController.clear();
      }
      if (_replyingTo?.id == comment.id) {
        _replyingTo = null;
      }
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

  void _showCommentOptionsSheet(PostComment comment, {required bool isReply}) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4E4E7),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: _ink,
                ),
                title: Text(
                  isReply ? 'Edit reply' : 'Edit comment',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _startEditing(comment);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Colors.redAccent,
                ),
                title: Text(
                  isReply ? 'Delete reply' : 'Delete comment',
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _deleteComment(comment, isReply: isReply);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSortSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4E4E7),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sort comments',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
              ),
              _buildSortOption(ctx, value: 'newest', label: 'Newest first'),
              _buildSortOption(ctx, value: 'mostUpvoted', label: 'Most upvoted'),
              _buildSortOption(
                ctx,
                value: 'leastUpvoted',
                label: 'Least upvoted',
              ),
              _buildSortOption(ctx, value: 'oldest', label: 'Oldest first'),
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
  }) {
    final selected = _sortBy == value;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(
        label,
        style: TextStyle(
          color: selected ? _ink : _inkSecondary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          fontSize: 15,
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

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_totalCount);
      },
      child: Scaffold(
        backgroundColor: _bg,
        body: Column(
          children: [
            // 1. Clean white top bar
            _buildTopBar(topInset),

            // 2. Tappable post context header
            _buildPostSummaryStrip(),

            // 3. Borderless comments stream
            Expanded(
              child: _isLoading
                  ? const Center(child: _SpinningDocaLogo(size: 30))
                  : _comments.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          color: AppColors.primary,
                          backgroundColor: _bg,
                          onRefresh: () => _loadComments(showLoader: false),
                          child: ListView.separated(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            physics: const BouncingScrollPhysics(
                              parent: AlwaysScrollableScrollPhysics(),
                            ),
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: _comments.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              thickness: 0.8,
                              color: _hairline,
                            ),
                            itemBuilder: (_, idx) =>
                                _buildCommentThread(_comments[idx]),
                          ),
                        ),
            ),

            // 4. Contextual Editing / Replying banner
            if (_editingComment != null || _replyingTo != null)
              _buildComposerContextBanner(),

            // 5. Minimal pill composer
            _buildComposerBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(double topInset) {
    return Container(
      padding: EdgeInsets.fromLTRB(6, topInset + 6, 14, 10),
      decoration: const BoxDecoration(
        color: _bg,
        border: Border(bottom: BorderSide(color: _hairline, width: 0.9)),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                Navigator.of(context).pop(_totalCount);
              },
              borderRadius: BorderRadius.circular(20),
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: _ink,
                  size: 19,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Row(
              children: [
                const Text(
                  'Comments',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.35,
                  ),
                ),
                if (_totalCount > 0) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$_totalCount',
                    style: const TextStyle(
                      color: _inkTertiary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showSortSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: _surfaceSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _sortLabel,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: _inkSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Tappable post context bar — jumps straight to PostDetailScreen or author profile
  Widget _buildPostSummaryStrip() {
    return Material(
      color: _bg,
      child: InkWell(
        onTap: _openPostDetail,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _hairline, width: 0.9)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.post.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        height: 1.3,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _openPersonProfile(
                            uid: widget.post.authorUid,
                            alias: widget.post.alias,
                            isOwner: widget.post.isOwner,
                          ),
                          child: Text(
                            widget.post.alias,
                            style: const TextStyle(
                              color: _inkSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '  ·  ${widget.post.timeAgo}',
                          style: const TextStyle(
                            color: _inkTertiary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: _inkTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mode_comment_outlined,
              size: 34,
              color: _inkTertiary.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 12),
            const Text(
              'No comments yet',
              style: TextStyle(
                color: _ink,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Start the conversation with advice, experience, or a supportive word.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _inkTertiary,
                fontSize: 13.5,
                height: 1.48,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposerContextBanner() {
    final isEditing = _editingComment != null;
    final label = isEditing
        ? 'Editing comment'
        : 'Replying to ${_replyingTo!.alias}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: _surfaceSoft,
        border: Border(top: BorderSide(color: _hairline, width: 0.85)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: isEditing ? _ink : AppColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isEditing ? _ink : AppColors.primary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _cancelComposerMode,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 17,
                color: _inkTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposerBar() {
    final isEditing = _editingComment != null;

    return Container(
      decoration: const BoxDecoration(
        color: _bg,
        border: Border(top: BorderSide(color: _hairline, width: 0.9)),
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
                    color: _surfaceSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  child: TextField(
                    controller: _inputController,
                    focusNode: _inputFocusNode,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14.5,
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
                      hintText: isEditing
                          ? 'Edit your comment...'
                          : _replyingTo != null
                              ? 'Write a reply...'
                              : 'Add a comment...',
                      hintStyle: const TextStyle(
                        color: _inkTertiary,
                        fontSize: 14,
                      ),
                    ),
                    onSubmitted: (_) => _submitComposer(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _inputController,
                builder: (_, value, _) {
                  final enabled = !_isSending && value.text.trim().isNotEmpty;
                  return Material(
                    color: enabled ? AppColors.primary : _surfaceSoft,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: enabled ? _submitComposer : null,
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
                                  isEditing
                                      ? Icons.check_rounded
                                      : Icons.arrow_upward_rounded,
                                  color: enabled ? Colors.white : _inkTertiary,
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
                        painter: _ReplyLinePainter(
                          isLast: isLast,
                          color: _threadLine,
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
    final (avatarBg, avatarFg) = _avatarToneFor(c.alias);
    final avatarSize = isReply ? 26.0 : 32.0;
    final isBeingEdited = _editingComment?.id == c.id;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: isBeingEdited
          ? const EdgeInsets.fromLTRB(8, 6, 8, 6)
          : EdgeInsets.zero,
      decoration: isBeingEdited
          ? BoxDecoration(
              color: _surfaceSoft.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tappable Monogram Avatar
          GestureDetector(
            onTap: () => _openPersonProfile(
              uid: c.authorUid,
              alias: c.alias,
              isOwner: c.isOwner,
            ),
            child: Container(
              width: avatarSize,
              height: avatarSize,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                color: avatarBg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                _initialFor(c.alias),
                style: TextStyle(
                  color: avatarFg,
                  fontSize: isReply ? 11 : 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Author + Time + Quiet Owner Menu
                Row(
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: () => _openPersonProfile(
                          uid: c.authorUid,
                          alias: c.alias,
                          isOwner: c.isOwner,
                        ),
                        child: Text(
                          c.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ink,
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
                        color: _inkTertiary,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    if (c.isOwner)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            _showCommentOptionsSheet(c, isReply: isReply),
                        child: const Padding(
                          padding: EdgeInsets.only(left: 8, top: 2, bottom: 2),
                          child: Icon(
                            Icons.more_horiz_rounded,
                            size: 18,
                            color: _inkTertiary,
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 4),

                // Comment Body
                Text(
                  c.body,
                  style: const TextStyle(
                    color: _inkSecondary,
                    fontSize: 14,
                    height: 1.46,
                  ),
                ),

                const SizedBox(height: 8),

                // Action Row: Minimal Vote Pill + Reply + Direct Edit (for Owner)
                Row(
                  children: [
                    _buildVotePill(c),
                    const SizedBox(width: 14),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _startReplying(c),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        child: Text(
                          'Reply',
                          style: TextStyle(
                            color: _inkTertiary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (c.isOwner) ...[
                      const SizedBox(width: 10),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _startEditing(c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Text(
                            'Edit',
                            style: TextStyle(
                              color: isBeingEdited
                                  ? AppColors.primary
                                  : _inkTertiary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVotePill(PostComment c) {
    final override = _optimisticVotes[c.id];
    final votes = override?.votes ?? c.votes;
    final userVote = override != null ? override.userVote : c.userVote;

    final isUp = userVote == 'up';
    final isDown = userVote == 'down';
    const downTint = Color(0xFF5B6CE2);

    final pillBg = isUp
        ? AppColors.primary.withValues(alpha: 0.1)
        : isDown
            ? downTint.withValues(alpha: 0.1)
            : _surfaceSoft;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(14),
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
                size: 15.5,
                color: isUp ? AppColors.primary : _inkSecondary,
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
                        : _ink,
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
                size: 15.5,
                color: isDown ? downTint : _inkSecondary,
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

class _ReplyLinePainter extends CustomPainter {
  const _ReplyLinePainter({
    required this.isLast,
    required this.color,
  });

  final bool isLast;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double lineX = 15;
    const double curveY = 23;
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
  bool shouldRepaint(covariant _ReplyLinePainter oldDelegate) {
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
