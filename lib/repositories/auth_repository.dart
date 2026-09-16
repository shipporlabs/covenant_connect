import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';

/// Wraps every auth action described in §1 of the integration guide.
///
/// This repository never talks to any table directly for auth purposes —
/// Supabase Auth owns sign-up/sign-in/session state, and a database
/// trigger on the backend takes it from there (creating the profile row,
/// rejecting blocklisted emails, carrying in questionnaire metadata).
class AuthRepository {
  AuthRepository({GoogleSignIn? googleSignIn})
      : _googleSignIn = googleSignIn ??
            GoogleSignIn(
              // TODO: set the iOS client ID here (from GoogleService-Info.plist)
              // once the native Google project is configured. Android reads
              // its client ID from google-services.json automatically.
              scopes: const ['email'],
            );

  final GoogleSignIn _googleSignIn;

  SupabaseClient get _client => Supabase.instance.client;
  GoTrueClient get _auth => _client.auth;

  /// Null until a session exists — check this rather than assuming.
  User? get currentUser => _auth.currentUser;
  bool get isSignedIn => currentUser != null;

  /// Fires on sign-in, sign-out, token refresh, and password-recovery
  /// deep-link arrival. The router's redirect logic listens to this.
  Stream<AuthState> get onAuthStateChange => _auth.onAuthStateChange;

  /// Creates the auth user and hands the collected questionnaire answers
  /// to Supabase as user metadata — the backend trigger carries them into
  /// the new profile row once the member confirms their email and signs
  /// in for the first time. No profile exists before that (§1).
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    Map<String, dynamic>? questionnaireAnswers,
  }) {
    return _auth.signUp(
      email: email,
      password: password,
      data: questionnaireAnswers,
      emailRedirectTo: AppConfig.authRedirectUrl,
    );
  }

  Future<AuthResponse> signInWithPassword({required String email, required String password}) {
    return _auth.signInWithPassword(email: email, password: password);
  }

  /// Native Google flow feeding an ID token into `signInWithIdToken` — the
  /// guide is explicit that the browser broker flow is web-only and
  /// shouldn't be used here.
  Future<AuthResponse> signInWithGoogle() async {
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) {
      throw const AuthException('Google sign-in was cancelled.');
    }
    final googleAuth = await googleUser.authentication;
    final idToken = googleAuth.idToken;
    final accessToken = googleAuth.accessToken;
    if (idToken == null) {
      throw const AuthException('Google sign-in did not return an ID token.');
    }
    return _auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
  }

  Future<void> sendPasswordResetEmail(String email) {
    return _auth.resetPasswordForEmail(email, redirectTo: AppConfig.authRedirectUrl);
  }

  /// Called from the "set a new password" screen shown after the
  /// recovery deep link lands and `AuthChangeEvent.passwordRecovery`
  /// fires.
  Future<UserResponse> updatePassword(String newPassword) {
    return _auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Exchanges the deep-link URI for a session. Call this from the app's
  /// incoming-link handler for both the email-confirmation and
  /// password-recovery redirects.
  Future<void> handleDeepLink(Uri uri) async {
    await _auth.getSessionFromUrl(uri);
  }

  Future<void> signOut() async {
    await _auth.signOut();
    await _googleSignIn.signOut();
  }

  /// Store requirement (§1, §9): writes to `account_deletion_requests`.
  /// This table isn't in the app's forbidden-write list, so a direct
  /// insert is the intended path — the backend team processes the
  /// request from there.
  Future<void> requestAccountDeletion({String? reason}) async {
    final userId = currentUser?.id;
    if (userId == null) throw StateError('No signed-in user.');
    await _client.from('account_deletion_requests').insert({
      'user_id': userId,
      if (reason != null) 'reason': reason,
    });
  }
}
