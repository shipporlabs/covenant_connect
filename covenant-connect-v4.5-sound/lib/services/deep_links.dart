import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Opens in-app links (v4.5 §9):
///   covenantconnect://sound/<id>                    → the player
///   https://covenantconnect.app/sound/<id>          → the player
///   …/dashboard/sound?sound=<id> (evening email)    → the player
///   …/dashboard/sound                               → The Covenant Sound
/// Auth links (covenantconnect://auth-callback) are left to Supabase.
class DeepLinks {
  DeepLinks._();

  static StreamSubscription<Uri>? _sub;

  static void start(GoRouter router) {
    _sub ??= AppLinks().uriLinkStream.listen((uri) => _open(router, uri), onError: (_) {});
  }

  /// The in-app location for [uri], or null when it isn't ours.
  static String? routeFor(Uri uri) {
    final segments = [
      if (uri.scheme == 'covenantconnect' && uri.host.isNotEmpty) uri.host,
      ...uri.pathSegments.where((s) => s.isNotEmpty),
    ];
    if (uri.scheme != 'covenantconnect' && !uri.host.endsWith('covenantconnect.app')) return null;
    if (segments.length >= 2 && segments[0] == 'sound') return '/community/sound/${segments[1]}';
    final i = segments.indexOf('sound');
    if (i > 0 && segments[i - 1] == 'dashboard') {
      final id = uri.queryParameters['sound'];
      return id != null && id.isNotEmpty ? '/community/sound/$id' : '/community/sound';
    }
    return null;
  }

  static Future<void> _open(GoRouter router, Uri uri) async {
    final route = routeFor(uri);
    if (route == null) return;
    // Cold start: let the splash screen finish choosing where to land.
    for (var i = 0; i < 40; i++) {
      final here = router.routerDelegate.currentConfiguration.uri.path;
      if (here != '/splash' && here.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (Supabase.instance.client.auth.currentUser == null) return;
    router.push(route);
  }
}
