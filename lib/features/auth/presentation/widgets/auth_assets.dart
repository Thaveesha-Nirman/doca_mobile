import 'package:material_ui/material_ui.dart';

/// Centralized ResizeImage providers so the splash preloader and all auth
/// screens hit the exact same ImageCache keys (zero re-decoding, zero pop-in).
abstract final class AuthAssets {
  static final ImageProvider docaLogo = ResizeImage(
    const AssetImage('assets/images/doca_logo.png'),
    width: 256,
  );

  static final ImageProvider welcomeHero = ResizeImage(
    const AssetImage('assets/images/welcome_hero.png'),
    width: 800,
  );

  static final ImageProvider signupHero = ResizeImage(
    const AssetImage('assets/images/signup_hero.png'),
    width: 800,
  );

  static final ImageProvider loginHero = ResizeImage(
    const AssetImage('assets/images/login_hero.png'),
    width: 800,
  );

  static final ImageProvider aliasAvatar = ResizeImage(
    const AssetImage('assets/images/alias_avatar.png'),
    width: 640,
  );

  static final ImageProvider demographicsAvatar = ResizeImage(
    const AssetImage('assets/images/demographics_avatar.png'),
    width: 640,
  );

  static final ImageProvider googleIcon = ResizeImage(
    const AssetImage('assets/icons/google.png'),
    width: 128,
  );

  static Future<void> precacheAll(BuildContext context) async {
    final providers = <ImageProvider>[
      docaLogo,
      welcomeHero,
      signupHero,
      loginHero,
      aliasAvatar,
      demographicsAvatar,
      googleIcon,
    ];

    await Future.wait(
      providers.map(
        (provider) => precacheImage(
          provider,
          context,
          onError: (_, _) {},
        ).catchError((_) {}),
      ),
    );
  }
}