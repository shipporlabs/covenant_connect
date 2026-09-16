import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persists the Supabase session in the platform keychain (iOS Keychain /
/// Android Keystore-backed EncryptedSharedPreferences) instead of the
/// package's SharedPreferences default.
///
/// The integration guide is explicit: storing personal data or tokens
/// outside the platform keychain/secure storage is a hard boundary (§8) —
/// this is what keeps the session token compliant with that.
///
/// Note: this overrides supabase_flutter's `LocalStorage` abstract class.
/// If a future supabase_flutter major version changes that interface,
/// update the overrides below to match — the shape (init/read/write/clear
/// a single session string) is unlikely to change even if method names do.
class SecureLocalStorage extends LocalStorage {
  const SecureLocalStorage();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _key = 'covenant_connect.supabase.session';

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<bool> hasAccessToken() async => (await _storage.read(key: _key)) != null;

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _key, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);
}
