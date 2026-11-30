import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import 'full_screen_photo_viewer.dart';

class CommunityPostCard extends StatefulWidget {
  const CommunityPostCard({
    required this.alias,
    required this.timeAgo,
    required this.status,
    required this.title,
    required this.body,
    required this.votes,
    required this.comments,
    this.topic = '',
    this.images = const [],
    this.isSensitive = false,
    this.matchedTerms = const [],
    this.userVote,
    this.sharesCount = 0,
    this.isSharedByMe = false,
    this.stepNumber = 1,
    this.journeyCount = 1,
    this.showOwnerJourneyActions = false,
    this.sharedByAlias,
    this.shareCaption = '',
    this.sharedTimeAgo,
    this.canManage = false,
    this.showFollowButton = false,
    this.isFollowing = false,
    this.onFollowTap,
    this.onEdit,
    this.onDelete,
    this.onSharerTap,
    this.onOpenOriginalPost,
    this.onAuthorTap,
    this.onViewJourney,
    this.onAddJourney,
    this.onEditJourney,
    this.onUpvote,
    this.onDownvote,
    this.onComment,
    this.onShare,
    super.key,
  });

  final String alias;
  final String timeAgo;
  final String topic;
  final String status;
  final String title;
  final String body;
  final int votes;
  final String? userVote;
  final int comments;
  final int sharesCount;
  final bool isSharedByMe;
  final int stepNumber;
  final int journeyCount;
  final List<String> images;
  final bool isSensitive;
  final List<String> matchedTerms;
  final bool showOwnerJourneyActions;

  final String? sharedByAlias;
  final String shareCaption;
  final String? sharedTimeAgo;
  final VoidCallback? onSharerTap;
  final VoidCallback? onOpenOriginalPost;

  final bool canManage;
  final bool showFollowButton;
  final bool isFollowing;
  final VoidCallback? onFollowTap;

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onViewJourney;
  final VoidCallback? onAddJourney;
  final VoidCallback? onEditJourney;
  final VoidCallback? onUpvote;
  final VoidCallback? onDownvote;
  final VoidCallback? onComment;
  final VoidCallback? onShare;

  @override
  State<CommunityPostCard> createState() => _CommunityPostCardState();
}

class _CommunityPostCardState extends State<CommunityPostCard> {
  static const List<Color> _avatarPalette = [
    Color(0xFF2D6A4F),
    Color(0xFF1D4E89),
    Color(0xFF9C4A1A),
    Color(0xFF5A3E7A),
    Color(0xFF0F766E),
    Color(0xFF8B2E4B),
  ];

  // Cached decoded photos -> zero base64 decoding during scrolling/voting
  late List<Uint8List> _decodedPhotos;

  // Instant 0ms optimistic vote state (syncs cleanly with server props)
  late int _displayVotes;
  String? _displayUserVote;

  bool _revealSensitive = false;
  int _activePhotoIndex = 0;

