import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/community_post.dart';

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({
    this.onSubmit,
    this.parentPost,
    this.editingPost,
    super.key,
  });

  final ValueChanged<CommunityPost>? onSubmit;
  final CommunityPost? parentPost;
  final CommunityPost? editingPost;

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  static const Color _surface = Color(0xFFFFFFFF);
  static const Color _hairline = Color(0xFFEAEAEA);
  static const Color _chipIdle = Color(0xFFF4F4F5);
  static const Color _inkPrimary = Color(0xFF111111);
  static const Color _inkBody = Color(0xFF262626);
  static const Color _inkMuted = Color(0xFF737373);

  static const int _maxPhotos = 3;
  static const _statusOptions = [
    {'value': 'Asking', 'label': 'Asking'},
    {'value': 'Ongoing', 'label': 'Ongoing'},
    {'value': 'Healed', 'label': 'Healed'},
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _selectedStatus = 'Asking';
  bool _isSensitive = false;
  bool _isSubmitting = false;

  final List<Uint8List> _photoBytes = [];
  final List<String> _photoBase64 = [];

  bool get _isEditing => widget.editingPost != null;
  bool get _isAddingUpdate => widget.parentPost != null && !_isEditing;

  @override
  void initState() {
    super.initState();
    final edit = widget.editingPost;
    if (edit != null) {
      _titleController.text = edit.title;
      _bodyController.text = edit.body;
      _selectedStatus = edit.status;
      _isSensitive = edit.isSensitive;
      for (final raw in edit.images) {
        try {
          final clean = raw.contains(',') ? raw.split(',').last : raw;
          _photoBytes.add(base64Decode(clean.trim()));
          _photoBase64.add(clean.trim());
        } catch (_) {}
      }
    } else if (_isAddingUpdate) {
      _selectedStatus = 'Ongoing';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_photoBytes.length >= _maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 3 photos per post.')),
      );
      return;
    }

    HapticFeedback.selectionClick();
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 900,
        imageQuality: 65,
      );

      if (picked == null) return;

      final Uint8List bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes.add(bytes);
        _photoBase64.add(base64Encode(bytes));
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick photo: $e')),
      );
    }
  }

  void _removePhoto(int index) {
    HapticFeedback.selectionClick();
    setState(() {
      _photoBytes.removeAt(index);
      _photoBase64.removeAt(index);
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    HapticFeedback.lightImpact();
    setState(() => _isSubmitting = true);

    try {
      Map<String, dynamic> result;
      if (_isEditing) {
        result = await ApiService.instance.updatePost(
          postId: widget.editingPost!.id,
          title: _titleController.text.trim(),
          body: _bodyController.text.trim(),
          status: _selectedStatus,
          images: _photoBase64,
          isSensitive: _isSensitive,
        );
      } else {
        result = await ApiService.instance.createPost(
          title: _titleController.text.trim(),
          body: _bodyController.text.trim(),
          status: _selectedStatus,
          images: _photoBase64,
          isSensitive: _isSensitive,
          parentPostId: widget.parentPost?.id,
        );
      }

      final postJson = result['post'] as Map<String, dynamic>;
      final savedPost = CommunityPost.fromJson(postJson);

      if (!mounted) return;
      widget.onSubmit?.call(savedPost);
      Navigator.of(context).pop(savedPost);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Failed to save post: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final screenTitle = _isEditing
        ? 'Edit post'
        : _isAddingUpdate
            ? 'Journey update'
            : 'New post';

    final actionLabel = _isEditing
        ? 'Save'
        : _isAddingUpdate
            ? 'Publish'
            : 'Post';

    return Scaffold(
      backgroundColor: _surface,
      body: Column(
        children: [
          _buildTopBar(
            topInset: topInset,
            title: screenTitle,
            actionLabel: actionLabel,
          ),

          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  if (_isAddingUpdate) ...[
                    _buildJourneyContext(),
                    const SizedBox(height: 16),
                  ],

                  // Compact status selector
                  _buildStatusRow(),
                  const SizedBox(height: 18),

                  // Title
                  TextFormField(
                    controller: _titleController,
                    maxLength: 100,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    buildCounter: (
                      _, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) =>
                        null,
                    style: const TextStyle(
                      color: _inkPrimary,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      height: 1.28,
                      letterSpacing: -0.4,
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return 'Enter a title';
                      if (text.length < 5) {
                        return 'Title must be at least 5 characters';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: _isAddingUpdate
                          ? 'Week 2 update...'
                          : 'Title',
                      hintStyle: TextStyle(
                        color: _inkMuted.withValues(alpha: 0.48),
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Body
                  TextFormField(
                    controller: _bodyController,
                    maxLength: 1000,
                    minLines: 7,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    buildCounter: (
                      _, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) {
                      if (maxLength == null || currentLength < 800) return null;
                      return Text(
                        '$currentLength/$maxLength',
                        style: const TextStyle(color: _inkMuted, fontSize: 11),
                      );
                    },
                    style: const TextStyle(
                      color: _inkBody,
                      fontSize: 15.5,
                      height: 1.55,
                      fontWeight: FontWeight.w400,
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return 'Write something to share';
                      if (text.length < 10) {
                        return 'Description must be at least 10 characters';
                      }
                      return null;
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText:
                          'Share symptoms, timeline, or what you’ve tried...',
                      hintStyle: TextStyle(
                        color: _inkMuted.withValues(alpha: 0.52),
                        fontSize: 15.5,
                        height: 1.55,
                      ),
                    ),
                  ),

                  // Inline photo previews (only shown when photos exist)
                  if (_photoBytes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _buildAttachedPhotos(),
                  ],
                ],
              ),
            ),
          ),

          // Pinned bottom composer toolbar (rides above keyboard)
          _buildBottomToolbar(),
        ],
      ),
    );
  }

  Widget _buildTopBar({
    required double topInset,
    required String title,
    required String actionLabel,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(8, topInset + 8, 16, 10),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(
          bottom: BorderSide(color: _hairline, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop();
            },
            icon: const Icon(
              Icons.close_rounded,
              color: _inkPrimary,
              size: 22,
            ),
            splashRadius: 20,
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _inkPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const Text(
                  'Posting anonymously',
                  style: TextStyle(
                    color: _inkMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([_titleController, _bodyController]),
            builder: (_, _) {
              final hasDraft = _titleController.text.trim().isNotEmpty &&
                  _bodyController.text.trim().isNotEmpty;
              final enabled = !_isSubmitting && hasDraft;

              return Material(
                color: enabled
                    ? AppColors.primary
                    : AppColors.primary.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _isSubmitting ? null : _submit,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8.5,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            actionLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatusRow() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _statusOptions.map((opt) {
        final val = opt['value']!;
        final label = opt['label']!;
        final selected = _selectedStatus == val;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _selectedStatus = val);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? _inkPrimary : _chipIdle,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : _inkBody,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildJourneyContext() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _chipIdle,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.subdirectory_arrow_right_rounded,
            size: 16,
            color: _inkMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.parentPost!.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _inkBody,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachedPhotos() {
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _photoBytes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _photoBytes[index],
                  width: 112,
                  height: 112,
                  cacheWidth: 320,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
              if (_isSensitive)
                Positioned(
                  bottom: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Blurred',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: GestureDetector(
                  onTap: () => _removePhoto(index),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: Colors.white,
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

  Widget _buildBottomToolbar() {
    final canAddMore = _photoBytes.length < _maxPhotos;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: const BoxDecoration(
          color: _surface,
          border: Border(
            top: BorderSide(color: _hairline, width: 0.8),
          ),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: canAddMore ? () => _pickPhoto(ImageSource.gallery) : null,
              icon: Icon(
                Icons.photo_outlined,
                size: 22,
                color: canAddMore ? _inkPrimary : _inkMuted.withValues(alpha: 0.35),
              ),
              tooltip: 'Add from gallery',
              splashRadius: 20,
            ),
            IconButton(
              onPressed: canAddMore ? () => _pickPhoto(ImageSource.camera) : null,
              icon: Icon(
                Icons.camera_alt_outlined,
                size: 22,
                color: canAddMore ? _inkPrimary : _inkMuted.withValues(alpha: 0.35),
              ),
              tooltip: 'Take photo',
              splashRadius: 20,
            ),
            if (_photoBytes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  '${_photoBytes.length}/$_maxPhotos',
                  style: const TextStyle(
                    color: _inkMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const Spacer(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _isSensitive = !_isSensitive);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
                decoration: BoxDecoration(
                  color: _isSensitive
                      ? AppColors.primary.withValues(alpha: 0.12)
                      : _chipIdle,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _isSensitive
                        ? AppColors.primary.withValues(alpha: 0.4)
                        : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isSensitive
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_off_outlined,
                      size: 15,
                      color: _isSensitive ? AppColors.primary : _inkMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Sensitive',
                      style: TextStyle(
                        color: _isSensitive ? AppColors.primary : _inkBody,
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
      ),
    );
  }
}
