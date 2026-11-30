import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../home/data/models/community_post.dart';
import '../../../home/presentation/screens/comments_screen.dart';
import '../../../home/presentation/screens/create_post_screen.dart';
import '../../../home/presentation/screens/journey_timeline_screen.dart';
import '../../../home/presentation/screens/post_detail_screen.dart';
import '../../../home/presentation/widgets/community_post_card.dart';
import '../../../home/presentation/widgets/share_post_sheet.dart';
import '../widgets/auth_assets.dart';
import 'auth_welcome_screen.dart';
import 'edit_profile_screen.dart';
import 'public_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with TickerProviderStateMixin {
  static const Color _canvasColor = Color(0xFFFFFFFF);
  static const Color _surfaceSubtle = Color(0xFFFAF9F7);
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
  List<CommunityPost> _myJourneys = [];
  List<CommunityPost> _sharedPosts = [];
  bool _isLoading = true;
  bool _isLoggingOut = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6200),
    )..repeat();
    _loadAll(showLoader: true);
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

  Future<void> _loadAll({bool showLoader = false}) async {
    if (showLoader) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final results = await Future.wait<dynamic>([
        ApiService.instance.getMyProfile(),
        ApiService.instance.getMyPosts(),
        ApiService.instance.getSharedPosts(),
      ]);

      final profileRes = results[0] as Map<String, dynamic>;
      final journeysRaw = results[1] as List<dynamic>;
      final sharedRaw = results[2] as List<dynamic>;

      if (!mounted) return;
      setState(() {
        _profile =
            UserProfile.fromJson(profileRes['user'] as Map<String, dynamic>);
        _myJourneys = journeysRaw
            .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
            .toList();
        _sharedPosts = sharedRaw
            .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
            .toList();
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

  Future<void> _openSettings() async {
    if (_profile == null) return;
    HapticFeedback.selectionClick();
    final updated = await Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(profile: _profile!),
      ),
    );
    if (updated != null && mounted) {
      await _loadAll(showLoader: false);
    }
  }

  Future<void> _openCreateNewPost() async {
    HapticFeedback.lightImpact();
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );
    if (created != null && mounted) {
      await _loadAll(showLoader: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post published to the community feed!')),
      );
    }
  }

  Future<void> _openOriginalPost(CommunityPost post) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(postId: post.id, initialPost: post),
      ),
    );
    if (changed == true && mounted) {
      await _loadAll(showLoader: false);
    }
  }

  Future<void> _addJourneyUpdate(CommunityPost post) async {
    HapticFeedback.lightImpact();
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(parentPost: post),
      ),
    );
    if (created != null && mounted) {
      await _loadAll(showLoader: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Journey update added and linked!')),
      );
    }
  }

  Future<void> _openJourney(CommunityPost post, {bool editMode = false}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => JourneyTimelineScreen(
          postId: post.id,
          editMode: editMode,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadAll(showLoader: false);
    }
  }

  Future<void> _openComments(CommunityPost post) async {
    final updatedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CommentsScreen(
          post: post,
          onAuthorTap: (uid) {
            if (uid.isEmpty || uid == _profile?.uid) return;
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
      _myJourneys =
          _myJourneys.map((p) => p.id == postId ? transform(p) : p).toList();
      _sharedPosts =
          _sharedPosts.map((p) => p.id == postId ? transform(p) : p).toList();
    });
  }

  /// Instant 0ms optimistic voting with clean backend sync & error rollback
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
        await _loadAll(showLoader: false);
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
      userAlias: _profile?.alias ?? 'You',
      post: post,
    );
    if (caption == null || !mounted) return;
    try {
      await ApiService.instance.toggleSharePost(post.id, caption: caption);
      await _loadAll(showLoader: false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Share failed: $e')),
      );
    }
  }

  Future<void> _handleEdit(CommunityPost post, bool isShareTab) async {
    if (isShareTab) {
      final shareId = post.shareId ?? 'legacy_${post.id}';
      final newCaption = await showSharePostSheet(
        context: context,
        userAlias: _profile?.alias ?? 'You',
        post: post,
        initialCaption: post.shareCaption,
        isEditing: true,
      );
      if (newCaption == null || !mounted) return;
      try {
        await ApiService.instance.updateShareCaption(shareId, newCaption);
        await _loadAll(showLoader: false);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update failed: $e')),
        );
      }
      return;
    }

    final updated = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(editingPost: post),
      ),
    );
    if (updated != null && mounted) {
      await _loadAll(showLoader: false);
    }
  }

  Future<void> _handleDelete(CommunityPost post, bool isShareTab) async {
    HapticFeedback.selectionClick();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _canvasColor,
        title: Text(
          isShareTab ? 'Delete shared post?' : 'Delete post?',
          style: const TextStyle(
            color: _inkPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        content: Text(
          isShareTab
              ? 'Remove this shared post from your profile and feed?'
              : 'Permanently delete this post from your journey?',
          style: const TextStyle(color: _inkMuted, fontSize: 13.5, height: 1.45),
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
      if (isShareTab) {
        final shareId = post.shareId ?? 'legacy_${post.id}';
        await ApiService.instance.deleteShare(shareId);
      } else {
        await ApiService.instance.deletePost(post.id);
      }
      await _loadAll(showLoader: false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    HapticFeedback.selectionClick();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _canvasColor,
        title: const Text(
          'Log out?',
          style: TextStyle(
            color: _inkPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        content: const Text(
          'You will stop receiving notifications on this device until you sign back in.',
          style: TextStyle(color: _inkMuted, fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: _inkMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Log Out',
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

    setState(() => _isLoggingOut = true);
    try {
      await PushNotificationService.instance.unregisterToken();
      await AuthService.instance.signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthWelcomeScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoggingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final canPop = Navigator.of(context).canPop();
    final bottomClearance = bottomInset + (canPop ? 32.0 : 108.0);

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: _canvasColor,
        body: Center(child: _SpinningDocaLogo(size: 32)),
      );
    }

    if (_error != null || _profile == null) {
      return Scaffold(
        backgroundColor: _canvasColor,
        body: SafeArea(
          child: Center(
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
                    onPressed: () => _loadAll(showLoader: true),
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
        onRefresh: () => _loadAll(showLoader: false),
        child: NestedScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              // 1. Collapsing Auth-Style Orange Wave Banner -> Crisp White Sticky Top Bar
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
                      canPop: canPop,
                    );
                  },
                ),
              ),

              // 2. Editorial Profile Identity, Bio & Unified Stat Strip
              SliverToBoxAdapter(
                child: _buildIdentitySection(user),
              ),

              // 3. Pinned Swipeable Tab Bar (1:1 finger-tracked orange underline)
              SliverPersistentHeader(
                pinned: true,
                delegate: _ProfileStickyTabsDelegate(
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
                posts: _myJourneys,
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
    required bool canPop,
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
                painter: _ProfileWaveBannerPainter(
                  progress: _waveController.value,
                  orange: AppColors.primary,
                ),
              );
            },
          ),
        ),

        // Smooth fade to pure solid white when collapsed into the sticky top bar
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

        // Top Bar Controls (Back if pushed | Collapsed Alias | Settings + Logout)
        Positioned(
          top: topInset,
          left: 12,
          right: 12,
          height: _toolbarHeight,
          child: Row(
            children: [
              if (canPop) ...[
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
              ],

              // Collapsed mini avatar + alias (glides in smoothly when scrolled)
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

              const SizedBox(width: 8),

              // Settings / Edit button
              _topCircleAction(
                bg: buttonBg,
                icon: Icons.settings_outlined,
                iconColor: iconColor,
                iconSize: 20,
                tooltip: 'Settings & Edit Profile',
                onTap: _openSettings,
              ),

              const SizedBox(width: 8),

              // Log Out button
              _topCircleAction(
                bg: buttonBg,
                icon: Icons.logout_rounded,
                iconColor: Color.lerp(
                  Colors.white,
                  Colors.redAccent,
                  whiteOverlayAlpha,
                )!,
                iconSize: 19,
                tooltip: 'Log Out',
                isBusy: _isLoggingOut,
                onTap: _isLoggingOut ? null : _logout,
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
    bool isBusy = false,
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
              child: isBusy
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: iconColor,
                      ),
                    )
                  : Icon(icon, color: iconColor, size: iconSize),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIdentitySection(UserProfile user) {
    final avatarColor = _avatarColorFor(user.alias);

    final metaParts = <String>[
      'Anonymous',
      if (user.gender.trim().isNotEmpty) user.gender.trim(),
      if (user.age != null) '${user.age} yrs',
    ];

    return Container(
      color: _canvasColor,
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Signature Avatar + Right-Aligned Action Pills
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

              // Edit Profile Pill
              Material(
                color: const Color(0xFFF6F5F2),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _openSettings,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8.5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFE6E3DD),
                        width: 0.9,
                      ),
                    ),
                    child: const Text(
                      'Edit Profile',
                      style: TextStyle(
                        color: _inkPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Orange + New Post Pill
              Material(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _openCreateNewPost,
                  borderRadius: BorderRadius.circular(20),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8.5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 16, color: Colors.white),
                        SizedBox(width: 3),
                        Text(
                          'Post',
                          style: TextStyle(
                            color: Colors.white,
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
            ],
          ),

          const SizedBox(height: 14),

          // 2. Alias + Clean Dot-Separated Meta Line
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

          // 3. Bio (or short & cute tap-to-add cue)
          const SizedBox(height: 8),
          if (user.bio.trim().isNotEmpty)
            Text(
              user.bio.trim(),
              style: const TextStyle(
                color: _inkBody,
                fontSize: 14,
                height: 1.48,
                fontWeight: FontWeight.w400,
              ),
            )
          else
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openSettings,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '+ Add a little bio ',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ),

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
                value: '${_myJourneys.length}',
                label: _myJourneys.length == 1 ? 'Journey' : 'Journeys',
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
                    label: 'My Journeys',
                    count: _myJourneys.length,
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
          isShareTab ? 'profile_shared_empty' : 'profile_journeys_empty',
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
                ? 'Helpful posts you share from the community feed will appear here.'
                : 'Share a symptom question or start tracking a recovery timeline anonymously.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _inkMuted,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
          if (!isShareTab) ...[
            const SizedBox(height: 18),
            Center(
              child: GestureDetector(
                onTap: _openCreateNewPost,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.28),
                      width: 0.9,
                    ),
                  ),
                  child: const Text(
                    '+ Create First Post',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    return ListView.separated(
      key: PageStorageKey<String>(
        isShareTab ? 'profile_shared_list' : 'profile_journeys_list',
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
          canManage: true,
          onEdit: () => _handleEdit(post, isShareTab),
          onDelete: () => _handleDelete(post, isShareTab),
          onOpenOriginalPost: () => _openOriginalPost(post),
          showOwnerJourneyActions: !isShareTab,
          onAuthorTap: post.isOwner
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PublicProfileScreen(
                        uid: post.authorUid,
                        initialAlias: post.alias,
                      ),
                    ),
                  );
                },
          onViewJourney: () => _openJourney(post),
          onAddJourney: () => _addJourneyUpdate(post),
          onEditJourney: () => _openJourney(post, editMode: true),
          onUpvote: () => _vote(post, 'up'),
          onDownvote: () => _vote(post, 'down'),
          onComment: () => _openComments(post),
          onShare: () => _share(post),
        );
      },
    );
  }
}

class _ProfileStickyTabsDelegate extends SliverPersistentHeaderDelegate {
  const _ProfileStickyTabsDelegate({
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
  bool shouldRebuild(covariant _ProfileStickyTabsDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.child != child;
  }
}

/// Auth-matched solid vibrant orange banner with gentle floating orbs, contour
/// lines, and a crisp white wave sweep merging seamlessly into the white body.
class _ProfileWaveBannerPainter extends CustomPainter {
  const _ProfileWaveBannerPainter({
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

    // 2. Soft breathing translucent white orbs (matching Auth & Sensitive Shield)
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

    // 3. Delicate flowing white contour line across the orange wave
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
        h * (0.79 + 0.015 * cosT),
      )
      ..lineTo(w, h + 1)
      ..lineTo(0, h + 1)
      ..close();
    canvas.drawPath(whiteWave, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(covariant _ProfileWaveBannerPainter oldDelegate) {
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
