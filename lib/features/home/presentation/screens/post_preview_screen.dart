import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/community_post.dart';
import '../widgets/community_post_card.dart';

class PostPreviewScreen extends StatelessWidget {
  const PostPreviewScreen({required this.post, this.onPublish, super.key});

  final CommunityPost post;
  final VoidCallback? onPublish;

  static const Color _canvasColor = Color(0xFFFFFFFF);
  static const Color _dividerColor = Color(0xFFECEAE6);
  static const Color _inkPrimary = Color(0xFF0F1419);
  static const Color _inkMuted = Color(0xFF6B7280);

  Future<void> _confirmPublish(BuildContext context) async {
    HapticFeedback.lightImpact();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _canvasColor,
          title: const Text(
            'Publish anonymously?',
            style: TextStyle(
              color: _inkPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
          content: const Text(
            'Your post will be shared with the community using your anonymous alias.',
            style: TextStyle(color: _inkMuted, height: 1.45, fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel', style: TextStyle(color: _inkMuted)),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                'Publish',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    onPublish?.call();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Scaffold(
      backgroundColor: _canvasColor,
      body: Column(
        children: [
          // 1. Clean solid-white top bar
          Container(
            padding: EdgeInsets.fromLTRB(6, topInset + 6, 14, 10),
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
                      Navigator.of(context).pop(false);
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
                    'Preview Post',
                    style: TextStyle(
                      color: _inkPrimary,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. True 1:1 feed preview
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(bottom: bottomInset + 28),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'This is how your post will appear in the community feed.',
                          style: TextStyle(
                            color: _inkMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 0.85, color: _dividerColor),
                CommunityPostCard(
                  alias: post.alias,
                  timeAgo: post.timeAgo,
                  topic: post.topic,
                  status: post.status,
                  title: post.title,
                  body: post.body,
                  votes: post.votes,
                  comments: post.comments,
                  images: post.images,
                  isSensitive: post.isSensitive,
                ),
                const Divider(height: 1, thickness: 0.85, color: _dividerColor),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                  child: Column(
                    children: [
                      Material(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => _confirmPublish(context),
                          borderRadius: BorderRadius.circular(14),
                          child: const SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.publish_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Publish anonymously',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Material(
                        color: const Color(0xFFF6F5F2),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).pop(false);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            width: double.infinity,
                            height: 46,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFE6E3DD),
                                width: 0.9,
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.edit_outlined,
                                  color: _inkPrimary,
                                  size: 18,
                                ),
                                SizedBox(width: 7),
                                Text(
                                  'Edit post',
                                  style: TextStyle(
                                    color: _inkPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
