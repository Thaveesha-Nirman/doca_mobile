import 'package:material_ui/material_ui.dart';

import 'auth_welcome_screen.dart';

class SignUpScreen extends StatelessWidget {
  const SignUpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthWelcomeScreen(initialPage: AuthFlowPage.signUp);
  }
}