import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

class FeedFilterState {
  const FeedFilterState({
    this.status,
    this.symptoms = const {},
    this.bodyArea,
    this.hasPhotosOnly = false,
    this.journeysOnly = false,
    this.sortBy = '', // '' (auto), 'relevance', 'newest', 'top', 'journeys'
  });

  final String? status; // 'Asking' | 'Ongoing' | 'Healed'
  final Set<String> symptoms;
  final String? bodyArea;
  final bool hasPhotosOnly;
  final bool journeysOnly;
  final String sortBy;

  int get activeCount {
    int count = 0;
    if (status != null && status!.isNotEmpty) count++;
    count += symptoms.length;
    if (bodyArea != null && bodyArea!.isNotEmpty) count++;
    if (hasPhotosOnly) count++;
    if (journeysOnly) count++;
    if (sortBy.isNotEmpty) count++;
    return count;
  }

  bool get hasAny => activeCount > 0;

  FeedFilterState copyWith({
    String? status,
    bool clearStatus = false,
    Set<String>? symptoms,
    String? bodyArea,
    bool clearBodyArea = false,
    bool? hasPhotosOnly,
    bool? journeysOnly,
    String? sortBy,
  }) {
    return FeedFilterState(
      status: clearStatus ? null : (status ?? this.status),
      symptoms: symptoms ?? this.symptoms,
      bodyArea: clearBodyArea ? null : (bodyArea ?? this.bodyArea),
      hasPhotosOnly: hasPhotosOnly ?? this.hasPhotosOnly,
      journeysOnly: journeysOnly ?? this.journeysOnly,
      sortBy: sortBy ?? this.sortBy,
    );
  }
}

const List<(String, String)> kSymptomOptions = [
  ('itchy', 'Itchy'),
  ('redness', 'Redness'),
  ('bumps', 'Bumps / Acne'),
  ('dry_flaky', 'Dry / Flaky'),
  ('blisters', 'Blisters'),
  ('ring_rash', 'Ring / Circular'),
  ('painful', 'Painful / Burning'),
  ('dark_spots', 'Dark Spots'),
  ('swelling', 'Swelling / Hives'),
  ('oozing', 'Oozing / Crust'),
];

const List<(String, String)> kBodyAreaOptions = [
  ('face', 'Face'),
  ('scalp', 'Scalp'),
  ('arms_hands', 'Arms & Hands'),
  ('legs_feet', 'Legs & Feet'),
  ('back_chest', 'Back & Chest'),
  ('neck', 'Neck'),
];

const List<(String, String)> kSortOptions = [
  ('relevance', 'Best Match'),
  ('top', 'Most Helpful'),
  ('newest', 'Newest'),
  ('journeys', 'Most Updates'),
];

/// Sleek single-row horizontal chip bar matching Doca's clean white/orange theme
class QuickSymptomFilterBar extends StatelessWidget {
  const QuickSymptomFilterBar({
    required this.filters,
    required this.onFiltersChanged,
    required this.onOpenAllFilters,
    super.key,
  });

  final FeedFilterState filters;
  final ValueChanged<FeedFilterState> onFiltersChanged;
  final VoidCallback onOpenAllFilters;

