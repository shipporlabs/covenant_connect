import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/app_config.dart';
import 'repositories/auth_repository.dart';
import 'routing/app_router.dart';
import 'services/secure_local_storage.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
    // Keeps the session token in the platform keychain rather than plain
    // SharedPreferences — see services/secure_local_storage.dart and §8
    // of the integration guide.
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      localStorage: SecureLocalStorage(),
    ),
  );

  runApp(const CovenantConnectApp());
}

class CovenantConnectApp extends StatefulWidget {
  const CovenantConnectApp({super.key});

  @override
  State<CovenantConnectApp> createState() => _CovenantConnectAppState();
}

class _CovenantConnectAppState extends State<CovenantConnectApp> {
  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;
  final _authRepository = AuthRepository();

  @override
  void initState() {
    super.initState();
    _listenForAuthDeepLinks();
  }

  /// Email confirmation and password-recovery links land back in the app
  /// as `covenantconnect://auth-callback?...` (see AppConfig and
  /// BACKEND_INTEGRATION.md for the native registration steps this still
  /// needs on each platform). Supabase exchanges the code in the URL for
  /// a session; `onAuthStateChange` in the router then reacts to it.
  void _listenForAuthDeepLinks() {
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      if (uri.scheme == AppConfig.authRedirectScheme) {
        _authRepository.handleDeepLink(uri);
      }
    });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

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
