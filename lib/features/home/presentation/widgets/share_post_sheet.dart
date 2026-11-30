import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/community_post.dart';

Future<String?> showSharePostSheet({
  required BuildContext context,
  required String userAlias,
  required CommunityPost post,
  String initialCaption = '',
  bool isEditing = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFFFFFFFF),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _SharePostSheetBody(
      userAlias: userAlias,
      post: post,
      initialCaption: initialCaption,
      isEditing: isEditing,
    ),
  );
}

class _SharePostSheetBody extends StatefulWidget {
  const _SharePostSheetBody({
    required this.userAlias,
    required this.post,
    required this.initialCaption,
    required this.isEditing,
  });

  final String userAlias;
  final CommunityPost post;
  final String initialCaption;
  final bool isEditing;

  @override
  State<_SharePostSheetBody> createState() => _SharePostSheetBodyState();
}

class _SharePostSheetBodyState extends State<_SharePostSheetBody> {
  static const Color _dividerColor = Color(0xFFECEAE6);
  static const Color _inkPrimary = Color(0xFF0F1419);
  static const Color _inkMuted = Color(0xFF6B7280);

  static const List<Color> _avatarPalette = [
    Color(0xFF2D6A4F),
    Color(0xFF1D4E89),
    Color(0xFF9C4A1A),
    Color(0xFF5A3E7A),
    Color(0xFF0F766E),
    Color(0xFF8B2E4B),
  ];

  late final TextEditingController _captionController;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.initialCaption);
  }

  @override
  void dispose() {
    _captionController.dispose();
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

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final avatarColor = _avatarColorFor(widget.userAlias);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        10,
        18,
        (keyboardInset > 0 ? keyboardInset : safeBottom) + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE0DDD8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Author Avatar + Name Row
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: avatarColor.withValues(alpha: 0.13),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: avatarColor.withValues(alpha: 0.22),
                    width: 1.0,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initialFor(widget.userAlias),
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
                      widget.userAlias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _inkPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.isEditing
                          ? 'Edit your share caption'
                          : 'Sharing to feed & followers',
                      style: const TextStyle(
                        color: _inkMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop();
                  },
                  borderRadius: BorderRadius.circular(18),
                  child: const SizedBox(
                    width: 34,
                    height: 34,
                    child: Icon(
                      Icons.close_rounded,
                      color: _inkMuted,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Borderless Editorial Caption Input (zero global fill box conflict)
          TextField(
            controller: _captionController,
            autofocus: true,
            maxLines: 4,
            minLines: 2,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(
              color: _inkPrimary,
              fontSize: 15,
              height: 1.44,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              fillColor: Colors.transparent,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: 'Say something about this...',
              hintStyle: TextStyle(
                color: _inkMuted.withValues(alpha: 0.72),
                fontSize: 15,
              ),
              counterStyle: const TextStyle(
                color: _inkMuted,
                fontSize: 11,
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Clean Quoted Preview of the Original Post
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF9F7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _dividerColor, width: 0.9),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.post.alias}  ·  ${widget.post.timeAgo}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _inkMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.post.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _inkPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    letterSpacing: -0.15,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Vibrant Orange Share / Save Button
          Material(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop(_captionController.text.trim());
              },
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      widget.isEditing
                          ? Icons.check_rounded
                          : Icons.ios_share_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      widget.isEditing ? 'Save Caption' : 'Share Now',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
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
    );
  }
}

Future<bool> showRemoveShareDialog(BuildContext context) async {
  HapticFeedback.selectionClick();
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFFFFFFFF),
      title: const Text(
        'Remove shared post?',
        style: TextStyle(
          color: Color(0xFF0F1419),
          fontWeight: FontWeight.w800,
          fontSize: 17,
        ),
      ),
      content: const Text(
        'Do you want to remove your shared post from the feed and your profile?',
        style: TextStyle(
          color: Color(0xFF6B7280),
          fontSize: 13.5,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text(
            'Cancel',
            style: TextStyle(color: Color(0xFF6B7280)),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text(
            'Remove',
            style: TextStyle(
              color: Colors.redAccent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
  return result == true;
}
