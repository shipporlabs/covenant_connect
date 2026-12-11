/// Backend configuration, sourced directly from the integration guide.
///
/// The Supabase URL and publishable (anon) key are safe to ship in the
/// binary — every table is protected by row-level security, so the key
/// alone grants nothing. Never put the service role key here or anywhere
/// in this app; it is never issued to the mobile client (see
/// BACKEND_INTEGRATION.md §1 and §8).
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = 'https://wdhzporyppqhmjuocepp.supabase.co';

  static const String supabaseAnonKey = 'sb_publishable_NwouIamMGwqOJsHPJUBhUA_TGZv3zCd';

  /// Base host for the web-hosted `/api/public/...` endpoints. **Confirmed**
  /// by the v3 mobile API guide's own "Base URL" line — no longer a guess.
  /// (A preview host is also documented:
  /// `https://project--b4a286c2-30fa-4898-b842-5a987236a8f6-dev.lovable.app`
  /// — useful for testing against staging, not used by default here.)
  static const String publicApiBaseUrl = 'https://covenantconnect.app';

  /// Paystack **public** key for the in-app card sheet (mobile API v4.1
  /// §3). Safe to ship; never put the secret `sk_…` key in the app. Use
  /// the live key (`pk_live_…`) with the live website — a test key can't
  /// open a payment the live server created. Pass it at build time:
  ///   flutter build apk --dart-define=PAYSTACK_PUBLIC_KEY=pk_live_…
  /// Left empty, payments skip the sheet and open the in-app Paystack
  /// page instead (still inside the app).
  static const String paystackPublicKey = String.fromEnvironment('PAYSTACK_PUBLIC_KEY');

  /// Custom URL scheme this app registers for auth deep links (email
  /// confirmation return, password recovery return). You still need to
  /// register this scheme natively:
  ///   - Android: an <intent-filter> on the launch activity in
  ///     AndroidManifest.xml
  ///   - iOS: a URL Type in Info.plist / Runner target settings
  /// See BACKEND_INTEGRATION.md for the exact snippets.
  static const String authRedirectScheme = 'covenantconnect';
  static const String authRedirectHost = 'auth-callback';
  static const String authRedirectUrl = '$authRedirectScheme://$authRedirectHost';

  /// Storage buckets (§5). All are private — every read goes through a
  /// signed URL, never a public URL.
  static const String bucketProfilePhotos = 'profile-photos';
  static const String bucketProfileMedia = 'profile-media';
  static const String bucketChatAttachments = 'chat-attachments';
  static const String bucketIdentityDocuments = 'identity-documents';
  static const String bucketEventMedia = 'event-media';
  static const String bucketSoundThumbnails = 'sound-thumbnails';

  /// Sparks marketplace buckets (v2 guide §10): listing cover images,
  /// digital delivery files, and dispute evidence uploads.
  static const String bucketSparkImages = 'spark-images';
  static const String bucketSparkAssets = 'spark-assets';
  static const String bucketSparkEvidence = 'spark-evidence';

  /// How long a signed URL stays valid before SignedUrlCache re-requests
  /// one. Kept comfortably under Supabase's own expiry so a slow render
  /// never uses a stale link.
  static const int signedUrlLifetimeSeconds = 3600;
}
