import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'themes/app_theme.dart';
import 'themes/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Note: the Groq API key is no longer loaded here. It now lives
  // only as a secret on the `groq-proxy` Supabase Edge Function, so
  // it never ships inside the app bundle. See
  // supabase/functions/groq-proxy for details.

  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Keep Firebase login session after browser refresh/restart.
  if (kIsWeb) {
    await firebase_auth.FirebaseAuth.instance.setPersistence(
      firebase_auth.Persistence.LOCAL,
    );
  }

  // Initialize Supabase
  await Supabase.initialize(
    url: 'https://jlewykqvktuaiemkggmd.supabase.co',
    anonKey: 'sb_publishable_Xvm6xu4yUxBhdgbawCtL5A_E0C2tzYJ',
  );

  // Load the user's saved light/dark preference (defaults to dark,
  // MindMesh's original look, if nothing has been saved yet).
  await ThemeController.instance.load();

  runApp(const MindMeshApp());
}

class MindMeshApp extends StatelessWidget {
  const MindMeshApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeController.instance,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'MindMesh',
          theme: ThemeController.instance.isDark
              ? AppTheme.darkAcademia
              : AppTheme.lightAcademia,
          home: const AuthGate(),
        );
      },
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<firebase_auth.User?>(
      stream: firebase_auth.FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // Firebase is checking/restoring the saved session.
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        // User is already logged in.
        if (snapshot.hasData) {
          return const HomeScreen();
        }

        // No logged-in user.
        return const AuthScreen();
      },
    );
  }
}