# Backend Integration Notes

This app is wired to the real Covenant Connect Supabase backend as
described in the integration guide you supplied. This document is the
companion to that guide: what's actually wired up, what you still need
to configure natively, and — most importantly — every place this code
had to *guess* a column or table shape because the guide describes
things in prose rather than giving the exact schema. Cross-check every
item in §3 against `src/integrations/supabase/types.ts` once you have
read access to it.

## 1. What's wired up

| Area | Files |
| --- | --- |
| Config (URL, anon key, buckets) | `lib/config/app_config.dart` |
| Session storage (keychain-backed) | `lib/services/secure_local_storage.dart` |
| Signed URL caching | `lib/services/signed_url_cache.dart` |
| `/api/public/...` REST calls | `lib/services/public_api_client.dart` |
| Error surfacing ("read the error and show it") | `lib/services/backend_error.dart` |
| Auth (sign-up w/ metadata, sign-in, Google, reset, deletion) | `lib/repositories/auth_repository.dart` |
| Profile (`my_profile`, `profile_details`, presence) | `lib/repositories/profile_repository.dart` |
| Media (gallery, signed uploads, tier limits) | `lib/repositories/media_repository.dart` |
| Matching (`spotlight_candidates`, connect quotas, Pray & Connect, warm intro) | `lib/repositories/spotlight_repository.dart` |
| Messaging (gating check, send/fetch, Realtime, reactions, reports) | `lib/repositories/messaging_repository.dart` |
| Events (RSVP, `event_rsvp_board`) | `lib/repositories/events_repository.dart` |
| Sound (content, likes, saves) | `lib/repositories/sound_repository.dart` |
| Membership (live pricing, checkout, billing) | `lib/repositories/membership_repository.dart` |
| Notifications (bell feed, dynamic preferences) | `lib/repositories/notifications_repository.dart` |

