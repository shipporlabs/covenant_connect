import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/app_config.dart';
import 'routing/app_router.dart';
import 'services/deep_links.dart';
import 'services/paystack_sheet.dart';
import 'services/pending_payment_watcher.dart';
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

  // v4.1: the card sheet needs initialising once at start-up.
  await PaystackSheet.initialize();

  runApp(const CovenantConnectApp());
}

class CovenantConnectApp extends StatefulWidget {
  const CovenantConnectApp({super.key});

  @override
  State<CovenantConnectApp> createState() => _CovenantConnectAppState();
}

class _CovenantConnectAppState extends State<CovenantConnectApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // v4.1 §6: a payment finished while the app was closed.
    WidgetsBinding.instance.addPostFrameCallback((_) => PendingPaymentWatcher.check());
    // v4.5 §9: covenantconnect://sound/<id> and the evening email link.
    DeepLinks.start(appRouter);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) PendingPaymentWatcher.check();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      scaffoldMessengerKey: PendingPaymentWatcher.messengerKey,
      title: 'Covenant Connect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: appRouter,
    );
  }
}
