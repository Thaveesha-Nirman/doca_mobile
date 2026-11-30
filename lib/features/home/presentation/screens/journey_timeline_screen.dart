import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/screens/profile_screen.dart';
import '../../../auth/presentation/screens/public_profile_screen.dart';
import '../../../auth/presentation/widgets/auth_assets.dart';
import '../../data/models/community_post.dart';
import '../widgets/full_screen_photo_viewer.dart';
import 'comments_screen.dart';
import 'create_post_screen.dart';
import 'post_detail_screen.dart';

class JourneyTimelineScreen extends StatefulWidget {
  const JourneyTimelineScreen({
    required this.postId,
    this.editMode = false,
    super.key,
  });

  final String postId;
  final bool editMode;

  @override
  State<JourneyTimelineScreen> createState() => _JourneyTimelineScreenState();
}

class _JourneyTimelineScreenState extends State<JourneyTimelineScreen> {
  static const Color _bg = Color(0xFFFFFFFF);
  static const Color _surfaceSoft = Color(0xFFF4F4F5);
  static const Color _hairline = Color(0xFFEFEFEF);
  static const Color _railLine = Color(0xFFE4E4E7);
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

  List<CommunityPost> _steps = [];
  final Map<String, List<Uint8List>> _decodedPhotosCache = {};
  final Set<String> _revealedSensitiveSteps = {};

  bool _isLoading = true;
  String? _error;
  bool _hasChanged = false;

  @override
  void initState() {
    super.initState();
    _loadTimeline(showLoader: true);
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

  String _statusLabel(String raw) {
    switch (raw) {
      case 'Healed':
        return 'Healed';
      case 'Ongoing':
        return 'Ongoing';
      default:
        return 'Just asking';
    }
  }

  Color _statusDotColor(String raw) {
    switch (raw) {
      case 'Healed':
        return const Color(0xFF16A34A);
      case 'Ongoing':
        return const Color(0xFFD97706);
      default:
        return AppColors.primary;
    }
  }

  Uint8List? _decode(String raw) {
    try {
      final commaIdx = raw.indexOf(',');
      final clean = commaIdx != -1 ? raw.substring(commaIdx + 1) : raw;
      return base64Decode(clean.trim());
    } catch (_) {
      return null;
    }
  }

  void _rebuildPhotoCache(List<CommunityPost> steps) {
    _decodedPhotosCache.clear();
    for (final step in steps) {
      if (step.images.isEmpty) continue;
      final list = <Uint8List>[];
      for (final raw in step.images) {
        final bytes = _decode(raw);
        if (bytes != null) list.add(bytes);
      }
      if (list.isNotEmpty) {
        _decodedPhotosCache[step.id] = list;
      }
    }
  }

  Future<void> _loadTimeline({bool showLoader = false}) async {
    if (showLoader) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final data = await ApiService.instance.getJourneyTimeline(widget.postId);
      final rawPosts = (data['posts'] as List<dynamic>?) ?? [];
      final steps = rawPosts
          .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      _rebuildPhotoCache(steps);
      setState(() {
        _steps = steps;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _isLoading = false;
      });
    }
  }

  // ---- Navigation & Actions ----

