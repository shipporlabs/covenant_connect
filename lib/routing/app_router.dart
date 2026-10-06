import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/splash/splash_screen.dart';
import '../screens/onboarding/welcome_screen.dart';
import '../screens/auth/sign_in_screen.dart';
import '../screens/auth/sign_up_screen.dart';
import '../screens/auth/confirm_pending_screen.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/auth/reset_link_sent_screen.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/questionnaire/spotlight_screen.dart';
import '../screens/questionnaire/spotlight_welcome_screen.dart';
import '../screens/home/home_dashboard_screen.dart';
import '../screens/events/events_screen.dart';
import '../screens/events/event_detail_screen.dart';
import '../screens/events/event_confirmed_screen.dart';
import '../screens/browse/browse_screen.dart';
import '../screens/profile/member_profile_screen.dart';
import '../screens/chat/chat_list_screen.dart';
import '../screens/chat/conversation_screen.dart';
import '../screens/sound/sound_screen.dart';
import '../screens/community/community_hub_screen.dart';
import '../screens/community/love_stories_screen.dart';
import '../screens/community/ask_learn_screen.dart';
import '../screens/community/daily_wisdom_screen.dart';
import '../screens/sound/sound_detail_screen.dart';
import '../screens/sound/now_playing_screen.dart';
import '../screens/sparks/sparks_screen.dart';
import '../screens/sparks/spark_detail_screen.dart';
import '../screens/sparks/send_spark_screen.dart';
import '../screens/sparks/spark_sent_screen.dart';
import '../screens/sparks/spark_orders_screen.dart';
import '../screens/notifications/notifications_screen.dart';
import '../screens/profile/profile_home_screen.dart';
import '../screens/membership/membership_screen.dart';
import '../screens/settings/profile_settings_screen.dart';
import '../screens/settings/blocked_members_screen.dart';
import '../screens/settings/receipts_screen.dart';
import '../widgets/app_bottom_nav.dart';
import '../repositories/messaging_repository.dart';
import '../services/public_api_client.dart';

/// Root navigator key — used by routes that must escape the bottom-nav
/// shell entirely (splash, onboarding, auth, questionnaire, the
/// full-screen conversation view, notifications, and settings all hide
/// the bottom nav per the design).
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
  '/questionnaire/welcome',
  '/auth/confirm-pending',
  '/auth/forgot-password',
  '/auth/reset-link-sent',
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
      path: '/auth/forgot-password',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/auth/reset-link-sent',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => ResetLinkSentScreen(email: state.extra as String?),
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
      routes: [
        GoRoute(
          path: 'welcome',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const SpotlightWelcomeScreen(),
        ),
      ],
    ),

    // The 5-tab shell: Home / Matches / Chats / Community / Profile. Each
    // branch keeps its own navigation stack so pushing a detail screen
    // (e.g. a member profile from Matches) still shows the bottom nav
    // underneath, exactly like the source designs.
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => _AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/home', builder: (context, state) => const HomeDashboardScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/matches',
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
            GoRoute(
              path: '/community',
              builder: (context, state) => const CommunityHubScreen(),
              routes: [
                GoRoute(path: 'love-stories', builder: (context, state) => const LoveStoriesScreen()),
                GoRoute(
                  path: 'events',
                  builder: (context, state) => const EventsScreen(),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => EventDetailScreen(eventId: state.pathParameters['id']!),
                      routes: [
                        GoRoute(
                          path: 'confirmed',
                          builder: (context, state) => EventConfirmedScreen(eventId: state.pathParameters['id']!),
                        ),
                      ],
                    ),
                  ],
                ),
                GoRoute(
                  path: 'sound',
                  builder: (context, state) => const SoundScreen(),
                  routes: [
                    GoRoute(
                      path: 'now-playing/:id',
                      builder: (context, state) => NowPlayingScreen(soundId: state.pathParameters['id']!),
                    ),
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => SoundDetailScreen(soundId: state.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(path: 'ask-and-learn', builder: (context, state) => const AskLearnScreen()),
                GoRoute(path: 'daily-wisdom', builder: (context, state) => const DailyWisdomScreen()),
                GoRoute(
                  path: 'sparks',
                  builder: (context, state) => const SparksScreen(),
                  routes: [
                    GoRoute(path: 'orders', builder: (context, state) => const SparkOrdersScreen()),
                    GoRoute(
                      path: 'sent/:orderId',
                      builder: (context, state) => SparkSentScreen(orderId: state.pathParameters['orderId']!),
                    ),
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => SparkDetailScreen(sparkId: state.pathParameters['id']!),
                      routes: [
                        GoRoute(
                          path: 'send',
                          builder: (context, state) => SendSparkScreen(sparkId: state.pathParameters['id']!),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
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
    // once you're inside a conversation, notifications, or settings.
    GoRoute(
      path: '/chats/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => ConversationScreen(otherProfileId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/notifications',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/profile/settings',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ProfileSettingsScreen(),
    ),
    GoRoute(
      path: '/profile/settings/blocked',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const BlockedMembersScreen(),
    ),
    GoRoute(
      path: '/profile/settings/receipts',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ReceiptsScreen(),
    ),
  ],
);

/// Wraps the active tab's navigator with the persistent bottom nav bar.
///
/// Also owns the Chats tab's unread-message badge: a stateful shell (not
/// just the Chats tab's own screen) is the only place that's mounted no
/// matter which tab is active, so this is where that count has to live if
/// it's going to show up while the member is sitting on Home, Browse,
/// Community or Profile rather than only once they open Chats.
class _AppShell extends StatefulWidget {
  const _AppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  // kNavItems order is Home, Matches, Chats, Community, Profile — see
  // app_bottom_nav.dart.
  static const int _chatsTabIndex = 2;

  final _messagingRepository = MessagingRepository();

  int _unreadMessages = 0;
  Timer? _unreadPollTimer;

  @override
  void initState() {
    super.initState();
    _refreshUnreadCount();
    // Same quiet-polling pattern as the Chats tab's own list (see
    // chat_list_screen.dart) — keeps the badge current even while the
    // member is on a different tab, without ever surfacing an error for
    // a background check they didn't ask for.
    _unreadPollTimer = Timer.periodic(const Duration(seconds: 25), (_) => _refreshUnreadCount());
  }

  @override
  void dispose() {
    _unreadPollTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Catch up immediately on switching into the Chats tab, rather than
    // waiting up to 25s for the next poll — e.g. right after coming back
    // from a conversation, where opening it marked that thread read
    // server-side (see MessagingRepository.fetchMessages) and the badge
    // should reflect that without delay.
    final enteredChats = oldWidget.navigationShell.currentIndex != _chatsTabIndex &&
        widget.navigationShell.currentIndex == _chatsTabIndex;
    if (enteredChats) _refreshUnreadCount();
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final result = await _messagingRepository.fetchConversations();
      if (mounted) setState(() => _unreadMessages = result.totalUnread);
    } on PublicEndpointNotExposedException {
      // Not deployed yet server-side — just show no badge rather than
      // spamming retries or an error the member never asked for.
    } catch (_) {
      // Silent: this is a background badge count, not a user-initiated
      // action, so there's nothing to show an error for here. The Chats
      // tab's own screen still reports a real failure when it's open.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: AppBottomNav(
        currentIndex: widget.navigationShell.currentIndex,
        onTap: (index) => widget.navigationShell.goBranch(
          index,
          initialLocation: index == widget.navigationShell.currentIndex,
        ),
        badgeCounts: {_chatsTabIndex: _unreadMessages},
      ),
    );
  }
}