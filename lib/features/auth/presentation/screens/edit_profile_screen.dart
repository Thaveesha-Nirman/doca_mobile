import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/doca_models.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({required this.profile, super.key});

  final UserProfile profile;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const Color _canvasColor = Color(0xFFFFFFFF);
  static const Color _fieldFillColor = Color(0xFFFAF9F7);
  static const Color _fieldBorderColor = Color(0xFFE6E3DD);
  static const Color _dividerColor = Color(0xFFECEAE6);
  static const Color _inkPrimary = Color(0xFF0F1419);
  static const Color _inkBody = Color(0xFF2B2F36);
  static const Color _inkMuted = Color(0xFF6B7280);

  static const _genders = ['Male', 'Female', 'Prefer not to say'];

  static const _avatarPalette = [
    Color(0xFF2D6A4F),
    Color(0xFF1D4E89),
    Color(0xFF9C4A1A),
    Color(0xFF5A3E7A),
    Color(0xFF0F766E),
    Color(0xFF8B2E4B),
  ];

  final _aliasController = TextEditingController();
  final _bioController = TextEditingController();
  final _ageController = TextEditingController();

  late final String _initialGender;
  late String _selectedGender;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _aliasController.text = widget.profile.alias;
    _bioController.text = widget.profile.bio;
    if (widget.profile.age != null) {
      _ageController.text = '${widget.profile.age}';
    }
    _initialGender = _genders.contains(widget.profile.gender)
        ? widget.profile.gender
        : 'Prefer not to say';
    _selectedGender = _initialGender;
  }

  @override
  void dispose() {
    _aliasController.dispose();
    _bioController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  Color _avatarColorFor(String name) {
    if (name.trim().isEmpty) return _avatarPalette.first;
    final sum = name.trim().codeUnits.fold<int>(0, (acc, c) => acc + c);
    return _avatarPalette[sum % _avatarPalette.length];
  }

  String _initialFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  bool get _hasChanges {
    final initialAge =
        widget.profile.age != null ? '${widget.profile.age}' : '';
    return _aliasController.text.trim() != widget.profile.alias.trim() ||
        _bioController.text.trim() != widget.profile.bio.trim() ||
        _ageController.text.trim() != initialAge ||
        _selectedGender != _initialGender;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_isSaving) return;

    final alias = _aliasController.text.trim();
    if (alias.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alias must be at least 3 characters.')),
      );
      return;
    }

    int? age;
    if (_ageController.text.trim().isNotEmpty) {
      age = int.tryParse(_ageController.text.trim());
      if (age == null || age < 13 || age > 120) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid age (13 - 120).')),
        );
        return;
      }
    }

    HapticFeedback.lightImpact();
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.instance.updateMyProfile(
        alias: alias,
        bio: _bioController.text.trim(),
        gender: _selectedGender,
        age: age,
      );
      final updated = UserProfile.fromJson(res['user'] as Map<String, dynamic>);
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.redAccent, content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Scaffold(
      backgroundColor: _canvasColor,
      body: Column(
        children: [
          // 1. Clean solid-white top bar with reactive orange Save pill
          _buildTopBar(topInset),

          // 2. Smooth form body
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(18, 22, 18, bottomInset + 32),
              children: [
                // Live Avatar + Alias Preview
                _buildLiveIdentityPreview(),

                const SizedBox(height: 26),
                const Divider(height: 1, thickness: 0.8, color: _dividerColor),
                const SizedBox(height: 22),

                // Anonymous Alias
                _sectionLabel('Anonymous Alias'),
                const SizedBox(height: 8),
                _buildInputBox(
                  child: TextField(
                    controller: _aliasController,
                    maxLength: 32,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(
                      color: _inkPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: _cleanDecoration(
                      hint: 'Your anonymous name...',
                      showCounter: false,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Shown on your posts, comments, and chats. Avoid using your real name.',
                  style: TextStyle(
                    color: _inkMuted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),

                const SizedBox(height: 22),

                // Short Bio
                Row(
                  children: [
                    _sectionLabel('Bio'),
                    const Spacer(),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _bioController,
                      builder: (_, value, _) {
                        return Text(
                          '${value.text.length}/200',
                          style: const TextStyle(
                            color: _inkMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildInputBox(
                  child: TextField(
                    controller: _bioController,
                    maxLength: 200,
                    minLines: 3,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(
                      color: _inkBody,
                      fontSize: 14.5,
                      height: 1.45,
                    ),
                    decoration: _cleanDecoration(
                      hint: 'Share a quick anonymous intro...',
                      showCounter: false,
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // Gender Pills
                _sectionLabel('Gender'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _genders.map((g) {
                    final selected = _selectedGender == g;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedGender = g);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primary.withValues(alpha: 0.11)
                              : const Color(0xFFF6F5F2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: selected
                                ? AppColors.primary.withValues(alpha: 0.45)
                                : _fieldBorderColor,
                            width: 0.95,
                          ),
                        ),
                        child: Text(
                          g,
                          style: TextStyle(
                            color: selected ? AppColors.primary : _inkBody,
                            fontSize: 13.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 22),

                // Age
                _sectionLabel('Age (Optional)'),
                const SizedBox(height: 8),
                _buildInputBox(
                  child: TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    maxLength: 3,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(
                      color: _inkPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: _cleanDecoration(
                      hint: 'e.g. 22',
                      showCounter: false,
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // Full-width Save Changes button
                ListenableBuilder(
                  listenable: Listenable.merge([
                    _aliasController,
                    _bioController,
                    _ageController,
                  ]),
                  builder: (_, _) {
                    final canSave = !_isSaving &&
                        _aliasController.text.trim().length >= 3;

                    return Material(
                      color: canSave
                          ? AppColors.primary
                          : AppColors.primary.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: canSave ? _save : null,
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: Center(
                            child: _isSaving
                                ? const SizedBox(
                                    width: 19,
                                    height: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Save Changes',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.1,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(double topInset) {
    return Container(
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
                Navigator.of(context).pop();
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
              'Edit Profile',
              style: TextStyle(
                color: _inkPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([
              _aliasController,
              _bioController,
              _ageController,
            ]),
            builder: (_, _) {
              final active = !_isSaving &&
                  _hasChanges &&
                  _aliasController.text.trim().length >= 3;

              return Material(
                color: active
                    ? AppColors.primary
                    : AppColors.primary.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _isSaving ? null : _save,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 17,
                      vertical: 8,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Save',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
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

  Widget _buildLiveIdentityPreview() {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _aliasController,
      builder: (_, value, _) {
        final displayAlias = value.text.trim().isEmpty
            ? widget.profile.alias
            : value.text.trim();
        final avatarColor = _avatarColorFor(displayAlias);

        return Center(
          child: Column(
            children: [
              SizedBox(
                width: 78,
                height: 78,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: avatarColor.withValues(alpha: 0.13),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: avatarColor.withValues(alpha: 0.28),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initialFor(displayAlias),
                        style: TextStyle(
                          color: avatarColor,
                          fontSize: 30,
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
              const SizedBox(height: 11),
              Text(
                displayAlias,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _inkPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.35,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Your identity stays anonymous across Doca',
                style: TextStyle(
                  color: _inkMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: _inkMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    );
  }

  Widget _buildInputBox({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: _fieldFillColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _fieldBorderColor, width: 0.95),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: child,
    );
  }

  InputDecoration _cleanDecoration({
    required String hint,
    bool showCounter = true,
  }) {
    return InputDecoration(
      isDense: true,
      filled: false,
      fillColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      counterText: showCounter ? null : '',
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      hintText: hint,
      hintStyle: TextStyle(
        color: _inkMuted.withValues(alpha: 0.65),
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
      ),
    );
  }
}
