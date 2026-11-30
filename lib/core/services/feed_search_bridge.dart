import 'package:flutter/foundation.dart';

class FeedSearchBridge {
  FeedSearchBridge._();
  // Provides one shared bridge for communication between application screens.
  static final FeedSearchBridge instance = FeedSearchBridge._();

  /// Fires whenever another tab (like Scan) wants Home to filter by a keyword.
  final ValueNotifier<String?> pendingSearchQuery = ValueNotifier<String?>(null);

  /// Fires to tell MainNavigationScreen to switch to a specific tab index.
  final ValueNotifier<int?> requestedTabIndex = ValueNotifier<int?>(null);

  void openHomeWithSearch(String query) {
    // Cleans the keyword before sending it to the Home feed.
    final clean = query.trim();
    if (clean.isEmpty) return;

    // Reset first so re-scanning the same keyword ("acne") always re-triggers
    pendingSearchQuery.value = null;
    pendingSearchQuery.value = clean;

    requestedTabIndex.value = null;
    requestedTabIndex.value = 0; // Home tab
  }
}