Screens now call these repositories instead of `lib/data/mock_data.dart`
(which is down to just the questionnaire's static option list).

## 2. Native setup still required

### Deep links (email confirmation + password recovery)

The app listens for `covenantconnect://auth-callback` via the `app_links`
package (`lib/main.dart`). You still need to register that scheme
natively:

**Android** — add to `android/app/src/main/AndroidManifest.xml`, inside
the launch `<activity>`:
```xml
<intent-filter android:autoVerify="true">
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data android:scheme="covenantconnect" android:host="auth-callback" />
</intent-filter>
```

**iOS** — in Xcode, add a URL Type on the Runner target (or edit
`ios/Runner/Info.plist` directly):
```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLSchemes</key>
    <array><string>covenantconnect</string></array>
  </dict>
</array>
```

Then set both redirect URLs (`covenantconnect://auth-callback`) as
allowed redirect URLs in the Supabase Auth settings (Lovable will need
to do this, or grant you the access to).

### Google Sign-In

`lib/repositories/auth_repository.dart` uses `google_sign_in` to get a
native ID token, then calls `signInWithIdToken`. This needs:
- Android: `google-services.json` in `android/app/`, and the Android
  OAuth client ID configured in Google Cloud Console.
- iOS: the iOS OAuth client ID, reverse-client-id URL scheme added to
  Info.plist, and the client ID set on `GoogleSignIn(...)` in
  `auth_repository.dart` (there's a `TODO` marking exactly where).

Supabase's Google provider needs the corresponding Web client ID/secret
configured on their end (Lovable) to validate the ID token.

### `/api/public/...` host

`AppConfig.publicApiBaseUrl` is currently set to
`https://covenantconnect.app` as a guess — the integration guide doesn't
state this host explicitly. Confirm with the team before wiring up any
payment flow.

## 3. Schema assumptions to verify against `types.ts`

The guide describes every table's *purpose* but not always its exact
columns. Everywhere this code had to assume a column name, it's called
out in a doc comment at the point of use — this section just collects
them in one place so you can review them in one pass.

| Table | Assumed columns | Where |
| --- | --- | --- |
| `profiles` | `id`, `user_id`, `name`, `contact_email`, `phone`, `whatsapp`, `instagram`, `age`, `gender`, `location`, `denomination`, `church_role`, `profession`, `marital_status`, `goal`, `timeline`, `approach`, `values`, `interests`, `traits`, `membership_tier`, `is_verified`, `photo_url`, `preferred_min_age`, `preferred_max_age`, `last_active` | `lib/models/profile.dart` |
| `connection_requests` | `id`, `requester_profile_id`, `target_profile_id`, `status` — assumed **profile ids on both sides**, with RLS joining through `profiles.user_id = auth.uid()` | `lib/repositories/spotlight_repository.dart` |
| `warm_intro_requests` | `requester_profile_id`, `target_profile_id`, `note` | same file |
| `saved_matches` / `profile_likes` / `profile_views` | `user_id` (the acting member's own auth id) + `profile_id` (target) / `viewer_id` | same file |
| `messages` | `id`, `connection_id` (assumed FK to `connection_requests.id`), `sender_id`, `body`, `created_at` | `lib/models/message.dart`, `lib/repositories/messaging_repository.dart` |
| `community_events` | `id`, `title`, `starts_at`, `location`, `cover_path` | `lib/repositories/events_repository.dart` |
| `event_rsvps` | `event_id`, `user_id` | same file |
| `sound_content` | `id`, `title`, `category`, `duration_label`, `thumbnail_path`, `created_at` | `lib/repositories/sound_repository.dart` |
| `sound_likes` / `sound_saves` | `sound_id`, `user_id` | same file |
| `platform_settings` | rows keyed by `tier`, with `price_ngn`, `features_summary`, `is_most_chosen` | `lib/repositories/membership_repository.dart` |
| `notification_preferences` | unknown exact columns — **handled by rendering whatever boolean columns come back** rather than hard-coding names (see §4 below) | `lib/repositories/notifications_repository.dart`, `lib/screens/settings/profile_settings_screen.dart` |
| `spotlight_candidates()` return shape | `key`/`candidate_key`/`id`, `profile_id`, `name`, `age`, `location`, `marital_status`, `is_verified`, `tags`, `photo_url` | `lib/models/spotlight_candidate.dart` |

None of these need a client-side change if they're wrong — each is
isolated to the one file listed, so a mismatch is a one-file fix.

## 4. Deliberate design choices worth knowing about

- **Browse ≠ "all members".** The guide only exposes other members
  through `spotlight_candidates()`, `profile_details`, and
  `profile_media_for` — there's no general directory function. Browse
  now shows the day's curated spotlight deck, not a browsable directory
  of every member. If there *is* a browse-everyone function not
  mentioned in the guide, this screen is the one to change.
- **Settings' notification toggles are rendered dynamically** from
  whatever boolean columns `notification_preferences` returns, rather
  than a hard-coded list of switches — this was the only way to build
  something correct without knowing the exact column names. Once you
  have `types.ts`, you may prefer to replace this with a fixed list of
  switches with nicer copy than the auto-humanized column name.
- **Membership checkout is functional but unconfirmed.** `startCheckout`
  calls `POST /api/public/start-checkout`, which almost certainly
  doesn't exist yet per §4b of the guide. It throws a distinct
  `PublicEndpointNotExposedException` so the UI can tell "this isn't
  built yet" apart from a real error — raise the actual endpoint (and
  its exact request/response shape) as a ticket per the guide's working
  agreement before shipping payments.
- **Push notifications are out of scope**, per the guide's explicit
  instruction not to create tables ourselves — nothing here writes to a
  `device_tokens` table. Ask the backend team to add it (§7).
- **There's no bell/in-app-alerts UI yet.** `NotificationsRepository`
  (fetch, Realtime subscribe, mark-read) is ready to use, but no screen
  currently renders it — the source designs didn't include a
  notifications screen to build against. Add a bell icon (the
  `ScreenHeader` widget already has a `trailing` slot for this) and a
  simple list screen when you're ready.
- **The Apple/Google in-app-purchase question is unresolved** (§6's
  store policy warning) — `startCheckout`/`startGoldPassCheckout` assume
  Paystack web checkout for now. Revisit before shipping to either
  store.

## 5. Still not compiled

No Flutter/Dart SDK was available in the environment this was written
in, so none of this has been run through `flutter analyze` or
`flutter run`. It's been reviewed by hand — brace/paren balance, every
model field cross-checked against every screen's usage, every
repository method cross-checked against every call site — but that's a
substitute for a compiler, not a replacement. Run `flutter pub get &&
flutter analyze` first and treat this as a strong first draft.
