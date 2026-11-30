import 'package:material_ui/material_ui.dart';

import 'alias_setup_screen.dart';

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
