import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/splash/splash_screen.dart';
import '../screens/onboarding/welcome_screen.dart';
import '../screens/auth/sign_in_screen.dart';
import '../screens/auth/sign_up_screen.dart';
import '../screens/auth/confirm_pending_screen.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/questionnaire/spotlight_screen.dart';
import '../screens/events/events_screen.dart';
import '../screens/browse/browse_screen.dart';
import '../screens/profile/member_profile_screen.dart';
import '../screens/chat/chat_list_screen.dart';
import '../screens/chat/conversation_screen.dart';
import '../screens/sound/sound_screen.dart';
import '../screens/profile/profile_home_screen.dart';
import '../screens/membership/membership_screen.dart';
import '../screens/settings/profile_settings_screen.dart';
import '../widgets/app_bottom_nav.dart';

/// Root navigator key — used by routes that must escape the bottom-nav
/// shell entirely (splash, onboarding, auth, questionnaire, the
/// full-screen conversation view, and settings all hide the bottom nav
/// per the design).
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Screens reachable without a session. Everything else redirects to
/// /welcome if there's no signed-in user — see the router's `redirect`
/// callback below.
const _publicPaths = {
  '/splash',
  '/welcome',
  '/sign-in',
  '/sign-up',
  '/questionnaire',
  '/auth/confirm-pending',
  '/auth/reset-password',
};

/// Turns Supabase's auth stream into a `Listenable` go_router can use to
/// re-run its redirect logic whenever sign-in/sign-out/token-refresh/
/// password-recovery happens — without this, the router would only
/// re-evaluate on navigation, not on background auth changes.
class AuthChangeNotifier extends ChangeNotifier {
  AuthChangeNotifier() {
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        // Recovery deep link just landed — send them straight to the
        // "set a new password" screen regardless of where they were.
        final ctx = rootNavigatorKey.currentContext;
        if (ctx != null) GoRouter.of(ctx).go('/auth/reset-password');
      }
      notifyListeners();
    });
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  refreshListenable: AuthChangeNotifier(),
  redirect: (context, state) {
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    final path = state.matchedLocation;

    if (path == '/splash') return null; // splash decides its own destination

    if (!signedIn && !_publicPaths.contains(path)) return '/welcome';
    if (signedIn && (path == '/welcome' || path == '/sign-in' || path == '/sign-up')) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/welcome', builder: (context, state) => const WelcomeScreen()),
    GoRoute(
      path: '/sign-in',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const SignInScreen(),
    ),
    GoRoute(
      path: '/sign-up',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const SignUpScreen(),
    ),
    GoRoute(
      path: '/auth/confirm-pending',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => ConfirmPendingScreen(email: state.extra as String?),
    ),
    GoRoute(
      path: '/auth/reset-password',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ResetPasswordScreen(),
    ),
    GoRoute(
      path: '/questionnaire',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const SpotlightScreen(),
    ),

    // The 5-tab shell. Each branch keeps its own navigation stack so
    // pushing a detail screen (e.g. a member profile from Browse) still
    // shows the bottom nav underneath, exactly like the source designs.
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => _AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/home', builder: (context, state) => const EventsScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/browse',
              builder: (context, state) => const BrowseScreen(),
              routes: [
                GoRoute(
                  path: 'member/:id',
                  builder: (context, state) => MemberProfileScreen(memberId: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/chats', builder: (context, state) => const ChatListScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/sound', builder: (context, state) => const SoundScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileHomeScreen(),
              routes: [
                GoRoute(path: 'membership', builder: (context, state) => const MembershipScreen()),
              ],
            ),
          ],
        ),
      ],
    ),

    // Escapes the shell — matches the design, which shows no bottom nav
    // once you're inside a conversation or the settings screen.
    GoRoute(
      path: '/chats/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => ConversationScreen(conversationId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/profile/settings',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ProfileSettingsScreen(),
    ),
  ],
);

/// Wraps the active tab's navigator with the persistent bottom nav bar.
class _AppShell extends StatelessWidget {
  const _AppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: AppBottomNav(
        currentIndex: navigationShell.currentIndex,
        onTap: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
      ),
    );
  }
}
