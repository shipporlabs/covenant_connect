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
import '../screens/browse/browse_screen.dart';
import '../screens/matches/matches_screen.dart';
import '../screens/profile/warm_intro_screen.dart';
import '../screens/settings/photos_screen.dart';
import '../screens/profile/member_profile_screen.dart';
import '../screens/chat/chat_list_screen.dart';
import '../screens/chat/conversation_screen.dart';
import '../screens/verification/verification_screen.dart';
import '../screens/sound/sound_screen.dart';
import '../screens/community/community_hub_screen.dart';
import '../screens/community/love_stories_screen.dart';
import '../models/love_story.dart';
import '../repositories/messaging_repository.dart';
import '../screens/community/love_story_detail_screen.dart';
import '../screens/community/ask_learn_screen.dart';
import '../screens/community/ask_question_screen.dart';
import '../screens/community/share_story_screen.dart';
import '../screens/points/points_screens.dart';
import '../models/points.dart';
import '../screens/community/daily_wisdom_screen.dart';
import '../screens/sound/sound_player_screen.dart';
import '../screens/sparks/sparks_screen.dart';
import '../screens/sparks/spark_detail_screen.dart';
import '../screens/sparks/send_spark_screen.dart';
import '../screens/sparks/spark_order_screen.dart';
import '../models/spark.dart';
import '../screens/sparks/spark_orders_screen.dart';
import '../screens/notifications/notifications_screen.dart';
import '../screens/profile/profile_home_screen.dart';
import '../screens/membership/membership_screen.dart';
import '../screens/settings/profile_settings_screen.dart';
import '../screens/settings/blocked_members_screen.dart';
import '../screens/settings/edit_profile_screen.dart';
import '../screens/settings/receipts_screen.dart';
import '../widgets/app_bottom_nav.dart';
import '../utils/questionnaire_store.dart';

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
    if (signedIn && (path == '/welcome' || path == '/sign-in' || path == '/sign-up' || path == '/auth/confirm-pending')) {
      // First sign-in after the Spotlight questions: the welcome screen
      // (13) saves the answers to the profile, then offers Add my photo.
      return PendingSpotlight.hasAnswers ? '/questionnaire/welcome' : '/home';
    }
    return null;
  },
  routes: [
    GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/welcome', builder: (context, state) => const WelcomeScreen()),
    GoRoute(
      path: '/sign-in',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => SignInScreen(email: state.extra is String ? state.extra as String : null),
    ),
    GoRoute(
      path: '/sign-up',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const SignUpScreen(),
    ),
    GoRoute(
      path: '/auth/confirm-pending',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => ConfirmPendingScreen(email: state.extra is String ? state.extra as String : null),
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
              // v3.4: the Matches tab is the tier-based `GET /matches`
              // deck; "Browse everyone" (`GET /members`) sits under it.
              path: '/matches',
              builder: (context, state) => MatchesScreen(browse: state.uri.queryParameters['view'] == 'browse'),
              routes: [
                GoRoute(path: 'browse', builder: (context, state) => const BrowseScreen()),
                GoRoute(
                  path: 'member/:id',
                  builder: (context, state) => MemberProfileScreen(
                    memberId: state.pathParameters['id']!,
                    // The deck passes the card's match % so the profile
                    // can show it (screen 67).
                    matchPercent: state.extra is int ? state.extra as int : null,
                  ),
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
                GoRoute(
                  path: 'love-stories',
                  builder: (context, state) => const LoveStoriesScreen(),
                  routes: [
                    // Screens 41–42 (before ':id' so "share" isn't read as an id).
                    GoRoute(
                      path: 'share',
                      builder: (context, state) => const ShareStoryScreen(),
                      routes: [
                        GoRoute(path: 'received', builder: (context, state) => const StoryReceivedScreen()),
                      ],
                    ),
                    GoRoute(
                      path: ':id',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (context, state) => LoveStoryDetailScreen(
                        storyId: state.pathParameters['id']!,
                        initial: state.extra is LoveStory ? state.extra as LoveStory : null,
                      ),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'events',
                  // v4.3: ?tab=upcoming|live|past picks the opening tab.
                  builder: (context, state) => EventsScreen(initialTab: state.uri.queryParameters['tab']),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => EventDetailScreen(eventId: state.pathParameters['id']!),
                      routes: [
                        // Old link from before v4.3 — the detail screen now
                        // shows "You're going" itself.
                        GoRoute(
                          path: 'confirmed',
                          builder: (context, state) => EventDetailScreen(eventId: state.pathParameters['id']!),
                        ),
                      ],
                    ),
                  ],
                ),
                GoRoute(
                  path: 'sound',
                  // v4.5: `?tab=mine|packs|challenges` opens a tab.
                  builder: (context, state) => SoundScreen(initialTab: state.uri.queryParameters['tab']),
                  routes: [
                    // Old link — the player is the only sound screen now.
                    GoRoute(
                      path: 'now-playing/:id',
                      builder: (context, state) => SoundPlayerScreen(soundId: state.pathParameters['id']!),
                    ),
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => SoundPlayerScreen(soundId: state.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'ask-and-learn',
                  builder: (context, state) => const AskLearnScreen(),
                  routes: [
                    // Screens 43–44.
                    GoRoute(
                      path: 'ask',
                      builder: (context, state) => AskQuestionScreen(initialCategory: state.extra is String ? state.extra as String : null),
                      routes: [
                        GoRoute(
                          path: 'sent',
                          builder: (context, state) => QuestionSentScreen(anonymous: state.extra != false),
                        ),
                      ],
                    ),
                  ],
                ),
                GoRoute(path: 'daily-wisdom', builder: (context, state) => const DailyWisdomScreen()),
                // Covenant Sparks — mobile API v4.0, paid in the app (v4.1).
                GoRoute(
                  path: 'sparks',
                  builder: (context, state) => const SparksScreen(),
                  routes: [
                    GoRoute(
                      path: 'orders',
                      builder: (context, state) => const SparkOrdersScreen(),
                      routes: [
                        GoRoute(
                          path: ':orderId',
                          builder: (context, state) => SparkOrderScreen(orderId: state.pathParameters['orderId']!),
                        ),
                      ],
                    ),
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => SparkDetailScreen(
                        sparkId: state.pathParameters['id']!,
                        initial: state.extra is SparkProduct ? state.extra as SparkProduct : null,
                      ),
                      routes: [
                        GoRoute(
                          path: 'send',
                          builder: (context, state) {
                            final extra = state.extra;
                            return extra is (SparkProduct, List<SparkRecipient>)
                                ? SendSparkScreen(sparkId: state.pathParameters['id']!, product: extra.$1, recipients: extra.$2)
                                : SendSparkScreen(sparkId: state.pathParameters['id']!);
                          },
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
                // Covenant Points, screens 56–61.
                GoRoute(
                  path: 'points',
                  builder: (context, state) => const PointsWalletScreen(),
                  routes: [
                    GoRoute(path: 'buy', builder: (context, state) => const BuyPointsScreen()),
                    GoRoute(path: 'unlocks', builder: (context, state) => const PointsUnlocksScreen()),
                    GoRoute(path: 'benefits', builder: (context, state) => const ActiveBenefitsScreen()),
                    GoRoute(path: 'activity', builder: (context, state) => const PointsActivityScreen()),
                    GoRoute(
                      path: 'added',
                      builder: (context, state) => state.extra is PointsPurchase
                          ? PointsAddedScreen(purchase: state.extra as PointsPurchase)
                          : const PointsWalletScreen(),
                    ),
                  ],
                ),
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
    // v3.7 screens 15–16. Top-level so the member profile underneath
    // keeps its own route data (match %).
    GoRoute(
      path: '/warm-intro/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => WarmIntroScreen(
        memberId: state.pathParameters['id']!,
        args: state.extra is WarmIntroArgs ? state.extra as WarmIntroArgs : null,
      ),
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
      path: '/profile/settings/edit',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const EditProfileScreen(),
    ),
    // Screens 72–75: your photos & intro video. Root-level like the other
    // settings pages: it's opened from Settings and Edit profile, which
    // already sit above the shell, and a shell route pushed from there
    // would land underneath them.
    GoRoute(
      path: '/profile/settings/photos',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const PhotosScreen(),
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
    // Screens 110–127: ID verification (v4.4).
    GoRoute(
      path: '/profile/verification',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const VerificationScreen(),
    ),
  ],
);

/// Wraps the active tab's navigator with the persistent bottom nav bar,
/// and keeps the Chats tab's unread badge fresh (silent 25s poll, plus a
/// refresh whenever the member opens the Chats tab).
class _AppShell extends StatefulWidget {
  const _AppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  static const _chatsTabIndex = 2;
  final _messagingRepository = MessagingRepository();
  int _unreadMessages = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshUnreadCount();
    _timer = Timer.periodic(const Duration(seconds: 25), (_) => _refreshUnreadCount());
  }

  @override
  void didUpdateWidget(covariant _AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationShell.currentIndex != widget.navigationShell.currentIndex &&
        widget.navigationShell.currentIndex == _chatsTabIndex) {
      _refreshUnreadCount();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final result = await _messagingRepository.fetchConversations();
      if (mounted && result.totalUnread != _unreadMessages) setState(() => _unreadMessages = result.totalUnread);
    } catch (_) {
      // Silent: a failed badge refresh should never surface to the member.
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    return Scaffold(
      body: shell,
      bottomNavigationBar: AppBottomNav(
        currentIndex: shell.currentIndex,
        badgeCounts: {_chatsTabIndex: _unreadMessages},
        onTap: (index) => shell.goBranch(index, initialLocation: index == shell.currentIndex),
      ),
    );
  }
}