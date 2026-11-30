import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../home/data/models/community_post.dart';
import '../../../home/presentation/screens/comments_screen.dart';
import '../../../home/presentation/screens/journey_timeline_screen.dart';
import '../../../home/presentation/screens/post_detail_screen.dart';
import '../../../home/presentation/widgets/community_post_card.dart';
import '../../../home/presentation/widgets/share_post_sheet.dart';
import '../widgets/auth_assets.dart';

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({
    required this.uid,
    this.initialAlias = 'Profile',
    super.key,
  });

  final String uid;
  final String initialAlias;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen>
    with TickerProviderStateMixin {
  static const Color _canvasColor = Color(0xFFFFFFFF);
  static const Color _dividerColor = Color(0xFFECEAE6);
  static const Color _inkPrimary = Color(0xFF0F1419);
  static const Color _inkBody = Color(0xFF3A3F47);
  static const Color _inkMuted = Color(0xFF6B7280);

  static const double _toolbarHeight = 52.0;
  static const double _bannerExpandedHeight = 114.0;
  static const double _tabsBarHeight = 46.0;

  static const List<Color> _avatarPalette = [
    Color(0xFF2D6A4F),
    Color(0xFF1D4E89),
    Color(0xFF9C4A1A),
    Color(0xFF5A3E7A),
    Color(0xFF0F766E),
    Color(0xFF8B2E4B),
  ];

  late final TabController _tabController;
  late final AnimationController _waveController;

  UserProfile? _profile;
  List<CommunityPost> _journeys = [];
  List<CommunityPost> _sharedPosts = [];
  String _chatStatus =
      'none'; // none | pending_sent | pending_received | accepted | self
  String? _requestId;
  bool _isLoading = true;
  bool _isFollowBusy = false;
  bool _isMessageBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6200),
    )..repeat();
    _loadData(showLoader: true);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _waveController.dispose();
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

  Future<void> _loadData({bool showLoader = false}) async {
    if (showLoader) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final results = await Future.wait<dynamic>([
        ApiService.instance.getPublicProfile(widget.uid),
        ApiService.instance.getMessageRequestStatus(widget.uid),
      ]);

      final profileRes = results[0] as Map<String, dynamic>;
      final statusRes = results[1] as Map<String, dynamic>;

      final user =
          UserProfile.fromJson(profileRes['user'] as Map<String, dynamic>);
      final rawJourneys = (profileRes['journeys'] as List<dynamic>?) ?? [];
      final rawShared = (profileRes['sharedPosts'] as List<dynamic>?) ?? [];

      if (!mounted) return;
      setState(() {
        _profile = user;
        _journeys = rawJourneys
            .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
            .toList();
        _sharedPosts = rawShared
            .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
            .toList();
        _chatStatus = (statusRes['status'] ?? 'none').toString();
        _requestId = statusRes['requestId']?.toString();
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

  /// Instant 0ms optimistic follow toggle with server sync & rollback
  Future<void> _toggleFollow() async {
    final current = _profile;
    if (current == null || _isFollowBusy) return;

    HapticFeedback.lightImpact();
    final wasFollowing = current.isFollowing;
    final prevCount = current.followersCount;

    setState(() {
      _isFollowBusy = true;
      _profile = current.copyWith(
        isFollowing: !wasFollowing,
        followersCount: (prevCount + (wasFollowing ? -1 : 1)).clamp(0, 9999999),
      );
    });

    try {
      final res = await ApiService.instance.toggleFollow(widget.uid);
      if (!mounted) return;
      setState(() {
        _profile = _profile!.copyWith(
          isFollowing: res['isFollowing'] == true,
          followersCount: (res['followersCount'] as num?)?.toInt() ??
              _profile!.followersCount,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _profile = current.copyWith(
          isFollowing: wasFollowing,
          followersCount: prevCount,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Follow error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isFollowBusy = false);
    }
  }

  Future<void> _handleMessageAction() async {
    if (_isMessageBusy) return;

    if (_chatStatus == 'accepted') {
      HapticFeedback.selectionClick();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chat is active! Open the Inbox tab to message.'),
        ),
      );
      return;
    }

    if (_chatStatus == 'pending_sent') return;

    HapticFeedback.lightImpact();
    setState(() => _isMessageBusy = true);
    try {
      if (_chatStatus == 'pending_received' && _requestId != null) {
        await ApiService.instance.respondToMessageRequest(
          _requestId!,
          'accept',
        );
        if (!mounted) return;
        setState(() => _chatStatus = 'accepted');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Request accepted! You can now chat in Inbox.'),
          ),
        );
      } else {
        final res = await ApiService.instance.sendMessageRequest(widget.uid);
        if (!mounted) return;
        setState(() {
          _chatStatus = (res['status'] ?? 'pending_sent').toString();
          _requestId = res['requestId']?.toString();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message request sent!')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Request error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isMessageBusy = false);
    }
  }

  Future<void> _openOriginalPost(CommunityPost post) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(postId: post.id, initialPost: post),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(showLoader: false);
    }
  }

  Future<void> _openComments(CommunityPost post) async {
    final updatedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CommentsScreen(
          post: post,
          onAuthorTap: (uid) {
            if (uid.isEmpty || uid == widget.uid) return;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => PublicProfileScreen(
                  uid: uid,
                  initialAlias: 'Profile',
                ),
              ),
            );
          },
        ),
      ),
    );
    if (updatedCount != null && mounted) {
      _updatePostAcrossLists(
        post.id,
        (p) => p.copyWith(comments: updatedCount),
      );
    }
  }

  void _updatePostAcrossLists(
    String postId,
    CommunityPost Function(CommunityPost) transform,
  ) {
    setState(() {
      _journeys =
          _journeys.map((p) => p.id == postId ? transform(p) : p).toList();
      _sharedPosts =
          _sharedPosts.map((p) => p.id == postId ? transform(p) : p).toList();
    });
  }

  /// Instant 0ms optimistic post vote with clean sync & rollback
  Future<void> _vote(CommunityPost post, String type) async {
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

    _updatePostAcrossLists(
      post.id,
      (p) => p.copyWith(
        votes: p.votes + delta,
        userVote: nextVote,
        clearUserVote: nextVote == null,
      ),
    );

    try {
      final res = await ApiService.instance.votePost(post.id, type);
      final updated =
          CommunityPost.fromJson(res['post'] as Map<String, dynamic>);
      if (!mounted) return;
      _updatePostAcrossLists(post.id, (p) => p.withUpdatedPostData(updated));
    } catch (e) {
      if (!mounted) return;
      _updatePostAcrossLists(
        post.id,
        (p) => p.copyWith(
          votes: prevCount,
          userVote: prevVote,
          clearUserVote: prevVote == null,
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Vote failed: $e')),
      );
    }
  }

  Future<void> _share(CommunityPost post) async {
    if (post.isSharedByMe) {
      final confirm = await showRemoveShareDialog(context);
      if (!confirm || !mounted) return;
      try {
        await ApiService.instance.unsharePost(post.id);
        await _loadData(showLoader: false);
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

    String myAlias = 'You';
    try {
      final meRes = await ApiService.instance.getMyProfile();
      myAlias =
          (meRes['user'] as Map<String, dynamic>?)?['alias']?.toString() ??
              'You';
    } catch (_) {}

    if (!mounted) return;
    final caption = await showSharePostSheet(
      context: context,
      userAlias: myAlias,
      post: post,
    );
    if (caption == null || !mounted) return;

    try {
      await ApiService.instance.toggleSharePost(post.id, caption: caption);
      await _loadData(showLoader: false);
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

  String _messageButtonLabel() {
    switch (_chatStatus) {
      case 'accepted':
        return 'Message';
      case 'pending_sent':
        return 'Requested';
      case 'pending_received':
        return 'Accept';
      default:
        return 'Message';
    }
  }

  IconData _messageButtonIcon() {
    switch (_chatStatus) {
      case 'accepted':
        return Icons.chat_bubble_outline_rounded;
      case 'pending_sent':
        return Icons.schedule_rounded;
      case 'pending_received':
        return Icons.mark_email_read_outlined;
      default:
        return Icons.mail_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final bottomClearance = bottomInset + 32.0;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: _canvasColor,
        body: Stack(
          children: [
            const Center(child: _SpinningDocaLogo(size: 32)),
            Positioned(
              top: topInset + 8,
              left: 12,
              child: _topCircleAction(
                bg: const Color(0xFFF5F4F1),
                icon: Icons.arrow_back_ios_new_rounded,
                iconColor: _inkPrimary,
                iconSize: 18,
                tooltip: 'Back',
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null || _profile == null) {
      return Scaffold(
        backgroundColor: _canvasColor,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: 8,
                left: 12,
                child: _topCircleAction(
                  bg: const Color(0xFFF5F4F1),
                  icon: Icons.arrow_back_ios_new_rounded,
                  iconColor: _inkPrimary,
                  iconSize: 18,
                  tooltip: 'Back',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error ?? 'Could not load profile.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => _loadData(showLoader: true),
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
              ),
            ],
          ),
        ),
      );
    }

    final user = _profile!;

    return Scaffold(
      backgroundColor: _canvasColor,
      body: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: _canvasColor,
        edgeOffset: topInset + 16,
        onRefresh: () => _loadData(showLoader: false),
        child: NestedScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              // 1. Collapsing Signature Doca Wave Banner -> Sticky White Top Bar
              SliverAppBar(
                pinned: true,
                stretch: true,
                elevation: 0,
                scrolledUnderElevation: 0,
                automaticallyImplyLeading: false,
                backgroundColor: _canvasColor,
                toolbarHeight: _toolbarHeight,
                expandedHeight: _bannerExpandedHeight,
                flexibleSpace: LayoutBuilder(
                  builder: (context, constraints) {
                    final minH = topInset + _toolbarHeight;
                    final maxH = topInset + _bannerExpandedHeight;
                    final collapseT =
                        ((maxH - constraints.maxHeight) / (maxH - minH))
                            .clamp(0.0, 1.0);
                    return _buildCollapsingBanner(
                      user: user,
                      topInset: topInset,
                      collapseT: collapseT,
                    );
                  },
                ),
              ),

              // 2. Clean Editorial Identity, Actions & Borderless Inline Stats
              SliverToBoxAdapter(
                child: _buildIdentitySection(user),
              ),

              // 3. Pinned Swipeable Tab Bar (1:1 finger-tracked orange underline)
              SliverPersistentHeader(
                pinned: true,
                delegate: _PublicProfileStickyTabsDelegate(
                  height: _tabsBarHeight,
                  child: _buildSlidingTabs(),
                ),
              ),
            ];
          },
          body: TabBarView(
            controller: _tabController,
            physics: const BouncingScrollPhysics(),
            children: [
              _buildPostList(
                posts: _journeys,
                isShareTab: false,
                bottomClearance: bottomClearance,
              ),
              _buildPostList(
                posts: _sharedPosts,
                isShareTab: true,
                bottomClearance: bottomClearance,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCollapsingBanner({
    required UserProfile user,
    required double topInset,
    required double collapseT,
  }) {
    final avatarColor = _avatarColorFor(user.alias);
    final whiteOverlayAlpha = Curves.easeInOut.transform(
      ((collapseT - 0.35) / 0.55).clamp(0.0, 1.0),
    );
    final collapsedTitleAlpha = ((collapseT - 0.58) / 0.35).clamp(0.0, 1.0);
    final iconColor = Color.lerp(Colors.white, _inkPrimary, whiteOverlayAlpha)!;
    final buttonBg = Color.lerp(
      Colors.black.withValues(alpha: 0.16),
      const Color(0xFFF5F4F1),
      whiteOverlayAlpha,
    )!;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Animated Doca Orange Wave Banner sweeping smoothly into pure white
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _waveController,
            builder: (_, _) {
              return CustomPaint(
                painter: _PublicProfileWaveBannerPainter(
                  progress: _waveController.value,
                  orange: AppColors.primary,
                ),
              );
            },
          ),
        ),

        // Smooth fade to pure solid white when collapsed
        if (whiteOverlayAlpha > 0.005)
          Container(
            decoration: BoxDecoration(
              color: _canvasColor.withValues(alpha: whiteOverlayAlpha),
              border: Border(
                bottom: BorderSide(
                  color: _dividerColor.withValues(alpha: whiteOverlayAlpha),
                  width: 0.85,
                ),
              ),
            ),
          ),

        // Back button + Collapsed mini avatar & alias
        Positioned(
          top: topInset,
          left: 12,
          right: 12,
          height: _toolbarHeight,
          child: Row(
            children: [
              _topCircleAction(
                bg: buttonBg,
                icon: Icons.arrow_back_ios_new_rounded,
                iconColor: iconColor,
                iconSize: 18,
                tooltip: 'Back',
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context).pop();
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: IgnorePointer(
                  ignoring: collapsedTitleAlpha < 0.2,
                  child: Opacity(
                    opacity: collapsedTitleAlpha,
                    child: Transform.translate(
                      offset: Offset(0, (1.0 - collapsedTitleAlpha) * 8.0),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: avatarColor.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _initialFor(user.alias),
                              style: TextStyle(
                                color: avatarColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              user.alias,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _inkPrimary,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _topCircleAction({
    required Color bg,
    required IconData icon,
    required Color iconColor,
    required double iconSize,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: Icon(icon, color: iconColor, size: iconSize),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIdentitySection(UserProfile user) {
    final avatarColor = _avatarColorFor(user.alias);

    final metaParts = <String>[
      'Anonymous member',
      if (user.gender.trim().isNotEmpty) user.gender.trim(),
      if (user.age != null) '${user.age} yrs',
    ];

    final isPendingSent = _chatStatus == 'pending_sent';
    final isPendingReceived = _chatStatus == 'pending_received';

    return Container(
      color: _canvasColor,
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Signature Avatar + Right-Aligned Follow & Message Pills
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 74,
                height: 74,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: avatarColor.withValues(alpha: 0.13),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: avatarColor.withValues(alpha: 0.25),
                          width: 1.4,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initialFor(user.alias),
                        style: TextStyle(
                          color: avatarColor,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _canvasColor,
                            width: 2.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.shield_rounded,
                          size: 12.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              if (!user.isMe) ...[
                // Message / Request Pill
                Material(
                  color: isPendingReceived
                      ? AppColors.primary.withValues(alpha: 0.11)
                      : const Color(0xFFF6F5F2),
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    onTap: (_isMessageBusy || isPendingSent)
                        ? null
                        : _handleMessageAction,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8.5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isPendingReceived
                              ? AppColors.primary.withValues(alpha: 0.35)
                              : const Color(0xFFE6E3DD),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isMessageBusy)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            )
                          else
                            Icon(
                              _messageButtonIcon(),
                              size: 15.5,
                              color: isPendingReceived
                                  ? AppColors.primary
                                  : isPendingSent
                                      ? _inkMuted
                                      : _inkPrimary,
                            ),
                          const SizedBox(width: 5.5),
                          Text(
                            _messageButtonLabel(),
                            style: TextStyle(
                              color: isPendingReceived
                                  ? AppColors.primary
                                  : isPendingSent
                                      ? _inkMuted
                                      : _inkPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Follow / Following Pill
                Material(
                  color: user.isFollowing
                      ? const Color(0xFFF6F5F2)
                      : AppColors.primary,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    onTap: _isFollowBusy ? null : _toggleFollow,
                    borderRadius: BorderRadius.circular(20),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8.5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: user.isFollowing
                            ? Border.all(
                                color: const Color(0xFFE6E3DD),
                                width: 0.9,
                              )
                            : null,
                      ),
                      child: Text(
                        user.isFollowing ? 'Following' : 'Follow',
                        style: TextStyle(
                          color: user.isFollowing ? _inkPrimary : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 14),

          // 2. Alias + Clean Meta Line
          Text(
            user.alias,
            style: const TextStyle(
              color: _inkPrimary,
              fontSize: 22.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            metaParts.join('  ·  '),
            style: const TextStyle(
              color: _inkMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),

          // 3. Bio (if present)
          if (user.bio.trim().isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              user.bio.trim(),
              style: const TextStyle(
                color: _inkBody,
                fontSize: 14,
                height: 1.48,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],

          const SizedBox(height: 14),

          // 4. Clean Borderless Inline Stats (zero containers, pure typography)
          Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              _buildStatItem(
                value: '${user.followersCount}',
                label: user.followersCount == 1 ? 'Follower' : 'Followers',
              ),
              _buildStatItem(
                value: '${user.followingCount}',
                label: 'Following',
              ),
              _buildStatItem(
                value: '${_journeys.length}',
                label: _journeys.length == 1 ? 'Journey' : 'Journeys',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required String value,
    required String label,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: _inkPrimary,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.25,
          ),
        ),
        const SizedBox(width: 4.5),
        Text(
          label,
          style: const TextStyle(
            color: _inkMuted,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  /// Live 1:1 finger-tracked underline synced directly to TabController
  Widget _buildSlidingTabs() {
    return Container(
      height: _tabsBarHeight,
      decoration: const BoxDecoration(
        color: _canvasColor,
        border: Border(
          top: BorderSide(color: _dividerColor, width: 0.75),
          bottom: BorderSide(color: _dividerColor, width: 0.85),
        ),
      ),
      child: AnimatedBuilder(
        animation: _tabController.animation!,
        builder: (_, _) {
          final page = _tabController.animation!.value.clamp(0.0, 1.0);
          final journeysColor = Color.lerp(_inkPrimary, _inkMuted, page)!;
          final sharedColor = Color.lerp(_inkMuted, _inkPrimary, page)!;

          return Stack(
            children: [
              Row(
                children: [
                  _buildTabItem(
                    label: 'Journeys',
                    count: _journeys.length,
                    color: journeysColor,
                    isBold: page < 0.5,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _tabController.animateTo(0);
                    },
                  ),
                  _buildTabItem(
                    label: 'Shared Posts',
                    count: _sharedPosts.length,
                    color: sharedColor,
                    isBold: page >= 0.5,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _tabController.animateTo(1);
                    },
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment(lerpDouble(-1.0, 1.0, page)!, 1.0),
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    child: Center(
                      child: Container(
                        width: 68,
                        height: 2.5,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTabItem({
    required String label,
    required int count,
    required Color color,
    required bool isBold,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: -0.15,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: TextStyle(
                    color: isBold
                        ? AppColors.primary
                        : _inkMuted.withValues(alpha: 0.75),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPostList({
    required List<CommunityPost> posts,
    required bool isShareTab,
    required double bottomClearance,
  }) {
    if (posts.isEmpty) {
      return ListView(
        key: PageStorageKey<String>(
          isShareTab
              ? 'public_profile_shared_empty_${widget.uid}'
              : 'public_profile_journeys_empty_${widget.uid}',
        ),
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(32, 64, 32, bottomClearance),
        children: [
          Icon(
            isShareTab ? Icons.repeat_rounded : Icons.timeline_rounded,
            size: 36,
            color: _inkMuted.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 12),
          Text(
            isShareTab ? 'No shared posts yet' : 'No journeys published yet',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _inkPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isShareTab
                ? 'Posts shared by ${_profile?.alias ?? 'this member'} will appear here.'
                : 'Published posts and recovery timelines will show up here.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _inkMuted,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      key: PageStorageKey<String>(
        isShareTab
            ? 'public_profile_shared_list_${widget.uid}'
            : 'public_profile_journeys_list_${widget.uid}',
      ),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.only(bottom: bottomClearance),
      itemCount: posts.length,
      separatorBuilder: (_, _) => const Divider(
        height: 1,
        thickness: 0.85,
        color: _dividerColor,
      ),
      itemBuilder: (_, idx) {
        final post = posts[idx];
        return CommunityPostCard(
          key: ValueKey(post.feedItemId),
          alias: post.alias,
          timeAgo: post.timeAgo,
          status: post.status,
          title: post.title,
          body: post.body,
          votes: post.votes,
          userVote: post.userVote,
          comments: post.comments,
          sharesCount: post.sharesCount,
          isSharedByMe: post.isSharedByMe,
          stepNumber: post.stepNumber,
          journeyCount: post.journeyCount,
          images: post.images,
          isSensitive: post.isSensitive,
          sharedByAlias:
              isShareTab ? (post.sharedByAlias ?? _profile?.alias) : null,
          sharedTimeAgo: isShareTab ? post.sharedTimeAgo : null,
          shareCaption: isShareTab ? post.shareCaption : '',
          onOpenOriginalPost: () => _openOriginalPost(post),
          onAuthorTap: (post.authorUid.isNotEmpty &&
                  post.authorUid != widget.uid)
              ? () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PublicProfileScreen(
                        uid: post.authorUid,
                        initialAlias: post.alias,
                      ),
                    ),
                  );
                }
              : null,
          onViewJourney: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => JourneyTimelineScreen(postId: post.id),
              ),
            );
          },
          onUpvote: () => _vote(post, 'up'),
          onDownvote: () => _vote(post, 'down'),
          onComment: () => _openComments(post),
          onShare: () => _share(post),
        );
      },
    );
  }
}

class _PublicProfileStickyTabsDelegate extends SliverPersistentHeaderDelegate {
  const _PublicProfileStickyTabsDelegate({
    required this.height,
    required this.child,
  });

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return child;
  }

  @override
  bool shouldRebuild(covariant _PublicProfileStickyTabsDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.child != child;
  }
}

class _PublicProfileWaveBannerPainter extends CustomPainter {
  const _PublicProfileWaveBannerPainter({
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

    // 1. Vibrant solid orange Doca backdrop
    canvas.drawRect(Offset.zero & size, Paint()..color = orange);

    // 2. Soft breathing translucent white orbs
    canvas.drawCircle(
      Offset(w * (0.16 + 0.025 * sinT), h * (0.34 + 0.04 * cosT)),
      42.0 + 2.5 * sinT,
      Paint()..color = Colors.white.withValues(alpha: 0.11),
    );
    canvas.drawCircle(
      Offset(w * (0.86 + 0.02 * cosT), h * (0.28 + 0.04 * sinT)),
      52.0 + 3.0 * cosT,
      Paint()..color = Colors.white.withValues(alpha: 0.13),
    );
    canvas.drawCircle(
      Offset(w * (0.64 - 0.02 * sinT), h * (0.56 + 0.03 * cosT)),
      14.0,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // 3. Delicate flowing white contour line
    final contourLine = Path()
      ..moveTo(-8, h * (0.52 + 0.03 * sinT))
      ..cubicTo(
        w * 0.30,
        h * (0.30 - 0.03 * cosT),
        w * 0.68,
        h * (0.74 + 0.03 * sinT),
        w + 8,
        h * (0.46 - 0.03 * cosT),
      );
    canvas.drawPath(
      contourLine,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    // 4. Soft echo ribbon right above the white wave cut
    final echoWave = Path()
      ..moveTo(0, h * (0.76 - 0.02 * cosT))
      ..cubicTo(
        w * 0.30,
        h * (0.62 + 0.025 * sinT),
        w * 0.66,
        h * (0.90 - 0.025 * cosT),
        w,
        h * (0.72 + 0.02 * sinT),
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      echoWave,
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );

    // 5. Crisp pure-white bottom wave sweeping cleanly into the profile body
    final whiteWave = Path()
      ..moveTo(0, h * (0.83 + 0.015 * sinT))
      ..cubicTo(
        w * 0.28,
        h * (0.69 + 0.02 * cosT),
        w * 0.68,
        h * (0.97 - 0.02 * sinT),
        w,
        h * (0.79 + 0.015 * sinT),
      )
      ..lineTo(w, h + 1)
      ..lineTo(0, h + 1)
      ..close();
    canvas.drawPath(whiteWave, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(covariant _PublicProfileWaveBannerPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.orange != orange;
  }
}

class _SpinningDocaLogo extends StatefulWidget {
  const _SpinningDocaLogo({this.size = 32});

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
