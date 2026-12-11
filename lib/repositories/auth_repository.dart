import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'home_repository.dart';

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

  /// v3.5 §3 step 1: blacklisted emails can't register. Needs no
  /// signed-in member. Treats a failed check as "not blocked" so a
  /// hiccup here never stops a real sign-up; the server still refuses a
  /// blocked email itself.
  Future<bool> isEmailBlocked(String email) async {
    try {
      final result = await _client.rpc('is_email_blocked', params: {'_email': email});
      return result == true;
    } catch (_) {
      return false;
    }
  }

  /// v3.5 §3 step 2. Sends `full_name` (the profile is created from it)
  /// plus the Spotlight answers as user metadata. **No
  /// `emailRedirectTo`**: requests without a return address are the ones
  /// routed to the website's "Your email is confirmed" screen. The
  /// member isn't signed in until they confirm, so callers must show
  /// "Check your email" and never treat this as signed in.
  ///
  /// Throws [AccountExistsException] when the email already has a
  /// confirmed account (success with no session and empty identities).
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    Map<String, dynamic>? questionnaireAnswers,
  }) async {
    final response = await _auth.signUp(
      email: email,
      password: password,
      data: {
        ...?questionnaireAnswers,
        'full_name': fullName,
      },
    );
    final identities = response.user?.identities;
    if (response.session == null && identities != null && identities.isEmpty) {
      throw const AccountExistsException();
    }
    return response;
  }

  /// v3.5 §3: resend the sign-up confirmation email (no redirect).
  Future<void> resendConfirmation(String email) async {
    await _auth.resend(type: OtpType.signup, email: email);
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

  /// v3.5 §5: no `redirectTo` — the email opens the website's "Set a
  /// new password" screen and the member comes back to sign in.
  Future<void> sendPasswordResetEmail(String email) {
    return _auth.resetPasswordForEmail(email);
  }

  /// Called from the "set a new password" screen shown after the
  /// recovery deep link lands and `AuthChangeEvent.passwordRecovery`
  /// fires.
  Future<UserResponse> updatePassword(String newPassword) {
    return _auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> signOut() async {
    await _auth.signOut(scope: SignOutScope.local);
    HomeRepository.clearCache();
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

/// v3.5 §3: the email already has a confirmed account.
class AccountExistsException implements Exception {
  const AccountExistsException();
  @override
  String toString() => 'You already have an account. Sign in or reset your password.';
}

/// Plain-language messages for the auth errors listed in v3.5 §3–§5.
/// The same message is used for a wrong password and an unknown email,
/// on purpose.
String authErrorMessage(Object error) {
  if (error is AccountExistsException) return error.toString();
  if (error is AuthException) {
    final code = (error.code ?? '').toLowerCase();
    final status = error.statusCode ?? '';
    final msg = error.message.toLowerCase();
    if (code == 'invalid_credentials' || msg.contains('invalid login credentials')) {
      return 'Email or password is incorrect.';
    }
    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return 'Confirm your email first.';
    }
    if (code.contains('rate_limit') || status == '429') {
      return 'Please wait a few minutes and try again.';
    }
    if (error is AuthWeakPasswordException || code == 'weak_password' || msg.contains('weak')) {
      return 'That password is too weak or too common. Try a different one (at least 6 characters).';
    }
    if (code == 'user_already_exists' || msg.contains('already registered')) {
      return 'You already have an account. Sign in or reset your password.';
    }
    return error.message;
  }
  return error.toString();
}

/// True when sign-in failed only because the email isn't confirmed yet.
bool isEmailNotConfirmed(Object error) =>
    error is AuthException &&
    ((error.code ?? '') == 'email_not_confirmed' || error.message.toLowerCase().contains('email not confirmed'));
