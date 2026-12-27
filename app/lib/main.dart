import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/config_error_screen.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _supabasePublishableKey =
    String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final missingKeys = <String>[
    if (_supabaseUrl.trim().isEmpty) 'SUPABASE_URL',
    if (_supabasePublishableKey.trim().isEmpty) 'SUPABASE_PUBLISHABLE_KEY',
  ];

  if (missingKeys.isNotEmpty) {
    runApp(ScoutInboxApp(missingConfigKeys: missingKeys));
    return;
  }

  // Gracefully skip Firebase until `google-services.json` / `GoogleService-Info.plist` is added.
  try {
    await Firebase.initializeApp();
  } catch (err) {
    debugPrint('Firebase not initialized (running without push for now): $err');
  }

  await Supabase.initialize(
    url: _supabaseUrl.trim(),
    publishableKey: _supabasePublishableKey.trim(),
  );

  runApp(const ScoutInboxApp());
}

class ScoutInboxApp extends StatelessWidget {
  const ScoutInboxApp({
    super.key,
    this.missingConfigKeys = const [],
  });

  final List<String> missingConfigKeys;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF38BDF8),
        brightness: Brightness.dark,
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
    );

    return MaterialApp(
      title: 'Morning Scout',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: missingConfigKeys.isNotEmpty
          ? ConfigErrorScreen(missingKeys: missingConfigKeys)
          : const _AuthGate(),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session == null) {
          return const LoginScreen();
        }
        return HomeShell(user: session.user);
      },
    );
  }
}
