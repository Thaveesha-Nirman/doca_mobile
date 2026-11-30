import 'package:material_ui/material_ui.dart';

import 'alias_setup_screen.dart';
/// Opens the onboarding flow at the demographics step while preserving the
/// alias selected by the user.

class DemographicsSetupScreen extends StatelessWidget {
  const DemographicsSetupScreen({
    super.key,
    required this.alias,
  });

  final String alias;

  @override
  Widget build(BuildContext context) {
    return AliasSetupScreen(
      initialStep: OnboardingStep.demographics,
      initialAlias: alias,
    );
  }
}
/// Displays the demographics setup step using the user's selected alias.