  void _toggleSymptom(String key) {
    HapticFeedback.selectionClick();
    final next = Set<String>.from(filters.symptoms);
    if (next.contains(key)) {
      next.remove(key);
    } else {
      next.add(key);
    }
    onFiltersChanged(filters.copyWith(symptoms: next));
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        children: [
          _quickChip(
            label: filters.hasAny
                ? 'Filters (${filters.activeCount})'
                : 'Filters',
            icon: Icons.tune_rounded,
            selected: filters.hasAny,
            onTap: () {
              HapticFeedback.selectionClick();
              onOpenAllFilters();
            },
          ),
          const SizedBox(width: 8),
          _quickChip(
            label: 'Healed',
            icon: Icons.verified_outlined,
            selected: filters.status == 'Healed',
            onTap: () {
              HapticFeedback.selectionClick();
              onFiltersChanged(
                filters.status == 'Healed'
                    ? filters.copyWith(clearStatus: true)
                    : filters.copyWith(status: 'Healed'),
              );
            },
          ),
          const SizedBox(width: 8),
          _quickChip(
            label: 'With Photos',
            icon: Icons.photo_outlined,
            selected: filters.hasPhotosOnly,
            onTap: () {
              HapticFeedback.selectionClick();
              onFiltersChanged(
                filters.copyWith(hasPhotosOnly: !filters.hasPhotosOnly),
              );
            },
          ),
          const SizedBox(width: 8),
          _quickChip(
            label: 'Journeys',
            icon: Icons.timeline_rounded,
            selected: filters.journeysOnly,
            onTap: () {
              HapticFeedback.selectionClick();
              onFiltersChanged(
                filters.copyWith(journeysOnly: !filters.journeysOnly),
              );
            },
          ),
          const SizedBox(width: 8),
          ...kSymptomOptions.take(5).map((opt) {
            final (key, label) = opt;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _quickChip(
                label: label,
                selected: filters.symptoms.contains(key),
                onTap: () => _toggleSymptom(key),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _quickChip({
    required String label,
    IconData? icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.11)
              : const Color(0xFFF6F5F2),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.45)
                : const Color(0xFFE8E5DF),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? AppColors.primary : const Color(0xFF6B7280),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? AppColors.primary : const Color(0xFF2B2F36),
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full slide-up Symptom & Recovery Filter Bottom Sheet
Future<FeedFilterState?> showSymptomFilterSheet({
  required BuildContext context,
  required FeedFilterState initial,
}) {
  return showModalBottomSheet<FeedFilterState>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFFFFFFFF),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _SymptomFilterSheetBody(initial: initial),
  );
}

class _SymptomFilterSheetBody extends StatefulWidget {
  const _SymptomFilterSheetBody({required this.initial});

  final FeedFilterState initial;

  @override
  State<_SymptomFilterSheetBody> createState() =>
      _SymptomFilterSheetBodyState();
}

class _SymptomFilterSheetBodyState extends State<_SymptomFilterSheetBody> {
  static const Color _canvasColor = Color(0xFFFFFFFF);
  static const Color _dividerColor = Color(0xFFECEAE6);
  static const Color _inkPrimary = Color(0xFF0F1419);
  static const Color _inkBody = Color(0xFF2B2F36);
  static const Color _inkMuted = Color(0xFF6B7280);

  late FeedFilterState _draft;

  @override
  void initState() {
    super.initState();
    _draft = FeedFilterState(
      status: widget.initial.status,
      symptoms: Set<String>.from(widget.initial.symptoms),
      bodyArea: widget.initial.bodyArea,
      hasPhotosOnly: widget.initial.hasPhotosOnly,
      journeysOnly: widget.initial.journeysOnly,
      sortBy: widget.initial.sortBy,
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: _inkMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _selectableChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.11)
              : const Color(0xFFF6F5F2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.45)
                : const Color(0xFFE8E5DF),
            width: 0.95,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.primary : _inkBody,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _toggleRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _inkPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 2.5),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: _inkMuted,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(
              value: value,
              onChanged: (next) {
                HapticFeedback.selectionClick();
                onChanged(next);
              },
              activeThumbColor: Colors.white,
              activeTrackColor: AppColors.primary,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: const Color(0xFFE0DDD6),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE0DDD8),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filter Feed',
                      style: TextStyle(
                        color: _inkPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.35,
                      ),
                    ),
                  ),
                  if (_draft.hasAny)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _draft = const FeedFilterState());
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          'Reset',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(color: _dividerColor, height: 1, thickness: 0.85),

            // Filter sections
            Expanded(
              child: ListView(
                controller: scrollController,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                children: [
                  // 1. Recovery Status
                  _sectionLabel('Recovery Status'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _selectableChip(
                        label: 'All',
                        selected: _draft.status == null,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(clearStatus: true),
                        ),
                      ),
                      _selectableChip(
                        label: 'Healed',
                        selected: _draft.status == 'Healed',
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(status: 'Healed'),
                        ),
                      ),
                      _selectableChip(
                        label: 'Ongoing Treatment',
                        selected: _draft.status == 'Ongoing',
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(status: 'Ongoing'),
                        ),
                      ),
                      _selectableChip(
                        label: 'Just Asking',
                        selected: _draft.status == 'Asking',
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(status: 'Asking'),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),
                  const Divider(color: _dividerColor, height: 1, thickness: 0.8),
                  const SizedBox(height: 18),

                  // 2. Symptoms (multi-select)
                  _sectionLabel('Symptoms'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kSymptomOptions.map((opt) {
                      final (key, label) = opt;
                      final active = _draft.symptoms.contains(key);
                      return _selectableChip(
                        label: label,
                        selected: active,
                        onTap: () {
                          final next = Set<String>.from(_draft.symptoms);
                          if (active) {
                            next.remove(key);
                          } else {
                            next.add(key);
                          }
                          setState(
                            () => _draft = _draft.copyWith(symptoms: next),
                          );
                        },
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 22),
                  const Divider(color: _dividerColor, height: 1, thickness: 0.8),
                  const SizedBox(height: 18),

                  // 3. Body Area
                  _sectionLabel('Body Area'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _selectableChip(
                        label: 'Any Area',
                        selected: _draft.bodyArea == null,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(clearBodyArea: true),
                        ),
                      ),
                      ...kBodyAreaOptions.map((opt) {
                        final (key, label) = opt;
                        return _selectableChip(
                          label: label,
                          selected: _draft.bodyArea == key,
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(bodyArea: key),
                          ),
                        );
                      }),
                    ],
                  ),

                  const SizedBox(height: 22),
                  const Divider(color: _dividerColor, height: 1, thickness: 0.8),
                  const SizedBox(height: 14),

                  // 4. Visual & Journey toggles
                  _sectionLabel('Post Type'),
                  _toggleRow(
                    title: 'With Photos Only',
                    subtitle: 'Show posts with visual photos for comparison',
                    value: _draft.hasPhotosOnly,
                    onChanged: (val) => setState(
                      () => _draft = _draft.copyWith(hasPhotosOnly: val),
                    ),
                  ),
                  const Divider(color: _dividerColor, height: 1, thickness: 0.7),
                  _toggleRow(
                    title: 'Recovery Journeys Only',
                    subtitle: 'Show multi-step timelines with follow-up updates',
                    value: _draft.journeysOnly,
                    onChanged: (val) => setState(
                      () => _draft = _draft.copyWith(journeysOnly: val),
                    ),
                  ),

                  const SizedBox(height: 18),
                  const Divider(color: _dividerColor, height: 1, thickness: 0.8),
                  const SizedBox(height: 18),

                  // 5. Sort Results
                  _sectionLabel('Sort By'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kSortOptions.map((opt) {
                      final (key, label) = opt;
                      final effective =
                          _draft.sortBy.isEmpty ? 'relevance' : _draft.sortBy;
                      return _selectableChip(
                        label: label,
                        selected: effective == key,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(sortBy: key),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

            // Clean Apply Bar
            Container(
              decoration: const BoxDecoration(
                color: _canvasColor,
                border: Border(
                  top: BorderSide(color: _dividerColor, width: 0.85),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                  child: Material(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).pop(_draft);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: Center(
                          child: Text(
                            _draft.hasAny
                                ? 'Show Matching Posts (${_draft.activeCount} active)'
                                : 'Show All Posts',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
