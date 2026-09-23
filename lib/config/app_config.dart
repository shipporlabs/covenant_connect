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

  /// Base host for the web-hosted `/api/public/...` endpoints (§4b, §6).
  /// The integration guide doesn't state this host explicitly — it's
  /// assumed to be the production web app. Confirm with the Covenant
  /// Connect team and update this before wiring up checkout/billing calls.
  static const String publicApiBaseUrl = 'https://covenantconnect.app';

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