  bool get _isSharedCard =>
      widget.sharedByAlias != null && widget.sharedByAlias!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _decodedPhotos = _decodeAll(widget.images);
    _displayVotes = widget.votes;
    _displayUserVote = widget.userVote;
  }

  @override
  void didUpdateWidget(covariant CommunityPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_imagesChanged(oldWidget.images, widget.images)) {
      _decodedPhotos = _decodeAll(widget.images);
      _activePhotoIndex = 0;
    }
    if (widget.votes != oldWidget.votes ||
        widget.userVote != oldWidget.userVote) {
      _displayVotes = widget.votes;
      _displayUserVote = widget.userVote;
    }
  }

  bool _imagesChanged(List<String> prev, List<String> next) {
    if (identical(prev, next)) return false;
    if (prev.length != next.length) return true;
    for (int i = 0; i < prev.length; i++) {
      if (prev[i] != next[i]) return true;
    }
    return false;
  }

  List<Uint8List> _decodeAll(List<String> rawImages) {
    if (rawImages.isEmpty) return const [];
    final out = <Uint8List>[];
    for (final raw in rawImages) {
      final bytes = _decodeImage(raw);
      if (bytes != null) out.add(bytes);
    }
    return out;
  }

  Uint8List? _decodeImage(String raw) {
    try {
      final commaIdx = raw.indexOf(',');
      final clean = commaIdx != -1 ? raw.substring(commaIdx + 1) : raw;
      return base64Decode(clean.trim());
    } catch (_) {
      return null;
    }
  }

  void _applyOptimisticVote(String type) {
    final current = _displayUserVote;
    int delta = 0;
    String? nextVote;

    if (type == 'up') {
      if (current == 'up') {
        nextVote = null;
        delta = -1;
      } else if (current == 'down') {
        nextVote = 'up';
        delta = 2;
      } else {
        nextVote = 'up';
        delta = 1;
      }
    } else {
      if (current == 'down') {
        nextVote = null;
        delta = 1;
      } else if (current == 'up') {
        nextVote = 'down';
        delta = -2;
      } else {
        nextVote = 'down';
        delta = -1;
      }
    }

    setState(() {
      _displayUserVote = nextVote;
      _displayVotes += delta;
    });

    if (type == 'up') {
      widget.onUpvote?.call();
    } else {
      widget.onDownvote?.call();
    }
  }

  String _statusLabel(String raw) {
    switch (raw) {
      case 'Healed':
        return 'Healed';
      case 'Ongoing':
        return 'Ongoing Treatment';
      default:
        return 'Just Asking';
    }
  }

  Color _statusColor(String raw) {
    switch (raw) {
      case 'Healed':
        return const Color(0xFF15803D);
      case 'Ongoing':
        return const Color(0xFFD97706);
      default:
        return AppColors.primary;
    }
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

  void _showManageSheet({required bool forShare}) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE0DDD8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (widget.onEdit != null)
              ListTile(
                leading: const Icon(
                  Icons.edit_outlined,
                  color: AppColors.textPrimary,
                ),
                title: Text(
                  forShare ? 'Edit caption' : 'Edit post',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onEdit?.call();
                },
              ),
            if (widget.onDelete != null)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                ),
                title: Text(
                  forShare ? 'Delete share' : 'Delete post',
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onDelete?.call();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Optional Shared-By Header + Caption
          if (_isSharedCard) ...[
            _buildSharerHeader(),
            if (widget.shareCaption.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.shareCaption.trim(),
                style: const TextStyle(
                  color: Color(0xFF1A1D21),
                  fontSize: 14.5,
                  height: 1.48,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],

          // Post Body (indented cleanly with a soft left rail when shared)
          if (_isSharedCard)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenOriginalPost,
              child: Container(
                padding: const EdgeInsets.only(left: 12),
                decoration: const BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: Color(0xFFE5E2DC),
                      width: 2.0,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOriginalPostContent(_decodedPhotos),
                    if (widget.onOpenOriginalPost != null) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'View original post & comments',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            _buildOriginalPostContent(_decodedPhotos),

          // Owner Journey Actions (Profile -> My Journeys)
          if (widget.showOwnerJourneyActions &&
              (widget.onAddJourney != null ||
                  widget.onEditJourney != null)) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.onAddJourney != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onAddJourney?.call();
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                      child: Text(
                        '+ Add Journey Update',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (widget.onAddJourney != null && widget.onEditJourney != null)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '·',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (widget.onEditJourney != null)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onEditJourney?.call();
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                      child: Text(
                        'Edit Journey',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // Clean, Balanced Action Bar (Vote pill, Comments, Share, View Journey)
          _buildActionBar(),
        ],
      ),
    );
  }

  Widget _buildSharerHeader() {
    final sharerColor = _avatarColorFor(widget.sharedByAlias ?? '');

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onSharerTap?.call();
            },
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: sharerColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _initialFor(widget.sharedByAlias ?? ''),
                    style: TextStyle(
                      color: sharerColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                      children: [
                        TextSpan(
                          text: widget.sharedByAlias,
                          style: const TextStyle(
                            color: Color(0xFF141619),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const TextSpan(text: ' shared'),
                        if (widget.sharedTimeAgo != null &&
                            widget.sharedTimeAgo!.isNotEmpty)
                          TextSpan(text: ' · ${widget.sharedTimeAgo}'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.canManage)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showManageSheet(forShare: true),
            child: const Padding(
              padding: EdgeInsets.only(left: 8, top: 2, bottom: 2),
              child: Icon(
                Icons.more_horiz_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildOriginalPostContent(List<Uint8List> decodedPhotos) {
    final statusColor = _statusColor(widget.status);
    final statusText = _statusLabel(widget.status);
    final avatarColor = _avatarColorFor(widget.alias);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Tidy Author Row: Profile Photo + Name (tappable to profile) + Follow + Menu
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (widget.onAuthorTap != null) {
                    HapticFeedback.selectionClick();
                    widget.onAuthorTap?.call();
                  }
                },
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: avatarColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: avatarColor.withValues(alpha: 0.22),
                          width: 1.0,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initialFor(widget.alias),
                        style: TextStyle(
                          color: avatarColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF0F1419),
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.25,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2.5),
                          RichText(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              style: const TextStyle(
                                color: Color(0xFF6B7280),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                              children: [
                                TextSpan(text: widget.timeAgo),
                                const TextSpan(text: '  ·  '),
                                TextSpan(
                                  text: statusText,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (widget.journeyCount > 1)
                                  TextSpan(
                                    text: '  ·  Update #${widget.stepNumber}',
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Minimal Follow / Following Button
            if (widget.showFollowButton && widget.onFollowTap != null) ...[
              const SizedBox(width: 10),
              _MinimalFollowButton(
                isFollowing: widget.isFollowing,
                onTap: widget.onFollowTap!,
              ),
            ],

            if (!_isSharedCard && widget.canManage)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _showManageSheet(forShare: false),
                child: const Padding(
                  padding: EdgeInsets.only(left: 8, top: 6, bottom: 6),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 12),

        // 2. Editorial Headline & Body
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: !_isSharedCard ? widget.onOpenOriginalPost : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.title.trim().isNotEmpty) ...[
                Text(
                  widget.title.trim(),
                  style: const TextStyle(
                    color: Color(0xFF0F1419),
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.32,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (widget.body.trim().isNotEmpty)
                Text(
                  widget.body.trim(),
                  style: const TextStyle(
                    color: Color(0xFF3A3F47),
                    fontSize: 14.5,
                    height: 1.52,
                    fontWeight: FontWeight.w400,
                    letterSpacing: -0.05,
                  ),
                ),
              if (widget.matchedTerms.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Matched · ${widget.matchedTerms.join(', ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.primary.withValues(alpha: 0.88),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),

        // 3. Edge-Crisp Photos / Auth-Style Solid Orange Wave Sensitive Shield
        if (decodedPhotos.isNotEmpty) ...[
          const SizedBox(height: 12),
          RepaintBoundary(child: _buildPhotosSection(decodedPhotos)),
        ],
      ],
    );
  }

  Widget _buildActionBar() {
    final journeyLabel = widget.journeyCount > 1
        ? 'View Journey · ${widget.journeyCount}'
        : 'View Journey';

    return Row(
      children: [
        _AnimatedVoteCluster(
          votes: _displayVotes,
          userVote: _displayUserVote,
          onUpvote: () => _applyOptimisticVote('up'),
          onDownvote: () => _applyOptimisticVote('down'),
        ),
        const SizedBox(width: 14),
        _AnimatedCommentButton(
          count: widget.comments,
          onTap: widget.onComment,
        ),
        const SizedBox(width: 12),
        _AnimatedShareButton(
          count: widget.sharesCount,
          isShared: widget.isSharedByMe,
          onTap: widget.onShare,
        ),
        const Spacer(),
        if (widget.onViewJourney != null)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onViewJourney?.call();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(
                journeyLabel,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPhotosSection(List<Uint8List> photos) {
    final showShield = widget.isSensitive && !_revealSensitive;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFECE9E3),
          width: 0.9,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13.5),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: showShield
              ? _SensitiveAuthWaveShield(
                  key: const ValueKey('sensitive_shield'),
                  photoCount: photos.length,
                  onReveal: () {
                    HapticFeedback.lightImpact();
                    setState(() => _revealSensitive = true);
                  },
                )
              : _buildRevealedPhotos(photos),
        ),
      ),
    );
  }

  Widget _buildRevealedPhotos(List<Uint8List> photos) {
    final Widget mediaWidget = photos.length == 1
        ? GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              FullScreenPhotoViewer.open(
                context,
                photos: photos,
                initialIndex: 0,
              );
            },
            child: Image.memory(
              photos.first,
              width: double.infinity,
              height: 235,
              cacheWidth: 960,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.low,
            ),
          )
        : SizedBox(
            height: 230,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  itemCount: photos.length,
                  onPageChanged: (i) => setState(() => _activePhotoIndex = i),
                  itemBuilder: (_, index) {
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        FullScreenPhotoViewer.open(
                          context,
                          photos: photos,
                          initialIndex: index,
                        );
                      },
                      child: Image.memory(
                        photos[index],
                        cacheWidth: 960,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.low,
                      ),
                    );
                  },
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.56),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_activePhotoIndex + 1}/${photos.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

    if (!widget.isSensitive) {
      return KeyedSubtree(
        key: const ValueKey('revealed_photos'),
        child: mediaWidget,
      );
    }

    return Stack(
      key: const ValueKey('revealed_sensitive_photos'),
      children: [
        mediaWidget,
        Positioned(
          top: 10,
          left: 10,
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _revealSensitive = false);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: const Text(
                'Hide',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Clean minimal Follow / Following button with crisp press scale
class _MinimalFollowButton extends StatefulWidget {
  const _MinimalFollowButton({
    required this.isFollowing,
    required this.onTap,
  });

  final bool isFollowing;
  final VoidCallback onTap;

  @override
  State<_MinimalFollowButton> createState() => _MinimalFollowButtonState();
}

class _MinimalFollowButtonState extends State<_MinimalFollowButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final following = widget.isFollowing;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          decoration: BoxDecoration(
            color: following
                ? const Color(0xFFF5F4F1)
                : AppColors.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: following
                  ? const Color(0xFFE4E1DB)
                  : AppColors.primary.withValues(alpha: 0.24),
              width: 0.9,
            ),
          ),
          child: Text(
            following ? 'Following' : 'Follow',
            style: TextStyle(
              color: following ? const Color(0xFF5A5F68) : AppColors.primary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Auth-style Sensitive Content Shield:
/// Crisp solid white top + bold solid orange (AppColors.primary) breathing wave,
/// drifting translucent balls, and flowing decorative contour lines.
class _SensitiveAuthWaveShield extends StatefulWidget {
  const _SensitiveAuthWaveShield({
    super.key,
    required this.photoCount,
    required this.onReveal,
  });

  final int photoCount;
  final VoidCallback onReveal;

  @override
  State<_SensitiveAuthWaveShield> createState() =>
      _SensitiveAuthWaveShieldState();
}

class _SensitiveAuthWaveShieldState extends State<_SensitiveAuthWaveShield>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breatheController;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    )..repeat();
  }

  @override
  void dispose() {
    _breatheController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = widget.photoCount > 1
        ? 'Tap to see · ${widget.photoCount} photos'
        : 'Tap to see';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onReveal();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: SizedBox(
          width: double.infinity,
          height: 220,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Crisp solid white + bold solid orange Auth wave + moving balls & lines
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _breatheController,
                  builder: (_, _) {
                    return CustomPaint(
                      painter: _AuthStyleSensitiveWavePainter(
                        progress: _breatheController.value,
                        orange: AppColors.primary,
                      ),
                    );
                  },
                ),
              ),

              // Centered cleanly inside the solid orange wave body
              Padding(
                padding: const EdgeInsets.only(top: 44, left: 24, right: 24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.20),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.32),
                            width: 1.0,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.visibility_off_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Sensitive content',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthStyleSensitiveWavePainter extends CustomPainter {
  const _AuthStyleSensitiveWavePainter({
    required this.progress,
    required this.orange,
  });

  final double progress;
  final Color orange;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = progress * 2.0 * math.pi;
    final sinT = math.sin(t);
    final cosT = math.cos(t);

    // 1. Crisp pure white top background (just like AuthWelcomeScreen)
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFFFFF),
    );

    // 2. Delicate orange wave line floating inside the white top section
    final topAccentLine = Path()
      ..moveTo(0, h * (0.14 + 0.014 * sinT))
      ..cubicTo(
        w * 0.28,
        h * (0.04 + 0.018 * cosT),
        w * 0.66,
        h * (0.24 - 0.018 * sinT),
        w,
        h * (0.11 + 0.014 * cosT),
      );
    canvas.drawPath(
      topAccentLine,
      Paint()
        ..color = orange.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35,
    );

    // Mini floating orange accent balls in the crisp white top strip
    canvas.drawCircle(
      Offset(w * (0.14 + 0.018 * cosT), h * (0.11 + 0.020 * sinT)),
      5.0,
      Paint()..color = orange.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      Offset(w * (0.86 - 0.016 * sinT), h * (0.09 + 0.018 * cosT)),
      3.8,
      Paint()..color = orange.withValues(alpha: 0.42),
    );

    // 3. Soft translucent back orange echo wave right behind the main wave crest
    final backWavePath = Path()
      ..moveTo(0, h * (0.24 - 0.016 * cosT))
      ..cubicTo(
        w * 0.30,
        h * (0.12 + 0.020 * sinT),
        w * 0.68,
        h * (0.31 - 0.020 * cosT),
        w,
        h * (0.17 + 0.016 * sinT),
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      backWavePath,
      Paint()..color = orange.withValues(alpha: 0.18),
    );

    // 4. Primary BOLD SOLID ORANGE Auth-style wave shape
    final mainWavePath = Path()
      ..moveTo(0, h * (0.27 + 0.016 * sinT))
      ..cubicTo(
        w * 0.28,
        h * (0.14 + 0.020 * cosT),
        w * 0.66,
        h * (0.35 - 0.022 * sinT),
        w,
        h * (0.21 + 0.016 * cosT),
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(mainWavePath, Paint()..color = orange);

    // Clip all inner white balls & wave lines cleanly inside the solid orange wave
    canvas.save();
    canvas.clipPath(mainWavePath);

    // 5. Breathing / drifting translucent white balls inside the solid orange shape
    canvas.drawCircle(
      Offset(w * (0.14 + 0.028 * sinT), h * (0.56 + 0.042 * cosT)),
      36.0 + (2.5 * sinT),
      Paint()..color = Colors.white.withValues(alpha: 0.12),
    );

    canvas.drawCircle(
      Offset(w * (0.87 + 0.025 * cosT), h * (0.76 + 0.038 * sinT)),
      48.0 + (3.0 * cosT),
      Paint()..color = Colors.white.withValues(alpha: 0.14),
    );

    canvas.drawCircle(
      Offset(w * (0.77 - 0.024 * sinT), h * (0.38 + 0.032 * cosT)),
      16.0,
      Paint()..color = Colors.white.withValues(alpha: 0.16),
    );

    // Crisp floating white ring ball (adds clean geometric Auth polish)
    canvas.drawCircle(
      Offset(w * (0.22 - 0.020 * cosT), h * (0.82 - 0.030 * sinT)),
      13.0,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Small crisp solid white accent dots drifting softly
    canvas.drawCircle(
      Offset(w * (0.81 + 0.018 * sinT), h * (0.54 - 0.026 * cosT)),
      4.5,
      Paint()..color = Colors.white.withValues(alpha: 0.34),
    );
    canvas.drawCircle(
      Offset(w * (0.12 + 0.016 * cosT), h * (0.40 + 0.022 * sinT)),
      3.5,
      Paint()..color = Colors.white.withValues(alpha: 0.30),
    );

    // 6. Clean flowing decorative white lines sweeping across the orange wave
    final innerLineA = Path()
      ..moveTo(-10, h * (0.46 + 0.022 * cosT))
      ..cubicTo(
        w * 0.32,
        h * (0.32 - 0.025 * sinT),
        w * 0.68,
        h * (0.62 + 0.025 * cosT),
        w + 10,
        h * (0.44 - 0.020 * sinT),
      );
    canvas.drawPath(
      innerLineA,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final innerLineB = Path()
      ..moveTo(-10, h * (0.82 - 0.020 * sinT))
      ..cubicTo(
        w * 0.34,
        h * (0.94 + 0.022 * cosT),
        w * 0.70,
        h * (0.68 - 0.024 * sinT),
        w + 10,
        h * (0.86 + 0.018 * cosT),
      );
    canvas.drawPath(
      innerLineB,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AuthStyleSensitiveWavePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.orange != orange;
  }
}

/// Instant 0ms Kinetic Upvote + Rolling Counter + Downvote pill
class _AnimatedVoteCluster extends StatefulWidget {
  const _AnimatedVoteCluster({
    required this.votes,
    required this.userVote,
    required this.onUpvote,
    required this.onDownvote,
  });

  final int votes;
  final String? userVote;
  final VoidCallback? onUpvote;
  final VoidCallback? onDownvote;

  @override
  State<_AnimatedVoteCluster> createState() => _AnimatedVoteClusterState();
}

class _AnimatedVoteClusterState extends State<_AnimatedVoteCluster>
    with TickerProviderStateMixin {
  static final Animatable<double> _upTranslateTween = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: -5.5)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 36,
    ),
    TweenSequenceItem(
      tween: Tween(begin: -5.5, end: 1.0)
          .chain(CurveTween(curve: Curves.easeInOut)),
      weight: 34,
    ),
    TweenSequenceItem(
      tween:
          Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeOut)),
      weight: 30,
    ),
  ]);

  static final Animatable<double> _upScaleTween = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.30)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 42,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.30, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 58,
    ),
  ]);

  static final Animatable<double> _downTranslateTween = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: 5.0)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 38,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 5.0, end: -1.0)
          .chain(CurveTween(curve: Curves.easeInOut)),
      weight: 32,
    ),
    TweenSequenceItem(
      tween:
          Tween(begin: -1.0, end: 0.0).chain(CurveTween(curve: Curves.easeOut)),
      weight: 30,
    ),
  ]);

  static final Animatable<double> _downScaleTween = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.24)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 44,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.24, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 56,
    ),
  ]);

  late final AnimationController _upController;
  late final AnimationController _downController;

  late final Animation<double> _upTranslateY;
  late final Animation<double> _upScale;
  late final Animation<double> _upRing;

  late final Animation<double> _downTranslateY;
  late final Animation<double> _downScale;

  int _lastVoteDirection = 1;

  @override
  void initState() {
    super.initState();
    _upController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _downController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    _upTranslateY = _upTranslateTween.animate(_upController);
    _upScale = _upScaleTween.animate(_upController);
    _upRing = CurvedAnimation(
      parent: _upController,
      curve: Curves.easeOutCubic,
    );

    _downTranslateY = _downTranslateTween.animate(_downController);
    _downScale = _downScaleTween.animate(_downController);
  }

  @override
  void didUpdateWidget(covariant _AnimatedVoteCluster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.votes != oldWidget.votes) {
      _lastVoteDirection = widget.votes >= oldWidget.votes ? 1 : -1;
    }
  }

  @override
  void dispose() {
    _upController.dispose();
    _downController.dispose();
    super.dispose();
  }

  void _triggerUp() {
    HapticFeedback.lightImpact();
    _lastVoteDirection = 1;
    _upController.forward(from: 0.0);
    widget.onUpvote?.call();
  }

  void _triggerDown() {
    HapticFeedback.selectionClick();
    _lastVoteDirection = -1;
    _downController.forward(from: 0.0);
    widget.onDownvote?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isUp = widget.userVote == 'up';
    final isDown = widget.userVote == 'down';
    const downTint = Color(0xFF5B6CE2);

    final upColor = isUp ? AppColors.primary : const Color(0xFF535862);
    final downColor = isDown ? downTint : const Color(0xFF535862);
    final countColor = isUp
        ? AppColors.primary
        : isDown
            ? downTint
            : const Color(0xFF1F2329);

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
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pillBorder, width: 0.85),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _triggerUp,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: AnimatedBuilder(
                animation: _upController,
                builder: (_, _) {
                  final ringAlpha =
                      (1.0 - _upRing.value).clamp(0.0, 1.0) * 0.35;
                  final ringSize = 18.0 + (_upRing.value * 14.0);

                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      if (_upController.isAnimating)
                        Container(
                          width: ringSize,
                          height: ringSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.primary.withValues(
                                alpha: ringAlpha,
                              ),
                              width: 1.5,
                            ),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(0, _upTranslateY.value),
                        child: Transform.scale(
                          scale: _upScale.value,
                          child: Icon(
                            Icons.arrow_upward_rounded,
                            size: 18.5,
                            color: upColor,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (child, animation) {
                  final isIncoming = child.key == ValueKey(widget.votes);
                  final offset = Tween<Offset>(
                    begin: Offset(
                      0,
                      isIncoming
                          ? (_lastVoteDirection > 0 ? 0.55 : -0.55)
                          : (_lastVoteDirection > 0 ? -0.55 : 0.55),
                    ),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  );
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: offset, child: child),
                  );
                },
                child: Text(
                  '${widget.votes}',
                  key: ValueKey(widget.votes),
                  style: TextStyle(
                    color: countColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _triggerDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: AnimatedBuilder(
                animation: _downController,
                builder: (_, _) {
                  return Transform.translate(
                    offset: Offset(0, _downTranslateY.value),
                    child: Transform.scale(
                      scale: _downScale.value,
                      child: Icon(
                        Icons.arrow_downward_rounded,
                        size: 18.5,
                        color: downColor,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tactile Comment button with gentle spring tap
class _AnimatedCommentButton extends StatefulWidget {
  const _AnimatedCommentButton({
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback? onTap;

  @override
  State<_AnimatedCommentButton> createState() => _AnimatedCommentButtonState();
}

class _AnimatedCommentButtonState extends State<_AnimatedCommentButton>
    with SingleTickerProviderStateMixin {
  static final Animatable<double> _scaleTween = TweenSequence<double>([
    TweenSequenceItem(
      tween:
          Tween(begin: 1.0, end: 0.86).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.86, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 65,
    ),
  ]);

  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _scale = _scaleTween.animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        _controller.forward(from: 0.0);
        widget.onTap?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: ScaleTransition(
          scale: _scale,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.mode_comment_outlined,
                size: 18,
                color: Color(0xFF535862),
              ),
              if (widget.count > 0) ...[
                const SizedBox(width: 5),
                Text(
                  '${widget.count}',
                  style: const TextStyle(
                    color: Color(0xFF535862),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kinetic Share button with launch-tilt + ring pop animation
class _AnimatedShareButton extends StatefulWidget {
  const _AnimatedShareButton({
    required this.count,
    required this.isShared,
    required this.onTap,
  });

  final int count;
  final bool isShared;
  final VoidCallback? onTap;

  @override
  State<_AnimatedShareButton> createState() => _AnimatedShareButtonState();
}

class _AnimatedShareButtonState extends State<_AnimatedShareButton>
    with SingleTickerProviderStateMixin {
  static final Animatable<double> _scaleTween = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.26)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 42,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.26, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 58,
    ),
  ]);

  static final Animatable<double> _tiltTween = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: -0.26)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(begin: -0.26, end: 0.0)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 60,
    ),
  ]);

  static final Animatable<Offset> _launchTween = TweenSequence<Offset>([
    TweenSequenceItem(
      tween: Tween(begin: Offset.zero, end: const Offset(3.0, -3.0))
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(begin: const Offset(3.0, -3.0), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 60,
    ),
  ]);

  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _tiltRad;
  late final Animation<Offset> _launchOffset;
  late final Animation<double> _ring;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );

    _scale = _scaleTween.animate(_controller);
    _tiltRad = _tiltTween.animate(_controller);
    _launchOffset = _launchTween.animate(_controller);
    _ring = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    _controller.forward(from: 0.0);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final color =
        widget.isShared ? AppColors.primary : const Color(0xFF535862);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (_, _) {
                final ringAlpha = (1.0 - _ring.value).clamp(0.0, 1.0) * 0.34;
                final ringSize = 18.0 + (_ring.value * 14.0);

                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    if (_controller.isAnimating)
                      Container(
                        width: ringSize,
                        height: ringSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primary.withValues(
                              alpha: ringAlpha,
                            ),
                            width: 1.5,
                          ),
                        ),
                      ),
                    Transform.translate(
                      offset: _launchOffset.value,
                      child: Transform.rotate(
                        angle: _tiltRad.value * math.pi * 0.5,
                        child: Transform.scale(
                          scale: _scale.value,
                          child: Icon(
                            widget.isShared
                                ? Icons.repeat_on_rounded
                                : Icons.ios_share_rounded,
                            size: 18.5,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (widget.count > 0) ...[
              const SizedBox(width: 5),
              Text(
                '${widget.count}',
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight:
                      widget.isShared ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
