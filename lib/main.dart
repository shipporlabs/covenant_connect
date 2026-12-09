import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/app_config.dart';
import 'routing/app_router.dart';
import 'utils/questionnaire_store.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
    // v3.5: sign-up confirmation and password reset now finish on the
    // website, never back in the app. PKCE can't work for that — its
    // one-time code can only be exchanged on the phone that started the
    // request, which is why those links "could not be used" before. The
    // implicit flow lets the website screens complete them.
    authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit),
  );

  // Spotlight answers survive the trip to the email app and back.
  await PendingSpotlight.load();

  runApp(const CovenantConnectApp());
}

class CovenantConnectApp extends StatefulWidget {
  const CovenantConnectApp({super.key});

  @override
  State<CovenantConnectApp> createState() => _CovenantConnectAppState();
}

class _CovenantConnectAppState extends State<CovenantConnectApp> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Covenant Connect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: appRouter,
    );
  }
}
