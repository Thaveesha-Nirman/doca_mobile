import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/services/push_notification_service.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await PushNotificationService.instance.initialize();
  }

  // Preload Liquid Glass shaders asynchronously before Frame 1
  await LiquidGlassWidgets.initialize();
/// Initializes Flutter, Firebase, notifications, and app-wide services before launching the application.
  runApp(
    LiquidGlassWidgets.wrap(
      adaptiveQuality: false,
      respectSystemAccessibility: false,
      theme: const GlassThemeData.ios26(),
      brightnessResolver: Theme.maybeBrightnessOf,
      child: const DocaApp(),
    ),
  );
}/// Initializes Firebase, push notifications, and Liquid Glass before launching the configured Doca application.