  void _openAuthorProfile(CommunityPost step) {
    HapticFeedback.selectionClick();
    if (step.isOwner) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      );
      return;
    }
    if (step.authorUid.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
          uid: step.authorUid,
          initialAlias: step.alias,
        ),
      ),
    );
  }

  void _openUidProfile(String uid) {
    if (uid.isEmpty) return;
    HapticFeedback.selectionClick();
    final isMe = _steps.isNotEmpty &&
        _steps.first.isOwner &&
        _steps.first.authorUid == uid;
    if (isMe) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfileScreen()),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
          uid: uid,
          initialAlias: 'Profile',
        ),
      ),
    );
  }

  Future<void> _openStepDetail(CommunityPost step) async {
    HapticFeedback.selectionClick();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          postId: step.id,
          initialPost: step,
        ),
      ),
    );
    if (changed == true && mounted) {
      _hasChanged = true;
      await _loadTimeline(showLoader: false);
    }
  }

  Future<void> _addUpdate() async {
    if (_steps.isEmpty) return;
    HapticFeedback.lightImpact();
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(parentPost: _steps.first),
      ),
    );
    if (created != null && mounted) {
      _hasChanged = true;
      await _loadTimeline(showLoader: false);
    }
  }

  Future<void> _editStep(CommunityPost step) async {
    HapticFeedback.selectionClick();
    final updated = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(editingPost: step),
      ),
    );
    if (updated != null && mounted) {
      _hasChanged = true;
      await _loadTimeline(showLoader: false);
    }
  }

  Future<void> _deleteStep(CommunityPost step) async {
    HapticFeedback.selectionClick();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _bg,
        title: const Text(
          'Delete this update?',
          style: TextStyle(
            color: _ink,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        content: const Text(
          'This step will be permanently removed from the journey.',
          style: TextStyle(color: _inkSecondary, fontSize: 13.5, height: 1.45),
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

    if (confirm != true) return;
    try {
      await ApiService.instance.deletePost(step.id);
      _hasChanged = true;
      if (!mounted) return;
      if (_steps.length <= 1) {
        Navigator.of(context).pop(true);
      } else {
        await _loadTimeline(showLoader: false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  void _showStepOptionsSheet(CommunityPost step) {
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
                  Icons.open_in_new_rounded,
                  size: 20,
                  color: _ink,
                ),
                title: const Text(
                  'Open post',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openStepDetail(step);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: _ink,
                ),
                title: const Text(
                  'Edit update',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _editStep(step);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Colors.redAccent,
                ),
                title: const Text(
                  'Delete update',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _deleteStep(step);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openStepComments(CommunityPost step) async {
    HapticFeedback.selectionClick();
    final updatedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CommentsScreen(
          post: step,
          onAuthorTap: _openUidProfile,
        ),
      ),
    );
    if (updatedCount != null && mounted) {
      _hasChanged = true;
      setState(() {
        _steps = _steps
            .map((s) => s.id == step.id ? s.copyWith(comments: updatedCount) : s)
            .toList();
      });
    }
  }

  /// Instant 0ms optimistic upvote with server sync & rollback
  Future<void> _toggleStepUpvote(CommunityPost step) async {
    HapticFeedback.lightImpact();
    final prevVote = step.userVote;
    final prevCount = step.votes;

    int delta;
    String? nextVote;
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

    setState(() {
      _steps = _steps
          .map(
            (s) => s.id == step.id
                ? s.copyWith(
                    votes: s.votes + delta,
                    userVote: nextVote,
                    clearUserVote: nextVote == null,
                  )
                : s,
          )
          .toList();
      _hasChanged = true;
    });

    try {
      final res = await ApiService.instance.votePost(step.id, 'up');
      final updated =
          CommunityPost.fromJson(res['post'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _steps = _steps
            .map((s) => s.id == step.id ? s.withUpdatedPostData(updated) : s)
            .toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _steps = _steps
            .map(
              (s) => s.id == step.id
                  ? s.copyWith(
                      votes: prevCount,
                      userVote: prevVote,
                      clearUserVote: prevVote == null,
                    )
                  : s,
            )
            .toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final isOwner = _steps.isNotEmpty && _steps.first.isOwner;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_hasChanged);
      },
      child: Scaffold(
        backgroundColor: _bg,
        body: Column(
          children: [
            _buildTopBar(topInset: topInset, isOwner: isOwner),
            Expanded(
              child: _isLoading
                  ? const Center(child: _SpinningDocaLogo(size: 30))
                  : _error != null
                      ? _buildErrorState()
                      : RefreshIndicator(
                          color: AppColors.primary,
                          backgroundColor: _bg,
                          onRefresh: () => _loadTimeline(showLoader: false),
                          child: ListView(
                            physics: const BouncingScrollPhysics(
                              parent: AlwaysScrollableScrollPhysics(),
                            ),
                            padding: EdgeInsets.only(bottom: bottomInset + 36),
                            children: [
                              if (_steps.isNotEmpty) ...[
                                _buildAuthorHeader(),
                                const Divider(
                                  height: 1,
                                  thickness: 0.85,
                                  color: _hairline,
                                ),
                                const SizedBox(height: 18),
                              ],
                              ...List.generate(_steps.length, (index) {
                                final step = _steps[index];
                                final isLatest = index == _steps.length - 1;
                                final hasConnectorBelow = !isLatest || isOwner;
                                return _buildTimelineStep(
                                  step: step,
                                  displayStep: index + 1,
                                  isLatest: isLatest,
                                  hasConnectorBelow: hasConnectorBelow,
                                  isOwner: isOwner,
                                );
                              }),
                              if (isOwner) _buildAddUpdateNode(),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar({
    required double topInset,
    required bool isOwner,
  }) {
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
                Navigator.of(context).pop(_hasChanged);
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
            child: Text(
              widget.editMode ? 'Edit journey' : 'Journey',
              style: const TextStyle(
                color: _ink,
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.35,
              ),
            ),
          ),
          if (isOwner)
            Material(
              color: _ink,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _addUpdate,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 15, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Update',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Open, borderless author header (tapping opens their profile)
  Widget _buildAuthorHeader() {
    final first = _steps.first;
    final latest = _steps.last;
    final (avatarBg, avatarFg) = _avatarToneFor(first.alias);
    final statusColor = _statusDotColor(latest.status);

    return Material(
      color: _bg,
      child: InkWell(
        onTap: () => _openAuthorProfile(first),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: avatarBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _initialFor(first.alias),
                  style: TextStyle(
                    color: avatarFg,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            first.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: _inkTertiary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_steps.length} ${_steps.length == 1 ? 'entry' : 'entries'}  ·  Oldest to newest',
                      style: const TextStyle(
                        color: _inkTertiary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5.5),
                  Text(
                    _statusLabel(latest.status),
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => _loadTimeline(showLoader: true),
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

  Widget _buildTimelineStep({
    required CommunityPost step,
    required int displayStep,
    required bool isLatest,
    required bool hasConnectorBelow,
    required bool isOwner,
  }) {
    final photos = _decodedPhotosCache[step.id] ?? const <Uint8List>[];
    final statusColor = _statusDotColor(step.status);
    final isSensitiveHidden =
        step.isSensitive && !_revealedSensitiveSteps.contains(step.id);
    final isUpvoted = step.userVote == 'up';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Minimal Timeline Rail + Step Node
            SizedBox(
              width: 26,
              child: Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: isLatest ? AppColors.primary : _bg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isLatest
                            ? AppColors.primary
                            : const Color(0xFFD4D4D8),
                        width: 1.6,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$displayStep',
                      style: TextStyle(
                        color: isLatest ? Colors.white : _inkSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (hasConnectorBelow)
                    Expanded(
                      child: Container(
                        width: 1.5,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: _railLine,
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(width: 13),

            // Tappable Step Body -> Opens Full PostDetailScreen
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: hasConnectorBelow ? 24 : 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Metadata row: Status · Time + Owner actions
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5.5),
                        Expanded(
                          child: Text.rich(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: _statusLabel(step.status),
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text: '  ·  ${step.timeAgo}',
                                  style: const TextStyle(
                                    color: _inkTertiary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isOwner && widget.editMode) ...[
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _editStep(step),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              child: Text(
                                'Edit',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _deleteStep(step),
                            child: const Padding(
                              padding: EdgeInsets.only(
                                left: 6,
                                top: 3,
                                bottom: 3,
                              ),
                              child: Text(
                                'Delete',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ] else if (isOwner)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _showStepOptionsSheet(step),
                            child: const Padding(
                              padding: EdgeInsets.only(
                                left: 8,
                                top: 2,
                                bottom: 2,
                              ),
                              child: Icon(
                                Icons.more_horiz_rounded,
                                size: 19,
                                color: _inkTertiary,
                              ),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    // Tapping title or body navigates straight to PostDetailScreen
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openStepDetail(step),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            step.title,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.28,
                              letterSpacing: -0.3,
                            ),
                          ),
                          if (step.body.trim().isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              step.body.trim(),
                              style: const TextStyle(
                                color: _inkSecondary,
                                fontSize: 14,
                                height: 1.48,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Photos (with calm sensitive guard + pinch-to-zoom viewer)
                    if (photos.isNotEmpty) ...[
                      const SizedBox(height: 11),
                      if (isSensitiveHidden)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            setState(
                              () => _revealedSensitiveSteps.add(step.id),
                            );
                          },
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: _surfaceSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.visibility_off_outlined,
                                  size: 16,
                                  color: _inkSecondary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    photos.length > 1
                                        ? 'Sensitive photos (${photos.length}) · Tap to view'
                                        : 'Sensitive photo · Tap to view',
                                    style: const TextStyle(
                                      color: _inkSecondary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 102,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount: photos.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, idx) => GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                FullScreenPhotoViewer.open(
                                  context,
                                  photos: photos,
                                  initialIndex: idx,
                                );
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  photos[idx],
                                  width: 102,
                                  height: 102,
                                  cacheWidth: 320,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],

                    const SizedBox(height: 11),

                    // Quiet Inline Action Row: Upvote · Comments · Open Post
                    Row(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _toggleStepUpvote(step),
                          child: Padding(
                            padding: const EdgeInsets.only(
                              right: 14,
                              top: 3,
                              bottom: 3,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 15.5,
                                  color: isUpvoted
                                      ? AppColors.primary
                                      : _inkTertiary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${step.votes}',
                                  style: TextStyle(
                                    color: isUpvoted
                                        ? AppColors.primary
                                        : _inkSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _openStepComments(step),
                          child: Padding(
                            padding: const EdgeInsets.only(
                              right: 14,
                              top: 3,
                              bottom: 3,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.mode_comment_outlined,
                                  size: 14.5,
                                  color: _inkTertiary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  step.comments == 1
                                      ? '1 comment'
                                      : '${step.comments} comments',
                                  style: const TextStyle(
                                    color: _inkSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _openStepDetail(step),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 3),
                            child: Text(
                              'View post',
                              style: TextStyle(
                                color: _inkTertiary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Continuation node right at the bottom of the timeline rail for owners
  Widget _buildAddUpdateNode() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _addUpdate,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Center(
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _surfaceSoft,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFD4D4D8),
                        width: 1.4,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.add_rounded,
                      size: 15,
                      color: _ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 13),
              const Text(
                'Add next update to this journey',
                style: TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
