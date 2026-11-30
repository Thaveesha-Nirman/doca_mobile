import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/services/feed_search_bridge.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/screens/profile_screen.dart';
import '../../../auth/presentation/screens/public_profile_screen.dart';
import '../../../auth/presentation/widgets/auth_assets.dart';
import '../../data/models/community_post.dart';
import '../widgets/community_post_card.dart';
import '../widgets/share_post_sheet.dart';
import '../widgets/symptom_filter_sheet.dart';
import 'comments_screen.dart';
import 'create_post_screen.dart';
import 'journey_timeline_screen.dart';
import 'post_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  static const Color _feedCanvasColor = Color(0xFFFFFFFF);
  static const Color _searchBorderColor = Color(0xFFE2E0DA);
  static const Color _postDividerColor = Color(0xFFECEAE6);

  static const double _topRowHeight = 40.0;
  static const double _tabsBarHeight = 42.0;
  static const double _headerContentHeight =
      8.0 + _topRowHeight + 6.0 + _tabsBarHeight;
  static const double _drawerSwipeTriggerPx = 26.0;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final PageController _pageController = PageController(initialPage: 0);
  final ScrollController _forYouScrollController = ScrollController();
  final ScrollController _followingScrollController = ScrollController();

  // 1.0 = Entire top section (search + buttons + tabs) visible
  // 0.0 = Entire top section smoothly hidden for the cleanest full-screen feed
  late final AnimationController _headerVisibilityController;

  Timer? _searchDebounce;
  double _lastScrollPixels = 0.0;
  double _scrollDeltaAccumulator = 0.0;
  bool _headerVisible = true;

  // Right-swipe-on-ForYou drawer trigger tracking
  double _rightOverscrollAccumulator = 0.0;
  bool _drawerOpenedThisSwipe = false;
