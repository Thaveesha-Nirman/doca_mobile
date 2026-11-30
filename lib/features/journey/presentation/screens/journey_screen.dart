import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/screens/profile_screen.dart';
import '../../../auth/presentation/screens/public_profile_screen.dart';
import '../../../auth/presentation/widgets/auth_assets.dart';
import '../../../home/data/models/community_post.dart';
import '../../../home/presentation/screens/comments_screen.dart';
import '../../../home/presentation/screens/create_post_screen.dart';
import '../../../home/presentation/screens/journey_timeline_screen.dart';
import '../../../home/presentation/screens/post_detail_screen.dart';
import '../../../home/presentation/widgets/full_screen_photo_viewer.dart';

class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  static const Color _bg = Color(0xFFFFFFFF);
  static const Color _surfaceSoft = Color(0xFFF4F4F5);
  static const Color _hairline = Color(0xFFEFEFEF);
  static const Color _ink = Color(0xFF111111);
  static const Color _inkSecondary = Color(0xFF52525B);
  static const Color _inkTertiary = Color(0xFF8E8E93);
  static const double _tabBarHeight = 42.0;

  static const List<(Color bg, Color fg)> _avatarTones = [
    (Color(0xFFF2F0EC), Color(0xFF3F3A34)),
    (Color(0xFFEEF2F6), Color(0xFF2C3E50)),
    (Color(0xFFF5EFEA), Color(0xFF6B3E26)),
    (Color(0xFFEEF4F1), Color(0xFF264E3D)),
    (Color(0xFFF2F0F6), Color(0xFF473A5C)),
    (Color(0xFFF6EFF1), Color(0xFF633243)),
  ];

  final PageController _pageController = PageController(initialPage: 0);
  final ScrollController _myScrollController = ScrollController();
  final ScrollController _sharedScrollController = ScrollController();

  final Map<String, List<Uint8List>> _decodedPhotoCache = {};
  final Set<String> _revealedSensitiveIds = <String>{};

  int _selectedTab = 0; // 0 = My Journeys, 1 = Shared
  String _statusFilter = 'All'; // All | Ongoing | Healed | Asking

  UserProfile? _profile;
  List<CommunityPost> _myJourneys = [];
  List<CommunityPost> _sharedJourneys = [];
  bool _isLoading = true;
  String? _error;

  List<CommunityPost> get _filteredMyJourneys {
    if (_statusFilter == 'All') return _myJourneys;
    return _myJourneys.where((p) => p.status == _statusFilter).toList();
  }

  int get _ongoingCount =>
      _myJourneys.where((p) => p.status == 'Ongoing').length;

  int get _healedCount =>
      _myJourneys.where((p) => p.status == 'Healed').length;

  @override
  void initState() {
    super.initState();
    _loadData(showLoader: true);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _myScrollController.dispose();
    _sharedScrollController.dispose();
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

  Color _statusDotColor(String status) {
    switch (status) {
      case 'Healed':
        return const Color(0xFF16A34A);
      case 'Ongoing':
        return const Color(0xFFD97706);
      default:
        return AppColors.primary;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'Healed':
        return 'Healed';
      case 'Ongoing':
        return 'Ongoing';
      default:
        return 'Asking';
    }
  }

  List<Uint8List> _photosFor(CommunityPost post) {
    if (post.images.isEmpty) return const <Uint8List>[];
    final cached = _decodedPhotoCache[post.id];
    if (cached != null && cached.length == post.images.length) {
      return cached;
    }
    final decoded = <Uint8List>[];
    for (final raw in post.images) {
      try {
        final commaIdx = raw.indexOf(',');
        final clean = commaIdx != -1 ? raw.substring(commaIdx + 1) : raw;
        decoded.add(base64Decode(clean.trim()));
      } catch (_) {}
    }
    _decodedPhotoCache[post.id] = decoded;
    return decoded;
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
        ApiService.instance.getMyProfile(),
        ApiService.instance.getMyPosts(),
        ApiService.instance.getSharedPosts(),
      ]);

      final profileRes = results[0] as Map<String, dynamic>;
      final myRaw = results[1] as List<dynamic>;
      final sharedRaw = results[2] as List<dynamic>;

      final myList = myRaw
          .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
          .toList();
      final sharedList = sharedRaw
          .map((e) => CommunityPost.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      _decodedPhotoCache.clear();
      setState(() {
        _profile =
            UserProfile.fromJson(profileRes['user'] as Map<String, dynamic>);
        _myJourneys = myList;
        _sharedJourneys = sharedList;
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

  void _scrollActiveTabToTop() {
    final controller =
        _selectedTab == 0 ? _myScrollController : _sharedScrollController;
    if (controller.hasClients) {
      controller.animateTo(
        0.0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _selectTab(int idx) {
    if (_selectedTab == idx) {
      HapticFeedback.selectionClick();
      _scrollActiveTabToTop();
      return;
    }
    HapticFeedback.selectionClick();
    _pageController.animateToPage(
      idx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int idx) {
    if (_selectedTab != idx) {
      HapticFeedback.selectionClick();
      setState(() => _selectedTab = idx);
    }
  }

  // ---- Real Navigation Handlers ----

  void _openPersonProfile(String uid, String alias, {bool isOwner = false}) {
    HapticFeedback.selectionClick();
    if (isOwner || (uid.isNotEmpty && uid == _profile?.uid)) {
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

  Future<void> _openPostDetail(CommunityPost post) async {
    HapticFeedback.selectionClick();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          postId: post.id,
          initialPost: post,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(showLoader: false);
    }
  }

  Future<void> _openJourneyTimeline(CommunityPost post) async {
    HapticFeedback.selectionClick();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => JourneyTimelineScreen(postId: post.id),
      ),
    );
    if (changed == true && mounted) {
      await _loadData(showLoader: false);
    }
  }

  Future<void> _openCreateJourney({CommunityPost? parentPost}) async {
    HapticFeedback.lightImpact();
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(parentPost: parentPost),
      ),
    );
    if (created != null && mounted) {
      await _loadData(showLoader: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            parentPost != null
                ? 'Update linked to your journey!'
                : 'New journey published!',
          ),
        ),
      );
    }
  }

  Future<void> _openComments(CommunityPost post) async {
    HapticFeedback.selectionClick();
    final updatedCount = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => CommentsScreen(
          post: post,
          onAuthorTap: (uid) => _openPersonProfile(uid, 'Profile'),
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
      _sharedJourneys = _sharedJourneys
          .map((p) => p.id == postId ? transform(p) : p)
          .toList();
    });
  }

  /// Instant 0ms optimistic upvote with server sync & rollback
  Future<void> _toggleUpvote(CommunityPost post) async {
    HapticFeedback.lightImpact();
    final prevVote = post.userVote;
    final prevCount = post.votes;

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

    _updatePostAcrossLists(
      post.id,
      (p) => p.copyWith(
        votes: p.votes + delta,
        userVote: nextVote,
        clearUserVote: nextVote == null,
      ),
    );

    try {
      final res = await ApiService.instance.votePost(post.id, 'up');
      final updated =
          CommunityPost.fromJson(res['post'] as Map<String, dynamic>);
      if (!mounted) return;
      _updatePostAcrossLists(post.id, (p) => p.withUpdatedPostData(updated));
    } catch (_) {
      if (!mounted) return;
      _updatePostAcrossLists(
        post.id,
        (p) => p.copyWith(
          votes: prevCount,
          userVote: prevVote,
          clearUserVote: prevVote == null,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final bottomClearance = bottomInset + 108.0;

    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        children: [
          // 1. Minimal Editorial Top Header + Sliding Tabs
          Container(
            color: _bg,
            padding: EdgeInsets.only(top: topInset + 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      const Text(
                        'Journeys',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.7,
                        ),
                      ),
                      const Spacer(),
                      Material(
                        color: _ink,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => _openCreateJourney(),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add, size: 16, color: Colors.white),
                                SizedBox(width: 4),
                                Text(
                                  'New',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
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
                ),

                // Subtle inline summary line (zero boxed stat cards)
                if (!_isLoading && _error == null && _myJourneys.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 4),
                    child: Text(
                      '${_myJourneys.length} ${_myJourneys.length == 1 ? 'journey' : 'journeys'}'
                      '${_ongoingCount > 0 ? '  ·  $_ongoingCount ongoing' : ''}'
                      '${_healedCount > 0 ? '  ·  $_healedCount healed' : ''}',
                      style: const TextStyle(
                        color: _inkTertiary,
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 6),

                _buildSlidingTabs(),
              ],
            ),
          ),

          // 2. Swipeable Body
          Expanded(
            child: _isLoading
                ? const Center(child: _SpinningDocaLogo(size: 30))
                : _error != null
                    ? _buildErrorState()
                    : PageView(
                        controller: _pageController,
                        physics: const BouncingScrollPhysics(),
                        onPageChanged: _onPageChanged,
                        children: [
                          _JourneyPullToRefresh(
                            onRefresh: () => _loadData(showLoader: false),
                            child: _buildMyJourneysTab(bottomClearance),
                          ),
                          _JourneyPullToRefresh(
                            onRefresh: () => _loadData(showLoader: false),
                            child: _buildSharedJourneysTab(bottomClearance),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlidingTabs() {
    return Container(
      height: _tabBarHeight,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _hairline, width: 1.0)),
      ),
      child: AnimatedBuilder(
        animation: _pageController,
        builder: (_, _) {
          double page = _selectedTab.toDouble();
          if (_pageController.hasClients &&
              _pageController.position.haveDimensions) {
            page = (_pageController.page ?? page).clamp(0.0, 1.0);
          }

          final mineColor = Color.lerp(_ink, _inkTertiary, page)!;
          final sharedColor = Color.lerp(_inkTertiary, _ink, page)!;

          return Stack(
            children: [
              Row(
                children: [
                  _buildTabItem(
                    label: 'My journeys',
                    count: _myJourneys.length,
                    color: mineColor,
                    active: page < 0.5,
                    onTap: () => _selectTab(0),
                  ),
                  _buildTabItem(
                    label: 'Shared',
                    count: _sharedJourneys.length,
                    color: sharedColor,
                    active: page >= 0.5,
                    onTap: () => _selectTab(1),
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
                        width: 72,
                        height: 2.2,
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
    required bool active,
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
                  fontSize: 14.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: -0.2,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: TextStyle(
                    color: active
                        ? AppColors.primary
                        : _inkTertiary.withValues(alpha: 0.75),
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
    );
  }

  // ---- TAB 1: MY JOURNEYS ----

  Widget _buildMyJourneysTab(double bottomClearance) {
    if (_myJourneys.isEmpty) {
      return ListView(
        key: const PageStorageKey<String>('journeys_mine_empty'),
        controller: _myScrollController,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(32, 92, 32, bottomClearance),
        children: [
          Icon(
            Icons.timeline_rounded,
            size: 36,
            color: _inkTertiary.withValues(alpha: 0.65),
          ),
          const SizedBox(height: 12),
          const Text(
            'No journeys yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Start a post to track symptoms, log progress updates over time, and get community support.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _inkTertiary,
              fontSize: 13.5,
              height: 1.48,
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: Material(
              color: _ink,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _openCreateJourney(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Text(
                    'Start your first journey',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final filtered = _filteredMyJourneys;

    return CustomScrollView(
      key: const PageStorageKey<String>('journeys_mine_list'),
      controller: _myScrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // Minimal monochrome status filter strip
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              children: [
                _buildStatusChip('All', 'All'),
                const SizedBox(width: 8),
                _buildStatusChip('Ongoing', 'Ongoing'),
                const SizedBox(width: 8),
                _buildStatusChip('Healed', 'Healed'),
                const SizedBox(width: 8),
                _buildStatusChip('Asking', 'Just asking'),
              ],
            ),
          ),
        ),

        if (filtered.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(32, 64, 32, bottomClearance),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'No ${_statusLabel(_statusFilter).toLowerCase()} journeys',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _statusFilter = 'All');
                    },
                    child: const Text(
                      'Show all journeys',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.only(bottom: bottomClearance),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const Divider(
                height: 1,
                thickness: 0.8,
                color: _hairline,
              ),
              itemBuilder: (_, idx) => _buildJourneyItem(
                filtered[idx],
                isMineTab: true,
              ),
            ),
          ),
      ],
    );
  }

  // ---- TAB 2: SHARED JOURNEYS (Other People's Posts & Profiles) ----

  Widget _buildSharedJourneysTab(double bottomClearance) {
    if (_sharedJourneys.isEmpty) {
      return ListView(
        key: const PageStorageKey<String>('journeys_shared_empty'),
        controller: _sharedScrollController,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(32, 92, 32, bottomClearance),
        children: [
          Icon(
            Icons.repeat_rounded,
            size: 36,
            color: _inkTertiary.withValues(alpha: 0.65),
          ),
          const SizedBox(height: 12),
          const Text(
            'No shared journeys yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Journeys you share from the community feed will appear here for quick access.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _inkTertiary,
              fontSize: 13.5,
              height: 1.48,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      key: const PageStorageKey<String>('journeys_shared_list'),
      controller: _sharedScrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: EdgeInsets.only(top: 4, bottom: bottomClearance),
      itemCount: _sharedJourneys.length,
      separatorBuilder: (_, _) => const Divider(
        height: 1,
        thickness: 0.8,
        color: _hairline,
      ),
      itemBuilder: (_, idx) => _buildJourneyItem(
        _sharedJourneys[idx],
        isMineTab: false,
      ),
    );
  }

  Widget _buildStatusChip(String value, String label) {
    final selected = _statusFilter == value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (selected) return;
        HapticFeedback.selectionClick();
        setState(() => _statusFilter = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? _ink : _surfaceSoft,
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : _inkSecondary,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            letterSpacing: -0.1,
          ),
        ),
      ),
    );
  }

  /// Borderless editorial journey entry with working taps on author, post, timeline, photos & actions
  Widget _buildJourneyItem(
    CommunityPost post, {
    required bool isMineTab,
  }) {
    final (avatarBg, avatarFg) = _avatarToneFor(post.alias);
    final statusColor = _statusDotColor(post.status);
    final photos = _photosFor(post);
    final isSensitiveHidden =
        post.isSensitive && !_revealedSensitiveIds.contains(post.id);
    final isUpvoted = post.userVote == 'up';
    final hasTimelineSteps = post.journeyCount > 1;

    return Material(
      color: _bg,
      child: InkWell(
        onTap: () => _openPostDetail(post),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Author Row (Tapping avatar or alias opens that person's profile!)
              Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openPersonProfile(
                      post.authorUid,
                      post.alias,
                      isOwner: post.isOwner,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: avatarBg,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _initialFor(post.alias),
                            style: TextStyle(
                              color: avatarFg,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          post.alias,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '·  ${post.timeAgo}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _inkTertiary,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  // Clean status dot + text (no heavy pill border)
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
                      const SizedBox(width: 5),
                      Text(
                        _statusLabel(post.status),
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // 2. Post Title & Body Excerpt (Taps through to PostDetailScreen)
              Text(
                post.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 1.28,
                  letterSpacing: -0.3,
                ),
              ),
              if (post.body.trim().isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  post.body.trim(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _inkSecondary,
                    fontSize: 14,
                    height: 1.46,
                  ),
                ),
              ],

              // 3. Optional Photo Strip (Pinch-to-zoom viewer + Sensitive Guard)
              if (photos.isNotEmpty) ...[
                const SizedBox(height: 11),
                if (isSensitiveHidden)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _revealedSensitiveIds.add(post.id));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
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
                                  ? 'Sensitive photos (${photos.length}) · Tap to reveal'
                                  : 'Sensitive photo · Tap to reveal',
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
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: photos.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, photoIdx) => GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          FullScreenPhotoViewer.open(
                            context,
                            photos: photos,
                            initialIndex: photoIdx,
                          );
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            photos[photoIdx],
                            width: 92,
                            height: 92,
                            cacheWidth: 280,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],

              const SizedBox(height: 12),

              // 4. Clean Action Footer: Timeline + Add Update + Votes + Comments
              Row(
                children: [
                  // Open Full Journey Timeline
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openJourneyTimeline(post),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        color: _surfaceSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.timeline_rounded,
                            size: 14.5,
                            color: _ink,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            hasTimelineSteps
                                ? 'Timeline · ${post.journeyCount}'
                                : 'Timeline',
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Owner quick action: + Update linked directly to this journey
                  if (isMineTab && post.isOwner) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openCreateJourney(parentPost: post),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.add_rounded,
                              size: 15,
                              color: AppColors.primary,
                            ),
                            SizedBox(width: 2),
                            Text(
                              'Update',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  const Spacer(),

                  // Instant Upvote
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _toggleUpvote(post),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.arrow_upward_rounded,
                            size: 16,
                            color: isUpvoted ? AppColors.primary : _inkTertiary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${post.votes}',
                            style: TextStyle(
                              color:
                                  isUpvoted ? AppColors.primary : _inkSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Comments
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openComments(post),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.mode_comment_outlined,
                            size: 15,
                            color: _inkTertiary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${post.comments}',
                            style: const TextStyle(
                              color: _inkSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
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
}

/// Spinning Doca logo pull-to-refresh matching Home & Inbox
class _JourneyPullToRefresh extends StatefulWidget {
  const _JourneyPullToRefresh({
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<_JourneyPullToRefresh> createState() => _JourneyPullToRefreshState();
}

class _JourneyPullToRefreshState extends State<_JourneyPullToRefresh>
    with SingleTickerProviderStateMixin {
  static const double _triggerDistancePx = 68.0;
  static const double _maxVisualPullPx = 108.0;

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
      final remainingMs = 440 - sw.elapsedMilliseconds;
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
      if (notification.dragDetails != null) _isDragging = true;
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
        Positioned(
          top: 10.0,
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
                final dropY =
                    refreshing ? 4.0 : lerpDouble(-18.0, 10.0, progress)!;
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
                          width: 38,
                          height: 38,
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
        ),
      ],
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
