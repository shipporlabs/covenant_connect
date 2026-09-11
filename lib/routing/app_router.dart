import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/splash/splash_screen.dart';
import '../screens/onboarding/welcome_screen.dart';
import '../screens/auth/sign_in_screen.dart';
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
/// shell entirely (the full-screen conversation view, splash, onboarding,
/// sign-in, and the questionnaire all hide the bottom nav per the design).
final rootNavigatorKey = GlobalKey<NavigatorState>();

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  routes: [
    GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/welcome', builder: (context, state) => const WelcomeScreen()),
    GoRoute(
      path: '/sign-in',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const SignInScreen(),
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
