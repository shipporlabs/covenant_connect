import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The backend is the authority on every rule (quotas, gating, moderation,
/// row-level security). When it refuses something, the guide's instruction
/// is explicit: "read the error and show it" — not to guess a friendlier
/// client-side message that might mask what actually happened.
class BackendError {
  BackendError._();

  /// Turns any exception thrown by a Supabase call into a message worth
  /// showing the member.
  static String messageFor(Object error) {
    if (error is AuthException) return error.message;
    if (error is PostgrestException) return error.message;
    if (error is StorageException) return error.message;
    return error.toString();
  }

  static void showSnackBar(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(messageFor(error))),
    );
  }
}
