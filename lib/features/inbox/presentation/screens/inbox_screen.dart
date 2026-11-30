import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/screens/public_profile_screen.dart';
import '../../../auth/presentation/widgets/auth_assets.dart';
import '../../../home/presentation/screens/post_detail_screen.dart';
import 'chat_screen.dart';

enum _NotifFilter { all, requests, replies, activity, follows }

/// Displays conversations, message requests, and notifications.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  static const Color _bg = Color(0xFFFFFFFF);
  static const Color _surfaceSoft = Color(0xFFF4F4F5);
  static const Color _hairline = Color(0xFFEFEFEF);
  static const Color _ink = Color(0xFF111111);
  static const Color _inkSecondary = Color(0xFF52525B);
  static const Color _inkTertiary = Color(0xFF8E8E93);
  static const double _tabBarHeight = 42.0;

  // Muted editorial stone/slate tones so avatars look cohesive, never cartoonish
  static const List<(Color bg, Color fg)> _avatarTones = [
    (Color(0xFFF2F0EC), Color(0xFF3F3A34)),
    (Color(0xFFEEF2F6), Color(0xFF2C3E50)),
    (Color(0xFFF5EFEA), Color(0xFF6B3E26)),
    (Color(0xFFEEF4F1), Color(0xFF264E3D)),
    (Color(0xFFF2F0F6), Color(0xFF473A5C)),
    (Color(0xFFF6EFF1), Color(0xFF633243)),
  ];

  final PageController _pageController = PageController(initialPage: 0);
  final ScrollController _messagesScrollController = ScrollController();
  final ScrollController _notificationsScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  int _selectedTab = 0; // 0 = Messages, 1 = Notifications
  bool _unreadMessagesOnly = false;
  String _searchQuery = '';
  _NotifFilter _notifFilter = _NotifFilter.all;

  List<ChatConversation> _conversations = [];
  List<AppNotification> _notifications = [];
  int _unreadNotifCount = 0;
  bool _isLoading = true;
  bool _isSilentRefreshing = false;
  String? _error;
  Timer? _pollTimer;

  final Set<String> _respondingRequestIds = <String>{};

  int get _totalUnreadMessages =>
      _conversations.fold(0, (sum, c) => sum + c.unreadCount);

  List<AppNotification> get _pendingRequests => _notifications
      .where(
        (n) => n.type == 'message_request' && n.requestStatus == 'pending',
      )
      .toList();

  List<ChatConversation> get _filteredConversations {
    final q = _searchQuery.trim().toLowerCase();
    return _conversations.where((c) {
      if (_unreadMessagesOnly && !c.hasUnread) return false;
      if (q.isEmpty) return true;
      return c.otherAlias.toLowerCase().contains(q) ||
          c.lastMessageText.toLowerCase().contains(q);
    }).toList();
  }

  List<AppNotification> get _filteredNotifications {
    switch (_notifFilter) {
      case _NotifFilter.all:
        return _notifications;
      case _NotifFilter.requests:
        return _notifications
            .where(
              (n) =>
                  n.type == 'message_request' || n.type == 'request_accepted',
            )
            .toList();
      case _NotifFilter.replies:
        return _notifications
            .where((n) => n.type == 'comment' || n.type == 'reply')
            .toList();
      case _NotifFilter.activity:
        return _notifications
            .where(
              (n) =>
                  n.type == 'post_upvote' ||
                  n.type == 'comment_upvote' ||
                  n.type == 'post_share',
            )
            .toList();
      case _NotifFilter.follows:
        return _notifications.where((n) => n.type == 'follow').toList();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadInbox(showLoader: true);
    _pollTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _silentRefresh(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pageController.dispose();
    _messagesScrollController.dispose();
    _notificationsScrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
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

  String _shortFirstName(String alias) {
    final trimmed = alias.trim();
    if (trimmed.isEmpty) return 'User';
    final parts = trimmed.split(RegExp(r'\s+'));
    return parts.first;
  }

  void _scrollActiveTabToTop() {
    final controller = _selectedTab == 0
        ? _messagesScrollController
        : _notificationsScrollController;
    if (controller.hasClients) {
      controller.animateTo(
        0.0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _selectTab(int idx, {_NotifFilter? jumpToFilter}) {
    _searchFocusNode.unfocus();
    if (jumpToFilter != null) {
      setState(() => _notifFilter = jumpToFilter);
    }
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
    _searchFocusNode.unfocus();
    if (_selectedTab != idx) {
      HapticFeedback.selectionClick();
      setState(() => _selectedTab = idx);
    }
    if (idx == 1 && _unreadNotifCount > 0) {
      _markAllNotificationsRead();
    }
  }

  void _markAllNotificationsRead() {
    if (_unreadNotifCount <= 0) return;
    ApiService.instance.markNotificationsRead();
    setState(() => _unreadNotifCount = 0);
  }

  void _clearSearch() {
    HapticFeedback.selectionClick();
    _searchController.clear();
    setState(() => _searchQuery = '');
    _searchFocusNode.unfocus();
  }

  Future<void> _loadInbox({bool showLoader = false}) async {
    if (showLoader) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final results = await Future.wait<dynamic>([
        ApiService.instance.getConversations(),
        ApiService.instance.getNotifications(),
      ]);

      final convosRaw = results[0] as List<dynamic>;
      final notifRes = results[1] as Map<String, dynamic>;
      final notifRaw = (notifRes['notifications'] as List<dynamic>?) ?? [];

      if (!mounted) return;
      setState(() {
        _conversations = convosRaw
            .map((e) => ChatConversation.fromJson(e as Map<String, dynamic>))
            .toList();
        _notifications = notifRaw
            .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
            .toList();
        _unreadNotifCount = (notifRes['unreadCount'] as num?)?.toInt() ?? 0;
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

  // Refresh inbox data in the background between user interactions.
  Future<void> _silentRefresh() async {
    if (_isSilentRefreshing || _isLoading || !mounted) return;
    _isSilentRefreshing = true;
    try {
      final results = await Future.wait<dynamic>([
        ApiService.instance.getConversations(),
        ApiService.instance.getNotifications(),
      ]);

      final convosRaw = results[0] as List<dynamic>;
      final notifRes = results[1] as Map<String, dynamic>;
      final notifRaw = (notifRes['notifications'] as List<dynamic>?) ?? [];

      if (!mounted) return;
      setState(() {
        _conversations = convosRaw
            .map((e) => ChatConversation.fromJson(e as Map<String, dynamic>))
            .toList();
        _notifications = notifRaw
            .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
            .toList();
        _unreadNotifCount = _selectedTab == 1
            ? 0
            : (notifRes['unreadCount'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {
      // Leave the current inbox visible if polling fails.
    } finally {
      _isSilentRefreshing = false;
    }
  }

  bool _isPostNotification(String type) {
    return type == 'post_upvote' ||
        type == 'post_share' ||
        type == 'comment' ||
        type == 'reply' ||
        type == 'comment_upvote';
  }

  void _openUserProfile(String uid, String alias) {
    if (uid.isEmpty) return;
    HapticFeedback.selectionClick();
    _searchFocusNode.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
          uid: uid,
          initialAlias: alias,
        ),
      ),
    );
  }

  Future<void> _openConversation(ChatConversation convo) async {
    HapticFeedback.selectionClick();
    _searchFocusNode.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: convo.id,
          otherAlias: convo.otherAlias,
          otherUid: convo.otherUid,
        ),
      ),
    );
    if (mounted) _loadInbox(showLoader: false);
  }

  Future<void> _openNotification(AppNotification n) async {
    HapticFeedback.selectionClick();
    final refId = n.referenceId?.trim() ?? '';

    if ((n.type == 'message' || n.type == 'request_accepted') &&
        refId.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: refId,
            otherAlias: n.actorAlias,
            otherUid: n.actorUid,
          ),
        ),
      );
      if (mounted) _loadInbox();
      return;
    }

    if (_isPostNotification(n.type) && refId.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PostDetailScreen(postId: refId),
        ),
      );
      return;
    }

    if ((n.type == 'follow' || n.type == 'message_request') &&
        n.actorUid.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PublicProfileScreen(
            uid: n.actorUid,
            initialAlias: n.actorAlias,
          ),
        ),
      );
    }
  }

  Future<void> _respondRequest(AppNotification notif, String action) async {
    final reqId = notif.referenceId;
    if (reqId == null || _respondingRequestIds.contains(reqId)) return;

    HapticFeedback.lightImpact();
    setState(() => _respondingRequestIds.add(reqId));

    try {
      final res = await ApiService.instance.respondToMessageRequest(
        reqId,
        action,
      );
      await _loadInbox();
      if (!mounted) return;

      if (action == 'accept' && res['conversationId'] != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('You can now chat with ${notif.actorAlias}.'),
          ),
        );
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              conversationId: res['conversationId'].toString(),
              otherAlias: notif.actorAlias,
              otherUid: notif.actorUid,
            ),
          ),
        );
        if (mounted) _loadInbox();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message request declined.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _respondingRequestIds.remove(reqId));
      }
    }
  }

  IconData _notifIcon(String type) {
    switch (type) {
      case 'follow':
        return Icons.person_add_alt_1_rounded;
      case 'post_upvote':
      case 'comment_upvote':
        return Icons.arrow_upward_rounded;
      case 'post_share':
        return Icons.repeat_rounded;
      case 'comment':
      case 'reply':
        return Icons.mode_comment_rounded;
      case 'message':
      case 'request_accepted':
      case 'message_request':
        return Icons.chat_bubble_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _notifBadgeColor(String type) {
    switch (type) {
      case 'follow':
        return const Color(0xFF2563EB);
      case 'post_upvote':
      case 'comment_upvote':
      case 'message':
      case 'request_accepted':
      case 'message_request':
        return AppColors.primary;
      case 'post_share':
        return const Color(0xFF16A34A);
      case 'comment':
      case 'reply':
        return const Color(0xFF18181B);
      default:
        return _ink;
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
          // Top Header + Full-Width Sliding Tab Bar
          Container(
            color: _bg,
            padding: EdgeInsets.only(top: topInset + 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        const Text(
                          'Inbox',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                          ),
                        ),
                        const Spacer(),
                        if (_selectedTab == 0 && _conversations.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(
                                () => _unreadMessagesOnly =
                                    !_unreadMessagesOnly,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5.5,
                              ),
                              decoration: BoxDecoration(
                                color: _unreadMessagesOnly
                                    ? _ink
                                    : _surfaceSoft,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.filter_list_rounded,
                                    size: 14,
                                    color: _unreadMessagesOnly
                                        ? Colors.white
                                        : _inkSecondary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _totalUnreadMessages > 0
                                        ? 'Unread ($_totalUnreadMessages)'
                                        : 'Unread',
                                    style: TextStyle(
                                      color: _unreadMessagesOnly
                                          ? Colors.white
                                          : _inkSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (_selectedTab == 1 && _unreadNotifCount > 0)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _markAllNotificationsRead();
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Text(
                                'Mark all read',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildSlidingTabs(),
              ],
            ),
          ),

          // Swipeable Messages <-> Notifications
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
                          _InboxPullToRefresh(
                            onRefresh: () => _loadInbox(showLoader: false),
                            child: _buildMessagesTab(bottomClearance),
                          ),
                          _InboxPullToRefresh(
                            onRefresh: () => _loadInbox(showLoader: false),
                            child: _buildNotificationsTab(bottomClearance),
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

          final messagesColor = Color.lerp(_ink, _inkTertiary, page)!;
          final notifsColor = Color.lerp(_inkTertiary, _ink, page)!;

          return Stack(
            children: [
              Row(
                children: [
                  _buildTabItem(
                    label: 'Messages',
                    count: _totalUnreadMessages,
                    color: messagesColor,
                    active: page < 0.5,
                    onTap: () => _selectTab(0),
                  ),
                  _buildTabItem(
                    label: 'Notifications',
                    count: _unreadNotifCount,
                    color: notifsColor,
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
                const SizedBox(width: 6),
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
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
              onPressed: () => _loadInbox(showLoader: true),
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

  // ===========================================================================
  // TAB 1: MESSAGES (Instagram DM + iMessage Minimalism)
  // ===========================================================================

  Widget _buildMessagesTab(double bottomClearance) {
    final pendingReqs = _pendingRequests;
    final filtered = _filteredConversations;
    final isSearching = _searchQuery.trim().isNotEmpty;

    if (_conversations.isEmpty) {
      return ListView(
        key: const PageStorageKey<String>('inbox_messages_empty'),
        controller: _messagesScrollController,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(24, 20, 24, bottomClearance),
        children: [
          if (pendingReqs.isNotEmpty) ...[
            _buildEmptyPendingRow(pendingReqs.length),
            const SizedBox(height: 48),
          ] else
            const SizedBox(height: 76),
          Icon(
            Icons.chat_bubble_outline_rounded,
            size: 36,
            color: _inkTertiary.withValues(alpha: 0.65),
          ),
          const SizedBox(height: 12),
          const Text(
            'No messages yet',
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
            'Open any profile in the feed to send a message request and start a private chat.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _inkTertiary,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
        ],
      );
    }

    return CustomScrollView(
      key: const PageStorageKey<String>('inbox_messages_list'),
      controller: _messagesScrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // 1. Borderless iOS-Style Search Bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: _buildSearchField(),
          ),
        ),

        // 2. Clean Horizontal Strip of Accepted Contacts (no noisy header)
        if (!isSearching)
          SliverToBoxAdapter(
            child: _buildConnectedPeopleStrip(),
          ),

        // 3. Clean Instagram-DM "Messages  /  Requests (N)" Row
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
            child: Row(
              children: [
                Text(
                  isSearching
                      ? 'Search results'
                      : _unreadMessagesOnly
                          ? 'Unread messages'
                          : 'Messages',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
                const Spacer(),
                if (pendingReqs.isNotEmpty && !isSearching)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _selectTab(
                      1,
                      jumpToFilter: _NotifFilter.requests,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        pendingReqs.length == 1
                            ? '1 Request'
                            : '${pendingReqs.length} Requests',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else if (_unreadMessagesOnly)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _unreadMessagesOnly = false);
                    },
                    child: const Text(
                      'Show all',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // 4. Conversations Stream
        if (filtered.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(32, 48, 32, bottomClearance),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isSearching
                        ? 'No results for "$_searchQuery"'
                        : 'No unread messages',
                    textAlign: TextAlign.center,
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
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _unreadMessagesOnly = false;
                      });
                    },
                    child: const Text(
                      'Reset filter',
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
                thickness: 0.6,
                indent: 80,
                color: _hairline,
              ),
              itemBuilder: (_, idx) => _buildConversationRow(filtered[idx]),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyPendingRow(int count) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _selectTab(1, jumpToFilter: _NotifFilter.requests),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _surfaceSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.mark_email_unread_outlined,
              size: 19,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                count == 1
                    ? '1 pending message request'
                    : '$count pending message requests',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: _inkTertiary,
            ),
          ],
        ),
      ),
    );
  }

  /// Borderless soft-gray iOS/Instagram search field
  Widget _buildSearchField() {
    final hasText = _searchQuery.isNotEmpty;
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: _surfaceSoft,
        borderRadius: BorderRadius.circular(11),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Row(
        children: [
          const Icon(
            Icons.search_rounded,
            size: 18,
            color: _inkTertiary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _searchQuery = value),
              style: const TextStyle(
                color: _ink,
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
              ),
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                fillColor: Colors.transparent,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
                hintText: 'Search',
                hintStyle: TextStyle(
                  color: _inkTertiary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
          if (hasText)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _clearSearch,
              child: const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.cancel_rounded,
                  size: 17,
                  color: _inkTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Shows accepted contacts in a horizontal list.
  Widget _buildConnectedPeopleStrip() {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        itemCount: _conversations.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (_, idx) {
          final convo = _conversations[idx];
          final (bg, fg) = _avatarToneFor(convo.otherAlias);
          final isUnread = convo.hasUnread;
          final isFresh = convo.lastMessageText.trim().isEmpty;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openConversation(convo),
            onLongPress: () =>
                _openUserProfile(convo.otherUid, convo.otherAlias),
            child: SizedBox(
              width: 62,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 58,
                    height: 58,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          padding: EdgeInsets.all(isUnread || isFresh ? 2.2 : 0),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: isUnread || isFresh
                                ? Border.all(
                                    color: AppColors.primary,
                                    width: 1.8,
                                  )
                                : null,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: bg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: isUnread || isFresh ? 2.0 : 0.0,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _initialFor(convo.otherAlias),
                              style: TextStyle(
                                color: fg,
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (isFresh && !isUnread)
                          Positioned(
                            right: 1,
                            bottom: 1,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: const Color(0xFF22C55E),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _shortFirstName(convo.otherAlias),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isUnread ? _ink : _inkSecondary,
                      fontSize: 12,
                      fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Pure-white, high-contrast conversation row (zero tinted background clutter)
  Widget _buildConversationRow(ChatConversation convo) {
    final isUnread = convo.hasUnread;
    final isFresh = convo.lastMessageText.trim().isEmpty;
    final (bg, fg) = _avatarToneFor(convo.otherAlias);

    return Material(
      color: _bg,
      child: InkWell(
        onTap: () => _openConversation(convo),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              // Clean 50px Avatar (tap for profile)
              GestureDetector(
                onTap: () =>
                    _openUserProfile(convo.otherUid, convo.otherAlias),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _initialFor(convo.otherAlias),
                    style: TextStyle(
                      color: fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 13),

              // Alias + Preview
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            convo.otherAlias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _ink,
                              fontSize: 15.5,
                              fontWeight:
                                  isUnread ? FontWeight.w700 : FontWeight.w600,
                              letterSpacing: -0.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          convo.timeAgo,
                          style: TextStyle(
                            color:
                                isUnread ? AppColors.primary : _inkTertiary,
                            fontSize: 12.5,
                            fontWeight:
                                isUnread ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isFresh
                                ? 'Accepted your request · Say hi'
                                : convo.lastMessageText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isUnread
                                  ? _ink
                                  : isFresh
                                      ? AppColors.primary
                                      : _inkTertiary,
                              fontSize: 14,
                              fontWeight:
                                  isUnread ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (isUnread) ...[
                          const SizedBox(width: 10),
                          Container(
                            constraints: const BoxConstraints(minWidth: 20),
                            height: 20,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              convo.unreadCount > 99
                                  ? '99+'
                                  : '${convo.unreadCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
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
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 2: NOTIFICATIONS (Filter Pills + New / Earlier + Inline Rich Text)
  // ===========================================================================

  Widget _buildNotificationsTab(double bottomClearance) {
    final filtered = _filteredNotifications;
    final pendingCount = _pendingRequests.length;

    // Separate pending requests + unread ("New") vs read ("Earlier")
    final newItems = filtered
        .where(
          (n) =>
              !n.isRead ||
              (n.type == 'message_request' && n.requestStatus == 'pending'),
        )
        .toList();
    final earlierItems = filtered
        .where(
          (n) =>
              n.isRead &&
              !(n.type == 'message_request' && n.requestStatus == 'pending'),
        )
        .toList();

    return CustomScrollView(
      key: const PageStorageKey<String>('inbox_notifications_list'),
      controller: _notificationsScrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        // 1. Clean Horizontal Filter Chips (Threads / Instagram style)
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              children: [
                _buildNotifFilterChip(_NotifFilter.all, 'All'),
                const SizedBox(width: 8),
                _buildNotifFilterChip(
                  _NotifFilter.requests,
                  pendingCount > 0 ? 'Requests ($pendingCount)' : 'Requests',
                  highlightDot: pendingCount > 0,
                ),
                const SizedBox(width: 8),
                _buildNotifFilterChip(_NotifFilter.replies, 'Replies'),
                const SizedBox(width: 8),
                _buildNotifFilterChip(_NotifFilter.activity, 'Activity'),
                const SizedBox(width: 8),
                _buildNotifFilterChip(_NotifFilter.follows, 'Follows'),
              ],
            ),
          ),
        ),

        // 2. Empty State for Current Filter
        if (filtered.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(32, 68, 32, bottomClearance),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _notifFilter == _NotifFilter.requests
                        ? Icons.mail_outline_rounded
                        : Icons.notifications_none_rounded,
                    size: 36,
                    color: _inkTertiary.withValues(alpha: 0.65),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _emptyNotifTitle(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _emptyNotifSubtitle(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _inkTertiary,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          // 3. "New" Section (Pending requests + Unread alerts)
          if (newItems.isNotEmpty) ...[
            if (earlierItems.isNotEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Text(
                    'New',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
              ),
            SliverList.separated(
              itemCount: newItems.length,
              separatorBuilder: (_, _) => const Divider(
                height: 1,
                thickness: 0.6,
                indent: 74,
                color: _hairline,
              ),
              itemBuilder: (_, idx) => _buildNotificationRow(newItems[idx]),
            ),
          ],

          // 4. "Earlier" Section (Read alerts)
          if (earlierItems.isNotEmpty) ...[
            if (newItems.isNotEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18, 18, 18, 4),
                  child: Text(
                    'Earlier',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.only(bottom: bottomClearance),
              sliver: SliverList.separated(
                itemCount: earlierItems.length,
                separatorBuilder: (_, _) => const Divider(
                  height: 1,
                  thickness: 0.6,
                  indent: 74,
                  color: _hairline,
                ),
                itemBuilder: (_, idx) =>
                    _buildNotificationRow(earlierItems[idx]),
              ),
            ),
          ] else
            SliverToBoxAdapter(child: SizedBox(height: bottomClearance)),
        ],
      ],
    );
  }

  Widget _buildNotifFilterChip(
    _NotifFilter filter,
    String label, {
    bool highlightDot = false,
  }) {
    final selected = _notifFilter == filter;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (selected) return;
        HapticFeedback.selectionClick();
        setState(() => _notifFilter = filter);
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (highlightDot && !selected) ...[
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : _inkSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _emptyNotifTitle() {
    switch (_notifFilter) {
      case _NotifFilter.requests:
        return 'No message requests';
      case _NotifFilter.replies:
        return 'No replies yet';
      case _NotifFilter.activity:
        return 'No activity yet';
      case _NotifFilter.follows:
        return 'No new followers yet';
      case _NotifFilter.all:
        return 'You’re all caught up';
    }
  }

  String _emptyNotifSubtitle() {
    switch (_notifFilter) {
      case _NotifFilter.requests:
        return 'When someone wants to chat privately, their request will appear here.';
      case _NotifFilter.replies:
        return 'Comments and replies on your posts will show up here.';
      case _NotifFilter.activity:
        return 'Upvotes and shares on your journeys will appear here.';
      case _NotifFilter.follows:
        return 'People who follow your recovery journeys will appear here.';
      case _NotifFilter.all:
        return 'Replies, upvotes, follows, and message requests will show up here.';
    }
  }

  /// Displays the notification with the actor highlighted and the time alongside it.
  Widget _buildNotificationRow(AppNotification n) {
    final isPendingReq =
        n.type == 'message_request' && n.requestStatus == 'pending';
    final isBusy = n.referenceId != null &&
        _respondingRequestIds.contains(n.referenceId);
    final (bg, fg) = _avatarToneFor(n.actorAlias);
    final badgeColor = _notifBadgeColor(n.type);
    final canOpenChat =
        (n.type == 'request_accepted' || n.type == 'message') &&
            (n.referenceId?.trim().isNotEmpty ?? false);

    return Material(
      color: _bg,
      child: InkWell(
        onTap: () => _openNotification(n),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 44px Monogram Avatar + Clean 18px Activity Corner Badge
              GestureDetector(
                onTap: () => _openUserProfile(n.actorUid, n.actorAlias),
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: bg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _initialFor(n.actorAlias),
                          style: TextStyle(
                            color: fg,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 19,
                          height: 19,
                          decoration: BoxDecoration(
                            color: badgeColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white,
                              width: 2.0,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            _notifIcon(n.type),
                            color: Colors.white,
                            size: 10.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 12),

              // Rich Notification Copy + Inline Actions
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: _buildFormattedNotificationText(n),
                          ),
                        ),
                        if (canOpenChat) ...[
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () => _openNotification(n),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _surfaceSoft,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Text(
                                'Chat',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ] else if (!n.isRead && !isPendingReq) ...[
                          const SizedBox(width: 10),
                          Container(
                            width: 7.5,
                            height: 7.5,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),

                    // Sleek Inline Accept / Decline Buttons for Pending Requests
                    if (isPendingReq) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: isBusy
                                ? null
                                : () => _respondRequest(n, 'accept'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 7.5,
                              ),
                              decoration: BoxDecoration(
                                color: isBusy
                                    ? AppColors.primary.withValues(alpha: 0.5)
                                    : AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Accept',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: isBusy
                                ? null
                                : () => _respondRequest(n, 'decline'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 7.5,
                              ),
                              decoration: BoxDecoration(
                                color: _surfaceSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Decline',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else if (n.type == 'message_request' &&
                        n.requestStatus != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        n.requestStatus == 'accepted'
                            ? 'Accepted'
                            : 'Declined',
                        style: const TextStyle(
                          color: _inkTertiary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Renders bold actor alias + clean action text + subtle inline timestamp
  Widget _buildFormattedNotificationText(AppNotification n) {
    final msg = n.message.trim();
    final alias = n.actorAlias.trim();
    final hasAliasPrefix = alias.isNotEmpty &&
        msg.toLowerCase().startsWith(alias.toLowerCase());

    return Text.rich(
      TextSpan(
        style: const TextStyle(
          color: Color(0xFF27272A),
          fontSize: 14,
          height: 1.38,
          fontWeight: FontWeight.w400,
        ),
        children: [
          if (hasAliasPrefix) ...[
            TextSpan(
              text: msg.substring(0, alias.length),
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(text: msg.substring(alias.length)),
          ] else
            TextSpan(
              text: msg,
              style: TextStyle(
                color: _ink,
                fontWeight: n.isRead ? FontWeight.w400 : FontWeight.w500,
              ),
            ),
          if (n.timeAgo.trim().isNotEmpty)
            TextSpan(
              text: '  ${n.timeAgo}',
              style: const TextStyle(
                color: _inkTertiary,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
    );
  }
}

/// Spinning Doca logo pull-to-refresh matching the Home feed
class _InboxPullToRefresh extends StatefulWidget {
  const _InboxPullToRefresh({
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<_InboxPullToRefresh> createState() => _InboxPullToRefreshState();
}

class _InboxPullToRefreshState extends State<_InboxPullToRefresh>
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

/// Smooth spinning Doca logo for initial loading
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