// Separate per-tab cache so swiping between For You & Following is instant
  final Map<String, List<CommunityPost>> _postsByTab = {
    'forYou': [],
    'following': [],
  };
  final Map<String, bool> _loadingByTab = {
    'forYou': true,
    'following': false,
  };
  final Map<String, String?> _errorByTab = {
    'forYou': null,
    'following': null,
  };
  final Set<String> _loadedTabs = <String>{};

  String _selectedTab = 'forYou'; // "forYou" | "following"
  FeedFilterState _filters = const FeedFilterState();
  String _myAlias = 'You';

  bool get _isSearchingOrFiltering =>
      _searchController.text.trim().isNotEmpty || _filters.hasAny;

  ScrollController get _activeScrollController => _selectedTab == 'forYou'
      ? _forYouScrollController
      : _followingScrollController;

  String get _activeSortLabel {
    final effective = _filters.sortBy.isNotEmpty
        ? _filters.sortBy
        : (_searchController.text.trim().isNotEmpty ||
                _filters.symptoms.isNotEmpty ||
                _filters.bodyArea != null)
            ? 'relevance'
            : 'newest';

    switch (effective) {
      case 'relevance':
        return 'Best Match';
      case 'top':
        return 'Most Helpful';
      case 'journeys':
        return 'Most Updates';
      case 'newest':
      default:
        return 'Newest';
    }
  }

  @override
  void initState() {
    super.initState();
    _headerVisibilityController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    );
    FeedSearchBridge.instance.pendingSearchQuery
        .addListener(_handleExternalSearchRequest);
    _loadFeed(tab: 'forYou');
    _loadMyAlias();
  }

  void _handleExternalSearchRequest() {
    final query = FeedSearchBridge.instance.pendingSearchQuery.value;
    if (query == null || query.isEmpty || !mounted) return;

    _searchDebounce?.cancel();
    setState(() {
      _searchController.text = query;
      _selectedTab = 'forYou';
      _headerVisible = true;
    });
    _headerVisibilityController.forward();

    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
    _reloadAfterFilterChange();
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

  @override
  void dispose() {
    FeedSearchBridge.instance.pendingSearchQuery
        .removeListener(_handleExternalSearchRequest);
    _searchDebounce?.cancel();
    _searchController.dispose();
    _pageController.dispose();
    _forYouScrollController.dispose();
    _followingScrollController.dispose();
    _headerVisibilityController.dispose();
    super.dispose();
  }

  // ---- Vertical Scroll -> Smoothly Hide / Reveal Entire Top Section ----

  bool _onFeedVerticalScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }

    final pixels = notification.metrics.pixels;

    // Near top or pulling down to refresh -> keep full header shown
    if (pixels <= 24.0) {
      _scrollDeltaAccumulator = 0.0;
      _setHeaderVisible(true);
      _lastScrollPixels = pixels;
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final delta = pixels - _lastScrollPixels;
      _lastScrollPixels = pixels;

      if (delta.abs() < 0.5) return false;

      if ((delta > 0 && _scrollDeltaAccumulator < 0) ||
          (delta < 0 && _scrollDeltaAccumulator > 0)) {
        _scrollDeltaAccumulator = 0.0;
      }
      _scrollDeltaAccumulator += delta;

      // Scrolling down -> hide entire search bar + buttons + For You / Following
      if (_scrollDeltaAccumulator > 22.0 && pixels > 48.0) {
        _setHeaderVisible(false);
        _scrollDeltaAccumulator = 0.0;
      }
      // Scrolling back up -> slide entire top section right back in
      else if (_scrollDeltaAccumulator < -16.0) {
        _setHeaderVisible(true);
        _scrollDeltaAccumulator = 0.0;
      }
    }

    return false;
  }

  // ---- Horizontal Swipe -> Following (left) or Sidebar Drawer (right on For You) ----

  bool _onHorizontalPageNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.horizontal) {
      return false;
    }

    if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      _rightOverscrollAccumulator = 0.0;
      _drawerOpenedThisSwipe = false;
      return false;
    }

    if (notification is OverscrollNotification &&
        _selectedTab == 'forYou' &&
        !_drawerOpenedThisSwipe &&
        notification.overscroll < 0 &&
        notification.dragDetails != null) {
      _rightOverscrollAccumulator += -notification.overscroll;
      if (_rightOverscrollAccumulator >= _drawerSwipeTriggerPx) {
        _drawerOpenedThisSwipe = true;
        _rightOverscrollAccumulator = 0.0;
        HapticFeedback.lightImpact();
        _scaffoldKey.currentState?.openDrawer();
      }
    }

    return false;
  }

  void _onPageChanged(int pageIndex) {
    final nextTab = pageIndex == 0 ? 'forYou' : 'following';
    if (_selectedTab == nextTab) return;

    HapticFeedback.selectionClick();
    _scrollDeltaAccumulator = 0.0;
    _lastScrollPixels = _activeScrollController.hasClients
        ? _activeScrollController.offset
        : 0.0;
    _setHeaderVisible(true);

    setState(() => _selectedTab = nextTab);

    if (!_loadedTabs.contains(nextTab)) {
      _loadFeed(tab: nextTab);
    }
  }

  void _selectTab(String tabKey) {
    if (_selectedTab == tabKey) {
      _scrollToTop();
      return;
    }
    HapticFeedback.selectionClick();
    final targetPage = tabKey == 'forYou' ? 0 : 1;
    _pageController.animateToPage(
      targetPage,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _setHeaderVisible(bool visible) {
    if (_headerVisible == visible) return;
    _headerVisible = visible;
    _headerVisibilityController.animateTo(
      visible ? 1.0 : 0.0,
      duration: Duration(milliseconds: visible ? 250 : 210),
      curve: visible ? Curves.easeOutCubic : Curves.easeInOutCubic,
    );
  }

  void _scrollToTop() {
    HapticFeedback.selectionClick();
    _setHeaderVisible(true);
    final controller = _activeScrollController;
    if (controller.hasClients) {
      controller.animateTo(
        0.0,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _reloadAfterFilterChange();
    });
  }

  void _reloadAfterFilterChange() {
    _loadedTabs.clear();
    _loadFeed(tab: _selectedTab);
  }

  Future<void> _openFilterSheet() async {
    HapticFeedback.selectionClick();
    final updated = await showSymptomFilterSheet(
      context: context,
      initial: _filters,
    );
    if (updated != null && mounted) {
      setState(() => _filters = updated);
      _reloadAfterFilterChange();
    }
  }

  void _clearAllFilters() {
    HapticFeedback.selectionClick();
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _filters = const FeedFilterState());
    _reloadAfterFilterChange();
  }

  Future<void> _loadFeed({
    String? tab,
    bool isRefresh = false,
  }) async {
    final targetTab = tab ?? _selectedTab;
    final hasExistingPosts = (_postsByTab[targetTab] ?? const []).isNotEmpty;

    if (!isRefresh || !hasExistingPosts) {
      setState(() {
        _loadingByTab[targetTab] = true;
        _errorByTab[targetTab] = null;
      });
    } else {
      _errorByTab[targetTab] = null;
    }

    try {
      final rawList = await ApiService.instance.getPosts(
        tab: targetTab,
        query: _searchController.text.trim(),
        status: _filters.status,
        symptoms: _filters.symptoms,
        bodyArea: _filters.bodyArea,
        hasPhotosOnly: _filters.hasPhotosOnly,
        journeysOnly: _filters.journeysOnly,
        sortBy: _filters.sortBy,
      );
      final fetched = rawList
          .map((item) => CommunityPost.fromJson(item as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() {
        _postsByTab[targetTab] = fetched;
        _loadingByTab[targetTab] = false;
        _errorByTab[targetTab] = null;
        _loadedTabs.add(targetTab);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorByTab[targetTab] = 'Could not load posts: $e';
        _loadingByTab[targetTab] = false;
      });
    }
  }

  void _updatePostAcrossTabs(
    String postId,
    CommunityPost Function(CommunityPost) transform,
  ) {
    setState(() {
      for (final key in _postsByTab.keys) {
        final list = _postsByTab[key];
        if (list == null || list.isEmpty) continue;
        _postsByTab[key] =
            list.map((p) => p.id == postId ? transform(p) : p).toList();
      }
    });
  }

  Future<void> _openCreatePost() async {
    HapticFeedback.lightImpact();
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );

    if (!mounted || created == null) return;
    _loadedTabs.clear();
    await _loadFeed(tab: _selectedTab, isRefresh: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Post published to the community feed!')),
    );
  }

  Future<void> _handleVote(CommunityPost post, String type) async {
    try {
      final res = await ApiService.instance.votePost(post.id, type);
      final fresh = CommunityPost.fromJson(res['post'] as Map<String, dynamic>);
      if (!mounted) return;
      _updatePostAcrossTabs(post.id, (p) => p.withUpdatedPostData(fresh));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Vote failed: $e')),
      );
    }
  }

  Future<void> _handleShare(CommunityPost post) async {
    if (post.isSharedByMe) {
      final confirm = await showRemoveShareDialog(context);
      if (!confirm || !mounted) return;
      try {
        await ApiService.instance.unsharePost(post.id);
        _loadedTabs.clear();
        await _loadFeed(tab: _selectedTab, isRefresh: true);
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
      _loadedTabs.clear();
      await _loadFeed(tab: _selectedTab, isRefresh: true);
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

  Future<void> _handleEdit(CommunityPost post) async {
    if (post.isSharedPost) {
      if (post.shareId == null) return;
      final newCaption = await showSharePostSheet(
        context: context,
        userAlias: _myAlias,
        post: post,
        initialCaption: post.shareCaption,
        isEditing: true,
      );
      if (newCaption == null || !mounted) return;

      try {
        await ApiService.instance.updateShareCaption(post.shareId!, newCaption);
        _loadedTabs.clear();
        await _loadFeed(tab: _selectedTab, isRefresh: true);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Caption updated!')),
        );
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
      _loadedTabs.clear();
      await _loadFeed(tab: _selectedTab, isRefresh: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post updated!')),
      );
    }
  }

  Future<void> _handleDelete(CommunityPost post) async {
    final isShare = post.isSharedPost;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isShare ? 'Delete shared post?' : 'Delete post?'),
        content: Text(
          isShare
              ? 'This removes your shared post from the feed. The original post stays intact.'
              : 'This will permanently delete your post.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      if (isShare) {
        if (post.shareId == null) return;
        await ApiService.instance.deleteShare(post.shareId!);
      } else {
        await ApiService.instance.deletePost(post.id);
      }
      _loadedTabs.clear();
      await _loadFeed(tab: _selectedTab, isRefresh: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isShare ? 'Shared post deleted' : 'Post deleted'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  Future<void> _openOriginalPost(CommunityPost post) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          postId: post.id,
          initialPost: post,
        ),
      ),
    );
    if (changed == true && mounted) {
      _loadedTabs.clear();
      await _loadFeed(tab: _selectedTab, isRefresh: true);
    }
  }

  Future<void> _openComments(CommunityPost post) async {
    final updatedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CommentsScreen(
          post: post,
          onAuthorTap: (uid) => _openUserByUid(uid, 'Profile'),
        ),
      ),
    );
    if (updatedCount != null && mounted) {
      _updatePostAcrossTabs(post.id, (p) => p.copyWith(comments: updatedCount));
    }
  }

  Future<void> _openJourney(CommunityPost post) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => JourneyTimelineScreen(postId: post.id),
      ),
    );
    if (changed == true && mounted) {
      _loadedTabs.clear();
      await _loadFeed(tab: _selectedTab, isRefresh: true);
    }
  }

  void _openUserByUid(String uid, String alias, {bool isMe = false}) {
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

  void _openAuthor(CommunityPost post) {
    _openUserByUid(post.authorUid, post.alias, isMe: post.isOwner);
  }

  void _openSharer(CommunityPost post) {
    if (post.sharedByUid == null) return;
    _openUserByUid(
      post.sharedByUid!,
      post.sharedByAlias ?? 'Profile',
      isMe: post.isSharerMe,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    final fullHeaderHeight = topInset + _headerContentHeight;
    final feedBottomClearance = bottomInset + 108.0;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _feedCanvasColor,
      drawerEdgeDragWidth: 48,
      drawer: _buildSidebarDrawer(),
      body: Stack(
        children: [
          // 1. Pure 120fps swipeable feed pages:
          // Swipe left -> Following | Swipe right on For You -> Sidebar Drawer
          RepaintBoundary(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onHorizontalPageNotification,
              child: PageView(
                controller: _pageController,
                physics: const ClampingScrollPhysics(),
                onPageChanged: _onPageChanged,
                children: [
                  _buildFeedPage(
                    tabKey: 'forYou',
                    controller: _forYouScrollController,
                    topPadding: fullHeaderHeight,
                    bottomPadding: feedBottomClearance,
                  ),
                  _buildFeedPage(
                    tabKey: 'following',
                    controller: _followingScrollController,
                    topPadding: fullHeaderHeight,
                    bottomPadding: feedBottomClearance,
                  ),
                ],
              ),
            ),
          ),

          // 2. Entire top section (search + buttons + For You / Following)
          // Slides completely out of view behind the status bar on scroll down!
          Positioned(
            top: topInset,
            left: 0,
            right: 0,
            child: ClipRect(
              child: _buildSlidingHeaderContent(),
            ),
          ),

          // 3. Clean solid-white status bar cap so posts never clash with system icons
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topInset,
            child: const ColoredBox(color: _feedCanvasColor),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedPage({
    required String tabKey,
    required ScrollController controller,
    required double topPadding,
    required double bottomPadding,
  }) {
    final posts = _postsByTab[tabKey] ?? const [];
    final isLoading = _loadingByTab[tabKey] ?? false;
    final error = _errorByTab[tabKey];
    final showSummary =
        _isSearchingOrFiltering && !isLoading && error == null && posts.isNotEmpty;

    return _DocaPullToRefresh(
      edgeOffset: topPadding,
      onRefresh: () => _loadFeed(tab: tabKey, isRefresh: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onFeedVerticalScroll,
        child: CustomScrollView(
          key: PageStorageKey<String>('home_feed_$tabKey'),
          controller: controller,
          cacheExtent: 850,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(height: topPadding),
            ),
            if (isLoading && posts.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: _SpinningDocaLogo(size: 32),
                ),
              )
            else if (error != null && posts.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        error,
                        style: const TextStyle(color: Colors.redAccent),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextButton(
                        onPressed: () => _loadFeed(tab: tabKey),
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
              )
            else if (posts.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(tabKey),
              )
            else ...[
              if (showSummary)
                SliverToBoxAdapter(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildSearchSummaryStrip(posts.length),
                      const Divider(
                        height: 1,
                        thickness: 0.7,
                        color: _postDividerColor,
                      ),
                    ],
                  ),
                ),
              SliverList.separated(
                itemCount: posts.length,
                separatorBuilder: (_, _) => const Divider(
                  height: 1,
                  thickness: 0.85,
                  color: _postDividerColor,
                ),
                itemBuilder: (_, index) {
                  final post = posts[index];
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
                    matchedTerms: post.matchedTerms,
                    sharedByAlias: post.sharedByAlias,
                    shareCaption: post.shareCaption,
                    canManage: post.isSharedPost ? post.isSharerMe : post.isOwner,
                    onEdit: () => _handleEdit(post),
                    onDelete: () => _handleDelete(post),
                    sharedTimeAgo: post.sharedTimeAgo,
                    onSharerTap: () => _openSharer(post),
                    onOpenOriginalPost: () => _openOriginalPost(post),
                    onAuthorTap: () => _openAuthor(post),
                    onViewJourney: () => _openJourney(post),
                    onUpvote: () => _handleVote(post, 'up'),
                    onDownvote: () => _handleVote(post, 'down'),
                    onComment: () => _openComments(post),
                    onShare: () => _handleShare(post),
                  );
                },
              ),
              SliverToBoxAdapter(
                child: SizedBox(height: bottomPadding),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Entire top header panel (Menu + Pure-White Search Bar + Orange + + Tabs)
  /// translated cleanly off-screen via GPU FractionalTranslation on scroll down.
  Widget _buildSlidingHeaderContent() {
    final headerPanel = Container(
      decoration: const BoxDecoration(
        color: _feedCanvasColor,
        border: Border(
          bottom: BorderSide(
            color: _postDividerColor,
            width: 0.85,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8.0),
          _buildTopRow(),
          const SizedBox(height: 6.0),
          _buildFeedTabs(),
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _headerVisibilityController,
      child: headerPanel,
      builder: (_, child) {
        final v = _headerVisibilityController.value.clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: v < 0.1,
          child: FractionalTranslation(
            translation: Offset(0, -(1.0 - v)),
            child: child,
          ),
        );
      },
    );
  }

  /// Crisp solid-white top row:
  /// [Sidebar Menu]  [Pure-White Compact Search Pill + Filter + Doca Logo]  [Orange +]
  Widget _buildTopRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Row(
        children: [
          // Left: Sidebar Trigger Button
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                _scaffoldKey.currentState?.openDrawer();
              },
              borderRadius: BorderRadius.circular(20),
              child: const SizedBox(
                width: 40,
                height: _topRowHeight,
                child: Icon(
                  Icons.menu_rounded,
                  color: AppColors.textPrimary,
                  size: 24,
                ),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // Center: Uniform pure-white compact search pill (zero gray ends, zero inner box!)
          Expanded(
            child: Container(
              height: 38,
              decoration: BoxDecoration(
                color: _feedCanvasColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _searchBorderColor,
                  width: 1.0,
                ),
              ),
              padding: const EdgeInsets.only(left: 12, right: 7),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) {
                        _searchDebounce?.cancel();
                        _reloadAfterFilterChange();
                      },
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        fillColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        focusColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        hintText: 'Search symptoms...',
                        hintStyle: TextStyle(
                          color:
                              AppColors.textSecondary.withValues(alpha: 0.72),
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _searchDebounce?.cancel();
                        _searchController.clear();
                        setState(() {});
                        _reloadAfterFilterChange();
                      },
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  // Filter Button inside Search Bar
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _openFilterSheet,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 5,
                      ),
                      child: _filters.hasAny
                          ? Badge(
                              backgroundColor: AppColors.primary,
                              label: Text(
                                '${_filters.activeCount}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: const Icon(
                                Icons.tune_rounded,
                                size: 18,
                                color: AppColors.primary,
                              ),
                            )
                          : Icon(
                              Icons.tune_rounded,
                              size: 18,
                              color: AppColors.textSecondary
                                  .withValues(alpha: 0.85),
                            ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 16,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    color: AppColors.textPrimary.withValues(alpha: 0.12),
                  ),
                  // Doca Logo on right corner of Search Bar (tap to scroll top)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _scrollToTop,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image(
                          image: AuthAssets.docaLogo,
                          width: 22,
                          height: 22,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.healing_rounded,
                            size: 20,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 10),

          // Right: Orange Create Post (+) Button
          Material(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
              onTap: _openCreatePost,
              borderRadius: BorderRadius.circular(13),
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Live 1:1 finger-tracked underline synced directly to the horizontal PageView
  Widget _buildFeedTabs() {
    return SizedBox(
      height: _tabsBarHeight,
      child: AnimatedBuilder(
        animation: _pageController,
        builder: (_, _) {
          double page = _selectedTab == 'forYou' ? 0.0 : 1.0;
          if (_pageController.hasClients &&
              _pageController.position.haveDimensions) {
            page = (_pageController.page ?? page).clamp(0.0, 1.0);
          }

          final forYouColor = Color.lerp(
            AppColors.textPrimary,
            AppColors.textSecondary.withValues(alpha: 0.78),
            page,
          )!;
          final followingColor = Color.lerp(
            AppColors.textSecondary.withValues(alpha: 0.78),
            AppColors.textPrimary,
            page,
          )!;

          return Stack(
            children: [
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _selectTab('forYou'),
                      child: Center(
                        child: Text(
                          'For You',
                          style: TextStyle(
                            color: forYouColor,
                            fontWeight: page < 0.5
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontSize: 14,
                            letterSpacing: -0.15,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _selectTab('following'),
                      child: Center(
                        child: Text(
                          'Following',
                          style: TextStyle(
                            color: followingColor,
                            fontWeight: page >= 0.5
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontSize: 14,
                            letterSpacing: -0.15,
                          ),
                        ),
                      ),
                    ),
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
                        width: 58,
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

  Widget _buildSearchSummaryStrip(int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count matching ${count == 1 ? 'post' : 'posts'} · $_activeSortLabel',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          GestureDetector(
            onTap: _clearAllFilters,
            child: const Text(
              'Reset',
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String tabKey) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _isSearchingOrFiltering
                ? Icons.search_off_rounded
                : Icons.forum_outlined,
            size: 38,
            color: AppColors.textSecondary.withValues(alpha: 0.65),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            _isSearchingOrFiltering
                ? 'No posts matched those symptoms or filters.\nTry removing a filter or using simpler keywords.'
                : tabKey == 'following'
                    ? 'No posts or shares from people you follow yet.\nTap a username in For You and hit Follow.'
                    : 'No posts yet. Tap + to share your journey.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          if (_isSearchingOrFiltering) ...[
            const SizedBox(height: AppSpacing.md),
            TextButton(
              onPressed: _clearAllFilters,
              child: const Text(
                'Clear Search & Filters',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSidebarDrawer() {
    const Color ink = Color(0xFF111111);
    const Color inkMuted = Color(0xFF71717A);

    void selectStatus(String? status) {
      HapticFeedback.selectionClick();
      setState(() {
        _filters = status == null
            ? _filters.copyWith(clearStatus: true)
            : _filters.copyWith(status: status);
      });
      Navigator.of(context).pop();
      _reloadAfterFilterChange();
    }

    void togglePhotosOnly() {
      HapticFeedback.selectionClick();
      setState(() {
        _filters = _filters.copyWith(hasPhotosOnly: !_filters.hasPhotosOnly);
      });
      _reloadAfterFilterChange();
    }

    void toggleJourneysOnly() {
      HapticFeedback.selectionClick();
      setState(() {
        _filters = _filters.copyWith(journeysOnly: !_filters.journeysOnly);
      });
      _reloadAfterFilterChange();
    }

    void resetAllFilters() {
      HapticFeedback.selectionClick();
      setState(() => _filters = const FeedFilterState());
      Navigator.of(context).pop();
      _reloadAfterFilterChange();
    }

    return Drawer(
      width: 276,
      elevation: 0,
      backgroundColor: _feedCanvasColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(18)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Minimal brand mark — zero subtitle fluff, zero close X
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Image(
                      image: AuthAssets.docaLogo,
                      width: 26,
                      height: 26,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 26,
                        height: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Doca',
                    style: TextStyle(
                      color: ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                ],
              ),
            ),

            // Pure typographic feed filter list (zero icons, zero gray boxes)
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  _buildDrawerFilterRow(
                    label: 'All posts',
                    selected: _filters.status == null,
                    ink: ink,
                    inkMuted: inkMuted,
                    onTap: () => selectStatus(null),
                  ),
                  _buildDrawerFilterRow(
                    label: 'Just asking',
                    selected: _filters.status == 'Asking',
                    ink: ink,
                    inkMuted: inkMuted,
                    onTap: () => selectStatus('Asking'),
                  ),
                  _buildDrawerFilterRow(
                    label: 'Ongoing',
                    selected: _filters.status == 'Ongoing',
                    ink: ink,
                    inkMuted: inkMuted,
                    onTap: () => selectStatus('Ongoing'),
                  ),
                  _buildDrawerFilterRow(
                    label: 'Healed',
                    selected: _filters.status == 'Healed',
                    ink: ink,
                    inkMuted: inkMuted,
                    onTap: () => selectStatus('Healed'),
                  ),

                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 20, 24, 18),
                    child: Divider(
                      height: 1,
                      thickness: 0.8,
                      color: _postDividerColor,
                    ),
                  ),

                  // Quiet inline toggles (live update without kicking you out)
                  _buildDrawerToggleRow(
                    label: 'Photos only',
                    value: _filters.hasPhotosOnly,
                    ink: ink,
                    inkMuted: inkMuted,
                    onTap: togglePhotosOnly,
                  ),
                  _buildDrawerToggleRow(
                    label: 'Journeys only',
                    value: _filters.journeysOnly,
                    ink: ink,
                    inkMuted: inkMuted,
                    onTap: toggleJourneysOnly,
                  ),

                  if (_filters.hasAny)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: resetAllFilters,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            'Reset filters',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Clean understated bottom action
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
              child: Material(
                color: ink,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).pop();
                    _openCreatePost();
                  },
                  child: const SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add, size: 18, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          'New post',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.15,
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
    );
  }

  Widget _buildDrawerFilterRow({
    required String label,
    required bool selected,
    required Color ink,
    required Color inkMuted,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(
            children: [
              // Razor-clean 3px left accent bar when active
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: 3,
                height: selected ? 20 : 0,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.horizontal(
                    right: Radius.circular(2),
                  ),
                ),
              ),
              const SizedBox(width: 21),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? ink : inkMuted,
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerToggleRow({
    required String label,
    required bool value,
    required Color ink,
    required Color inkMuted,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: value ? ink : inkMuted,
                    fontSize: 15,
                    fontWeight: value ? FontWeight.w600 : FontWeight.w400,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: 38,
                height: 22,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: value ? AppColors.primary : const Color(0xFFE4E4E7),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment:
                    value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 17,
                  height: 17,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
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

/// Reliable 120fps pull-to-refresh wrapper with a spinning Doca logo indicator.
/// Triggers cleanly with BouncingScrollPhysics or ClampingScrollPhysics and
/// repaints ONLY the 42x42 badge while pulling (zero feed list rebuilds).
class _DocaPullToRefresh extends StatefulWidget {
  const _DocaPullToRefresh({
    required this.edgeOffset,
    required this.onRefresh,
    required this.child,
  });

  final double edgeOffset;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<_DocaPullToRefresh> createState() => _DocaPullToRefreshState();
}

class _DocaPullToRefreshState extends State<_DocaPullToRefresh>
    with SingleTickerProviderStateMixin {
  static const double _triggerDistancePx = 68.0;
  static const double _maxVisualPullPx = 110.0;

  late final AnimationController _spinController;
  final ValueNotifier<double> _pullPx = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _isRefreshing = ValueNotifier<bool>(false);

  bool _isDragging = false;
  bool _isArmed = false;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
  }

  @override
  void dispose() {
    _spinController.dispose();
    _pullPx.dispose();
    _isRefreshing.dispose();
    super.dispose();
  }

  void _updatePull(double nextPx) {
    final clamped = nextPx.clamp(0.0, _maxVisualPullPx);
    if ((clamped - _pullPx.value).abs() > 0.25) {
      _pullPx.value = clamped;
    }

    final armedNow = clamped >= _triggerDistancePx;
    if (armedNow && !_isArmed) {
      _isArmed = true;
      HapticFeedback.mediumImpact();
    } else if (!armedNow && _isArmed) {
      _isArmed = false;
    }
  }

  void _handleRelease() {
    if (_isArmed && !_isRefreshing.value) {
      _triggerRefresh();
    } else if (!_isRefreshing.value) {
      _isArmed = false;
      _pullPx.value = 0.0;
    }
  }

  Future<void> _triggerRefresh() async {
    _isArmed = false;
    _isRefreshing.value = true;
    _spinController.repeat();

    final sw = Stopwatch()..start();
    try {
      await widget.onRefresh();
    } finally {
      final remainingMs = 480 - sw.elapsedMilliseconds;
      if (remainingMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: remainingMs));
      }
      if (mounted) {
        _spinController.stop();
        _isRefreshing.value = false;
        _pullPx.value = 0.0;
      }
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _isDragging = true;
      }
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) {
        _isDragging = true;
        if (!_isRefreshing.value) {
          final neg = notification.metrics.pixels < 0
              ? -notification.metrics.pixels
              : 0.0;
          _updatePull(neg);
        }
      } else if (_isDragging) {
        // Finger just lifted -> trigger refresh immediately without waiting for bounce end
        _isDragging = false;
        _handleRelease();
      }
      return false;
    }

    if (notification is OverscrollNotification) {
      if (notification.dragDetails != null &&
          notification.overscroll < 0 &&
          !_isRefreshing.value) {
        _isDragging = true;
        _updatePull(_pullPx.value + (-notification.overscroll * 0.55));
      }
      return false;
    }

    if (notification is ScrollEndNotification) {
      if (_isDragging) {
        _isDragging = false;
        _handleRelease();
      } else if (!_isRefreshing.value && _pullPx.value > 0.0) {
        _pullPx.value = 0.0;
      }
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: widget.child,
        ),

        // Floating Spinning Doca Logo Badge (drops right below header on pull)
        Positioned(
          top: widget.edgeOffset + 10.0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                _pullPx,
                _isRefreshing,
                _spinController,
              ]),
              builder: (_, child) {
                final refreshing = _isRefreshing.value;
                final pull = _pullPx.value;

                if (!refreshing && pull < 4.0) {
                  return const SizedBox.shrink();
                }

                final progress = (pull / _triggerDistancePx).clamp(0.0, 1.0);
                final opacity =
                    refreshing ? 1.0 : ((progress - 0.1) / 0.55).clamp(0.0, 1.0);
                final scale = refreshing
                    ? 1.0
                    : lerpDouble(
                        0.55,
                        1.0,
                        Curves.easeOutBack.transform(progress),
                      )!
                        .clamp(0.55, 1.06);
                final dropY = refreshing ? 6.0 : lerpDouble(-18.0, 12.0, progress)!;
                final angle = refreshing
                    ? _spinController.value * 2.0 * math.pi
                    : progress * 1.65 * math.pi;

                return Center(
                  child: Transform.translate(
                    offset: Offset(0, dropY),
                    child: Opacity(
                      opacity: opacity,
                      child: Transform.scale(
                        scale: scale,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFEAE7E1),
                              width: 0.9,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Transform.rotate(
                            angle: angle,
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image(
                  image: AuthAssets.docaLogo,
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.healing_rounded,
                    size: 22,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Smooth spinning Doca logo used during initial empty feed loading.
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
