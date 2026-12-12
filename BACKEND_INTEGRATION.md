# Backend Integration Notes

This app is wired to the real Covenant Connect Supabase backend as
described in the integration guide you supplied. This document is the
companion to that guide: what's actually wired up, what you still need
to configure natively, and — most importantly — every place this code
had to *guess* a column or table shape because the guide describes
things in prose rather than giving the exact schema. Cross-check every
item in §3 against `src/integrations/supabase/types.ts` once you have
read access to it.

## 0. September 2026 rewrite against the v2 integration guide

Everything below this section was written against **v1** of the
integration guide, which described tables in prose without giving exact
schemas — so this app's first pass had to *guess* a lot of column and
table names (flagged throughout as "assumed"). On 21 September 2026 the
Covenant Connect team supplied a **v2 guide**, "generated from the live
database and running code, so every table, column and rule matches the
system as it is today." That guide confirmed nearly every one of those
guesses was wrong in specific, checkable ways, and the whole app was
rewritten against it. The old §3 table below is kept for history but is
now **superseded** — treat this section as the current source of truth
and the rest of the document as background on *why* things are shaped
the way they are, not as the current schema.

**The identity map that matters most:** `profiles.id` (not
`auth.users.id`) is the key almost every table uses. `profiles.user_id`
is the only link back to the auth account. Several v1-era repositories
wrongly used the auth user id where a `profiles.id` was required.

**Corrected in this pass (real column/table names, all confirmed by v2):**

| Area | Was assumed (v1) | Actually is (v2) |
| --- | --- | --- |
| Profile | `name`, `values`, `preferred_min_age/max_age`, `last_active` | `full_name`, `core_values`, `match_age_min/max`, `last_seen_at` |
| Media ownership | `profile_media.user_id` | `profile_media.profile_id` (no `user_id` column exists at all) |
| Connections | `connection_requests.requester_profile_id`/`target_profile_id` | `requester_id`/`addressee_id` |
| Likes/views | `user_id`/`profile_id` | `profile_likes.liker_id`/`liked_id`, `profile_views.viewer_id`/`viewed_id` |
| Saved matches | a target-profile-id column | `saved_matches` has only `profile_id` (me) + `candidate_key` (text) — no target-profile FK at all |
| Messaging | `messages.connection_id` (a thread FK) | **no such column** — a thread is just `sender_id`/`recipient_id` (both `profiles.id`) compared directly |
| Message reactions/reports | `user_id` | `profile_id` |
| Events | `host_name`, `format_label`, `is_online`, `cover_path` | `host`, (`type`+`time_label` composed client-side), derived from `format == 'virtual'`, `cover_image_path`/`cover_image_url` |
| Event RSVPs | `event_rsvps.user_id`, insert/delete | `profile_id`, and RSVPs are `status` transitions (`going`/`cancelled`), not row insert/delete |
| Ask & Learn | invented question/article split with `answer_count`/`minutes_read`/`featured` | a single Q&A feed: `question`/`answer`/`author`/`likes`/`asked_by` |
| Daily Wisdom | calendar `date` + `reference` | `date_label` is a sequential "Day N" label tied to `sort_order`, not a calendar date; `wisdom_saves` stores only `wisdom_id` + `reflection_note` (no privacy toggle, no duplicated verse text) |
| Covenant Sound | self-hosted audio, `sound_packs` (curated bundles), `sound_challenge_participants` | YouTube-based (`youtube_url`/`thumbnail_url`), `sound_categories` (fixed library sections, not member bundles), per-day progress in `sound_challenge_progress` (no participants table) |
| Sound likes/saves/reflections | `sound_id`/`user_id` | `content_id`/`profile_id` |
| Sparks marketplace | one flat `sparks` table | `vendors` + `spark_services` + `spark_orders`, with real commission/refund/dispute tracking — see §3 below |
| Membership pricing | `platform_settings` table | **doesn't exist at all** — see §3 |
| Notifications | `user_id`, `body`, `read` boolean | `profile_id`, `description`, `read_at` timestamp |
| Love Stories | `couple_names`, `status_label`, `cover_path`, `featured`, separate `love_story_submissions` table | `couple`, `detail`, `media_path`/`media_url`, no `featured` column, and members insert straight into `love_stories` itself (no staging table) |

New confirmed systems added in v2 that the app now uses at least
partially: **Covenant Points** (`credit_wallets`, `credit_ledger`,
`credit_purchases`, `credit_boosts`, `covenant_points_events`, plus RPCs
`my_credit_wallet()`, `my_boosts()`, `spend_credits()`, `buy_boost()`),
**phone-number sharing** (`request_phone_exchange`/
`respond_phone_exchange`/`revoke_phone_exchange`/`phone_exchange_for`),
and **genotype** on `profiles`. Only the Covenant Points wallet total is
wired up so far (`ProfileRepository.covenantPointsTotal()`); the rest
are confirmed-available RPCs not yet called from any screen.

## 0b. September 2026, second pass — the v3 mobile API guide (matches, members, checkout)

A follow-up guide, "Covenant Connect – Mobile API v3 (Matches, Members,
Checkout)", supplied a few days after the v2 rewrite above, confirms
three REST endpoints under `/api/public/mobile/...` that replace guesses
this app was still carrying:

| Was | Now (confirmed by v3) |
| --- | --- |
| `spotlight_candidates()` / `spotlight_candidate_details()` / `spotlight_resolve_candidate()` RPCs (flagged "not confirmed" in the v2 pass) | `GET /api/public/mobile/matches` — returns real `profiles.id` directly on every row, no candidate-key indirection or resolve step. The v3 guide is explicit: "Don't try to rebuild them from raw tables. Call these endpoints instead." |
| Browse screen showing the day's Spotlight deck (no "browse everyone" existed) | `GET /api/public/mobile/members` — a real, paginated, server-filtered "browse everyone" list, with `allowed_filters`/`ignored_filters` telling you which filters the member's plan supports |
| `POST /api/public/start-checkout` (guessed path, guessed `{tier}` body, guessed `authorization_url` response key) | `POST /api/public/mobile/checkout` — confirmed body shape for both `kind:"membership"` and `kind:"points"`, confirmed `{"url": "..."}` response, confirmed `400 {"error":"..."}` error shape, confirmed the 7-Day Gold Pass is exactly `tier:"gold", interval:"week"` |
| No payment-confirmation polling at all | `GET /api/public/mobile/checkout-status` — poll every 3s for up to 60s after the checkout webview closes; the webhook (not the poll) is still the only thing that actually grants anything |
| `AppConfig.publicApiBaseUrl` marked "assumed" | **Confirmed** — the v3 guide states it directly as its own "Base URL" line |
| `401` handling (none) | Confirmed troubleshooting note: "the token has expired. Call `supabase.auth.refreshSession()`" — `PublicApiClient` now does this automatically, once, before giving up |
| `Profile.photoUrl`/`MatchCard.photoUrl` treated as a bucket-relative storage path everywhere it was passed to `MemberAvatar` | **Wrong** — v3's example rows show `"photo_url":"https://…"`, a full URL already (matching the v2 guide's own upload note: "store the signed link on `profiles.photo_url`"). `MemberAvatar` now detects an `http(s)` value and renders it directly instead of trying to sign it as a path — fixed at the widget level so every call site benefits without individual changes |

Files touched in this pass: `lib/services/public_api_client.dart` (401
refresh-and-retry, structured `{"error":"..."}` parsing), `lib/repositories/membership_repository.dart`
(`startCheckout`/`startGoldPassCheckout`/new `startPointsCheckout`/new
`checkoutStatus`), `lib/models/checkout_status.dart` (new),
`lib/screens/membership/membership_screen.dart` (actually opens the
checkout URL via `url_launcher` and polls status on app resume, plus a
"Buy Covenant Points" bundle picker), `lib/repositories/spotlight_repository.dart`
(`fetchMatches`/`fetchMembers` replacing the three RPC calls),
`lib/models/match_card.dart` and `lib/models/members_result.dart` (new,
replacing `lib/models/spotlight_candidate.dart`, deleted),
`lib/screens/home/home_dashboard_screen.dart` (locked-card blur/initial/
Upgrade treatment per the guide's explicit UI instruction),
`lib/screens/browse/browse_screen.dart` (rebuilt as a real paginated
member browser), `lib/screens/profile/member_profile_screen.dart`
(simplified — no more candidate resolution before loading a profile),
and `lib/widgets/member_avatar.dart` (the URL-vs-storage-path fix
above).

**Still unconfirmed after v3:** the Covenant Points bundle identifiers
(`startPointsCheckout`'s `bundle` param) — the guide confirms the
request *shape* (`{"kind":"points","bundle":"240","currency":"NGN"}`)
but not the actual set of bundles on sale, so the "Buy Covenant Points"
picker on Membership offers a placeholder guess (`60`/`150`/`240`/`500`)
pending the real list from the team. Membership pricing itself is
likewise still unconfirmed (see §3) — v3 is a matches/members/checkout
guide, not a pricing one.

## 0c. September 2026, third pass — v3.1 guide adds the single-profile endpoint + an RPC param-name fix

A revised copy of the v3 guide ("Mobile API v3 (Matches, Members,
Checkout)", v3.1) added one new section, "Member profile (view one
person)", plus a troubleshooting note that explains a real,
previously-undiagnosed error class this app was almost certainly
hitting:

| Was | Now (confirmed by v3.1) |
| --- | --- |
| `ProfileRepository.profileDetails()` calling `rpc('profile_details', {'profile_id': id})`, and `MediaRepository.profileMediaFor()` calling `rpc('profile_media_for', {'profile_id': id})` | **Wrong param name** — the guide's troubleshooting note is explicit: "if you call the lookup directly, the argument name starts with an underscore" — `_profile_id`, not `profile_id` (and `_partner_id` for `phone_exchange_for`, not called anywhere in this app). The unprefixed name is exactly what produces `Could not find the function public.profile_details(profile_id)`. Both RPC calls are now fixed to pass `_profile_id`. |
| `MemberProfileScreen._load()` calling `profileDetails()` + `profileMediaFor()` + a separate fire-and-forget `recordProfileView()` | `GET /api/public/mobile/profile?id=<profile uuid>` — one confirmed call returns `{ profile, media, shared_answers, is_me, connection, can_message, blocked, contact_unlocked, phone_unlocked, phone_exchange }` and **records the view automatically**, so the manual `recordProfileView()` call is gone (it would just double-record the view otherwise). New `ProfileRepository.fetchMobileProfile(id)` wraps this call; new `lib/models/member_profile_detail.dart` (`MemberProfileDetail`) models the response. |
| No way to know whether a Pray & Connect request was already sent, or whether the two members are blocked, before tapping the button | `connection` (`none`/`pending`/`accepted`) and `blocked` now come back with the profile fetch. `MemberProfileScreen` disables "Pray & Connect" and relabels it ("Request sent" / "Connected") once `connection != 'none'`, and shows a small "can't connect right now" notice when `blocked` is true. |
| A blocked/hidden/suspended profile had no defined client behavior | The guide states this endpoint returns a plain `404` for those. Since `PublicApiClient` otherwise treats any `404` as "route not built yet" (`PublicEndpointNotExposedException`), `fetchMobileProfile` catches that specifically and rethrows `ProfileUnavailableException`, which the screen shows as "This profile isn't available." instead of a generic load error. |

The old `profileDetails()`/`profileMediaFor()` RPC calls are kept (with
the param-name fix applied) for the lighter-weight lookups elsewhere
that only need a bare profile row — `send_spark_screen.dart`,
`chat_list_screen.dart`, `conversation_screen.dart` — since the v3.1
guide's REST endpoint returns a larger, differently-shaped payload than
those call sites need.

Instagram/email (Silver+) and phone/WhatsApp (Gold+) visibility rules
are unchanged from the v2 guide's §5 — the v3.1 guide just confirms the
same ladder applies to this endpoint's `profile` field, plus the new
detail that `shared_phone` only appears once both members agree to a
phone exchange (`phone_exchange`, shape not pinned down further by the
guide — passed through as a raw map).

Files touched in this pass: `lib/repositories/profile_repository.dart`
(`_profile_id` fix, new `fetchMobileProfile`, new
`ProfileUnavailableException`), `lib/repositories/media_repository.dart`
(`_profile_id` fix on `profileMediaFor`), `lib/models/member_profile_detail.dart`
(new), `lib/screens/profile/member_profile_screen.dart` (rebuilt `_load()`
around the new endpoint; connection-aware Pray & Connect button; blocked
notice; unavailable-profile message).

## 0d. September 2026, fourth pass — Browse filter rework + design pass

No new backend endpoint here — `GET /api/public/mobile/members` already
accepted `gender`/`goal`/`denomination`/`location`/`timeline`/
`faith_level`/`age_min`/`age_max`/`verified` (v3 guide), and
`SpotlightRepository.fetchMembers` already had all of those as named
params. The gap was entirely on the client: `BrowseScreen` only ever
sent `search` and `verified` — every other confirmed filter param was
plumbed through the repository but never surfaced in the UI.

`lib/screens/browse/browse_screen.dart` was reworked to close that gap
and match the design:

- A scrollable quick-filter chip row — **All**, **Verified**, a popular
  location preset ("Lagos"), a popular timeline preset ("Within a
  year") — each a one-tap toggle that sets/clears exactly one
  `fetchMembers(...)` param. These preset values aren't the only values
  the fields accept; they're quick shortcuts to match the design.
- A **Filters** chip opens a bottom sheet for anything not covered by
  the quick chips: free-text location/denomination, and picker rows for
  timeline, gender and faith level, plus an age range.
- Any filter field the server reports in `ignored_filters` shows a lock
  icon (on its quick chip and inside the sheet) and explains the
  upgrade instead of silently sending a value the server will drop.
  This is a real behavior change from before, where `ignoredFilters`
  was only used for the denomination filter specifically.
- The member card's name/location/tag block was tightened — the
  footer's padding went from `space3` (16dp) all around to
  `space2`/`space1` (10.7dp / 5.3dp), and the "Verified" tag no longer
  reserves a full row when a member isn't verified — to match the
  design's text sitting close to the photo instead of floating in a
  tall footer.

**Still unconfirmed:** the actual set of values `goal`, `timeline`,
`gender`, `denomination` and `faith_level` accept — the v3/v3.1 guides
confirm the query param names but not an enum for any of them, so the
"Filters" sheet's option lists (`_timelineOptions`, `_genderOptions`,
`_faithLevelOptions` in `browse_screen.dart`) are reasonable guesses at
what the design implies, not confirmed values. `goal` itself isn't
exposed as a picker in the sheet yet for the same reason — there's no
design reference for its options to guess from. None of this needs a
schema change to fix, just the real value list from the team.

## 0e. September 2026, fifth pass — profile-screen crash and "no profile" fixes

Two real bugs turned up after wiring the v3.1 profile endpoint in:

1. **Crash:** `type 'List<dynamic>' is not a subtype of type
   'Map<dynamic, dynamic>' in type cast`, thrown while opening a member
   profile. `MemberProfileDetail.fromMap` was doing `map['shared_answers']
   as Map?` / `map['phone_exchange'] as Map?` — a bare cast, which blows
   up the instant either comes back as an empty `[]` instead of an empty
   `{}` (a common PostgREST/Postgres default for an aggregate with no
   rows, and neither field is guaranteed non-empty for most members).
   Fixed by checking `is Map`/`is List` first and degrading to
   empty/null on a mismatch instead of throwing — same treatment applied
   to `profile` and `media` defensively, even though those two are less
   likely to ever be a list.
2. **"This profile isn't available" showing for members that shouldn't
   be blocked:** the v3.1 guide states a `404` from
   `/api/public/mobile/profile` means blocked/hidden/suspended, but that
   status is indistinguishable, from the client alone, from "this brand
   new endpoint isn't fully live for this profile yet." `MemberProfileScreen._load()`
   now falls back to the older `profile_details`/`profile_media_for` RPC
   pair (§0c) whenever the new endpoint 404s, and only shows the
   unavailable message if that fallback *also* turns up nothing (i.e.
   row-level security has nothing for that id either — a much stronger
   signal that the member really is blocked/hidden). The fallback can't
   supply `connection`/`can_message`/`blocked` state (only the REST
   endpoint returns that), so those default to `none`/`false`/`false`
   when it's used — the Pray & Connect button just won't know a request
   is already pending in that case.

If member profiles still don't load after this, the next thing to check
against the backend team is whether `/api/public/mobile/profile` is
actually deployed on `https://covenantconnect.app` (vs. only the preview
host) and what its 404 response body actually looks like for a genuinely
blocked profile, so the client can tell the two cases apart without
guessing.

## 0f. October 2026 — v3.2 guide: messaging rebuilt as REST, Profile & Settings endpoint

A new section of the mobile API guide ("Messages, message suggestions and
Profile settings", v3.2) confirms a REST surface for two things this app
previously built against raw Supabase table/RPC access:

**Messaging.** `lib/repositories/messaging_repository.dart` was rewritten
from direct `messages`/`message_reactions`/`message_reports` table
access to the confirmed endpoints:

| Was | Now (confirmed by v3.2) |
| --- | --- |
| `rpc('can_send_message', {profile_id})` | `can_message` comes back directly on `GET /conversations` and `GET /messages` — no separate preflight RPC |
| `.from('messages').select()...or(...)` | `GET /messages?with=&limit=&before=` — oldest to newest, with `next_before` for paging older history, and opening a thread now marks incoming messages read server-side (no more separate `markRead`) |
| `.from('messages').insert(...)` | `POST /messages` — confirmed `201 {"message":{...}}` on success, confirmed rejection shapes (`phone_detected`, `not_connected`, `blocked`, `suspended`, `empty`) surfaced via the server's own `message` text through `PublicApiException` |
| `.from('message_reactions').upsert/delete` | `POST /message-react` — same emoji twice removes it, confirmed by the response's `reaction` being `null` |
| `.from('message_reports').insert(...)` | `POST /message-report` |
| Chats tab built from `connection_requests` rows + a `profile_details` lookup per row | `GET /conversations` — partner profile, last-message preview, unread count and `can_message` all in one call, blocked members already removed |
| No message-starter help | `GET /suggestions?with=` — `icebreakers`/`daily_prompt`/`personal`, shown in `conversation_screen.dart` as chips above the compose bar per the guide's own usage instructions (personal first, then icebreakers, daily prompt in its own card; a tap only fills the box, never auto-sends) |

The message shape itself changed too: the REST endpoint returns `from_me`
instead of raw `sender_id`/`recipient_id`, so `lib/models/message.dart`
(the old table-row model) was replaced by `lib/models/chat_message.dart`
(`ChatMessage`) and `lib/models/conversation.dart`. The old file is left
on disk but nothing imports it anymore.

**Realtime is kept, but it's now a best-effort layer on top of REST, not
confirmed by any guide.** The v3.2 guide doesn't mention a realtime
channel at all — messaging is REST now — but `subscribeToIncoming` still
subscribes to the same `messages` table `postgres_changes` stream the old
version used, on the theory that the server still inserts into that table
under the hood. If live incoming messages stop appearing, that's the
first thing to check with the backend team; polling `fetchMessages` on an
interval is the fallback if the realtime assumption turns out wrong.

**Profile & Settings.** New `lib/repositories/settings_repository.dart`
wraps the generic `GET/POST /settings/<section>` pair for all twelve
confirmed sections (`home`, `profile`, `media`, `verification`, `match`,
`visibility`, `notifications`, `blocked`, `billing`, `points`, `report`,
`delete-account`). Wired up so far:

- **Profile & settings home** (`profile_settings_screen.dart`): "Profile
  completeness" now reads `settings/home`'s real `completion
  {percent, missing}` instead of the old client-side estimate (a rough
  fraction of filled `Profile` fields) — that estimate is kept only as a
  fallback if the fetch fails, so the screen still renders something if
  this endpoint is briefly unavailable.
- **Blocked members** (new `lib/screens/settings/blocked_members_screen.dart`,
  `/profile/settings/blocked`): previously a stub dialog that explicitly
  said no list-blocked-members endpoint existed. It does now
  (`settings/blocked`), with unblock wired to the same section's
  `{action:"unblock", profile_id}`.
- **Receipts and Invoices** (new `lib/screens/settings/receipts_screen.dart`,
  `/profile/settings/receipts`): previously a stub promising a future
  list. Now backed by `settings/billing`'s `invoices` array, each with a
  **1-hour** `pdf_url` — fetched fresh on every "Download PDF" tap rather
  than cached, since a link opened later in the session could already be
  dead.
- **Delete my account**: now goes through `settings/delete-account`
  (`{action:"request", confirm:"DELETE"}`) instead of the earlier
  `AuthRepository.requestAccountDeletion()`, which inserted directly into
  an `account_deletion_requests` table per the v2 guide. That repository
  method is left in place but unused by this screen now.

**Deliberately not rebuilt in this pass**, to keep the change set
reviewable — these still show as explanatory stub dialogs on Profile &
Settings and are the natural next slice of this same work:

- **Photos & intro video** → `settings/media`'s full upload flow
  (`upload_url` → PUT to Supabase storage → `add`/`set_main`/`delete`) —
  the design's 6-photo grid + intro video screen (screens 45–61) needs
  real upload UI, not just a settings call.
- **ID verification** → `settings/verification`'s status/stepper.
- **Preferred match** → `settings/match` only covers age range
  (`match_age_min`/`match_age_max`); the design screen also shows
  location, denomination and relationship-goal filters with no confirmed
  backend field for any of them yet.
- **Who can see my profile** → `settings/visibility`'s `spotlight_public`
  flag, plus whatever the design's other visibility toggles (last seen,
  photos, church) map to — not confirmed field-by-field.
- **Covenant Points' fuller screens** (Unlocks, Active benefits, Points
  activity) → `settings/points`'s `active_benefits`/`unlocks`/`activity`
  — `membership_screen.dart` already covers buying points; spending them
  on a specific unlock isn't wired to a screen yet, just
  `SettingsRepository.spendPoints()`.

**Ask a question / Love Story submission.** Not covered by any guide —
`ask_learn_repository.dart` and `love_stories_repository.dart` still go
straight to the `community_questions`/`love_stories` tables per the v2
guide's access rules, which is unchanged and still the right call here.
One real bug fixed in this pass: `love_stories_screen.dart`'s "Share your
story" dialog would submit an empty couple-name or story straight into
the insert since only the ask-a-question dialog had an empty-text guard —
both now validate before submitting.

## 0g. October 2026, sixth pass — Home crash fix + Messages 404 handling + refresh

Two bugs reported from the running app, both screenshots:

**Home screen crash:** `type 'List<dynamic>' is not a subtype of type
'Map<dynamic, dynamic>' in type cast`. Root cause was
`SpotlightRepository.connectUsage()` (and the sibling
`connectDailyLimit()`), which did a bare `Map<String, dynamic>.from(result
as Map)` on an RPC response — the exact same shape surprise already fixed
once in `MemberProfileDetail.fromMap` (§0e): PostgREST/RPC can come back
as `[]` instead of `{}`/a bare row for an empty result, and a plain `as
Map` throws instead of handling it. Both methods now check `result is
List` (taking `.first` when non-empty) and `is Map` before casting,
falling back to `{}` — shown on the dashboard as "0 of 0 left" — instead
of crashing the whole screen. Every other call `home_dashboard_screen.dart`
makes in its `Future.wait` (`myProfile`, `fetchMatches`, sound/notification
`fetchAll`) already goes through a `.select()` or an already-guarded
`fromMap`, so `connectUsage()` was the only unguarded one in that fan-out.

**Messages screen showing the raw "not exposed" error:**
`GET /api/public/mobile/conversations` 404s against the environment this
was tested in, and `chat_list_screen.dart` had no fallback and no
error-specific handling, so the raw
`PublicEndpointNotExposedException` text ("The backend team hasn't
exposed /api/public/mobile/conversations yet — raise it as a ticket
before shipping this flow.") surfaced directly in a snackbar. There's no
legacy non-REST path left to fall back to here — `fetchMessages` inside a
conversation is REST-only too (no realtime-table equivalent was ever
rebuilt for the thread view in the v3.2 rewrite, §0f) — so a client-side
fallback list would open into a thread screen that 404s anyway. Instead,
`chat_list_screen.dart` now catches `PublicEndpointNotExposedException`
specifically and shows a dedicated "Messaging isn't available right now"
empty-state with its own Retry button, rather than routing it through
`BackendError.showSnackBar`. **This needs a real fix on the backend side**
(deploying `/api/public/mobile/conversations`) before messaging works at
all in this build; this pass only stops the raw error text from reaching
the member.

**Refresh, both screens:** explicit request — "add a refresh option let
me be able to refresh or let refresh auto." Both screens already had
pull-to-refresh via `RefreshIndicator`; added on top of that:
- A visible, always-tappable refresh icon in the header (next to the
  bell on Home, as `ScreenHeader`'s `trailing` slot on Chats) — shows a
  small spinner in place of the icon while a refresh is in flight.
- A silent background auto-refresh timer (`Timer.periodic`, 30s on Home,
  25s on Chats) started in `initState` and cancelled in `dispose`. Silent
  refreshes (`_load(silent: true)`) skip the full-screen loading spinner
  and don't pop an error snackbar on failure, so a transient network blip
  during a background poll doesn't interrupt whatever the member is
  doing — the manual refresh button and pull-to-refresh gesture still
  report errors directly since those are user-initiated.

## 0t. December 2026 — v4.5 The Covenant Sound

The Sound screens now run on `GET/POST /api/public/mobile/sound` instead of
direct table reads (`lib/models/sound.dart`, `lib/repositories/sound_repository.dart`,
`lib/screens/sound/`). The old Now Playing / detail screens and the
`sound_item` / `sound_pack` models are gone.

- `GET /sound` fills Library, Date-night packs and Challenges in one call;
  My Sound loads when its tab opens. Wording comes from `copy`.
- Library: search (300 ms debounce), category chips, featured card (only
  with no search/filter), heading, paging by `offset` with no repeats.
- Player (`/community/sound/:id`): YouTube's own embedded player in a web
  view (`youtube_player.dart`, loaded with the covenantconnect.app origin);
  no queue, lyrics, download or background play. Unavailable → "This can't
  be played right now" + Open in YouTube. Like/save send the wanted state
  (`on`), update at once and correct from the reply. Add to playlist sheet,
  native share (`share.text` + `share.url`), reflections (3–600, newest
  first, delete own, report others', "Hidden by the team" greyed), More like
  this. 404 `not_found` → "This sound is no longer available."
- My Sound: Saved, Liked, Playlists (create, rename, delete with confirm,
  move up/down, remove — every reply replaces the local list).
- Packs: player + one prompt card at a time ("Prompt 2 of 6"), share the
  pack's sound.
- Challenges: tick / un-tick days (`complete_day` / `undo_day`); the
  "N Covenant points" chip is this screen's own tally and never touches the
  Points wallet.
- Home: `popular` is the "Listen. Reflect. Connect." strip.
- Links: `covenantconnect://sound/<id>` (Android intent filter, iOS URL
  type) and the evening email's `…/dashboard/sound?sound=<id>` open the
  player through `lib/services/deep_links.dart` (app_links). Flutter's
  default deep linking is turned off so it doesn't push the bare path.

## 0s. December 2026 — v4.4 ID verification

Screens 110–127 now run on `GET/POST /api/public/mobile/verification`
(`lib/models/verification.dart`, `lib/repositories/verification_repository.dart`,
`lib/screens/verification/verification_screen.dart`, route `/profile/verification`).

- The status page is built from `phase`; the top card shows `headline` and
  `message` as sent; step rows use `state` and `status_label`. The main
  button opens `current_step`, or "Check and submit" for in review /
  more info / not approved. Approved hides every edit control and shows
  `decided_at`, the document type and `document_number_masked`.
- Five-step form with "Save and finish later". Each save sends only the
  fields that changed (empty → null). Uploads are the three calls
  (link → PUT with the real Content-Type → save under `save_as`); photos are
  scaled to a 2000 px long edge, the selfie opens the front camera, the
  document offers camera, photos or a file (PDF via `file_picker`).
- Refusals by `code`: `invalid` marks the field, `incomplete` jumps to the
  first missing step, `locked` reloads, upload errors show the red box (127).
- Privacy (§9): screenshots blocked with FLAG_SECURE while the screen is
  open (MainActivity channel `covenant_connect/secure_screen`); picked
  files are deleted after upload; preview links are never stored.
- Notices of kind `submission` about the ID check open the screen. The old
  `POST /settings/verification` is retired (410) and no longer called.

## 0r. December 2026 — v4.3 Events

- `GET /events` (`lib/repositories/events_repository.dart`,
  `lib/models/event.dart`) replaces the direct `community_events` reads.
  Upcoming / Live / Past tabs; the server's `layer`/`state` decide the tab.
  Opens on Live when something is live. Refreshes every minute while an
  event is live or starts within the hour. Past pages with
  `?layer=past&offset=`. Date Night cards open `web_url` in the browser.
  Card wording follows §2.2 (Join now / Join event / You're going — view
  details / Watch the replay / View event).
- Event screen (`?id=`, refresh every 30 s while upcoming/live): cover
  badge (Live · Webinar / Event full / Premium / In person, Replay
  available, Past event, Cancelled), facts in WAT, details, speakers,
  counts only (never who). Sign-up block from `rsvp` and `access`:
  RSVP — save my place → "Confirm your place" sheet (screen 25, optional
  Google Calendar), Maybe / Not going, Clear my RSVP, Join the waitlist
  when full (position "#2 of 8"), upgrade box for `tier_locked` /
  `premium_only` → Membership. Going: "You're going", meeting link only
  from `join.url` (Join meeting when `open_now`, "link not added yet" +
  Check again otherwise), venue for in-person, Add to calendar
  (`calendar.google_url`), Share (`web_url`), Change/Cancel my RSVP.
  Past: wrap-up, Watch the replay (YouTube app / browser), Attended,
  registration closed, cancelled. All `POST /events` refusals handled by
  `code`; the event returned with a refusal replaces the screen's copy.
- Notices of kind `event` / `event_waitlist` (and "New event: …") open
  the Events screen. Removed `community_event.dart` and the separate
  "confirmed" screen (its old route now shows the event).

## 0q. December 2026 — v4.2 Membership

- `GET /membership` drives the whole screen (`lib/models/membership.dart`):
  current plan card (tier, ready-made `state_label`, 7-day pass chip,
  monthly Points), "Stop automatic renewal" only when `can_stop_renewal`
  (confirm → `POST /membership {action: stop_renewal}` → reload),
  "Renew" for `ending`, "Pay again" (warning) for `past_due`.
- Plans from `plans[]` with server prices (`display`), Monthly / Annual
  toggle, ₦/$ switch (₦ suggested when the device region is Nigeria),
  button wording from `change` (Upgrade to / Switch to / Your plan). Free
  plan has no button. 7-day Gold pass only when `week_pass.available`
  (`interval: week`, `mode: once`). Compare table from `comparison`.
- Checkout: `mode: subscribe`, `return_url` …/dashboard/account?paid=1;
  the `plan` summary feeds the Pay screen. Changing plan while paid adds
  the note "Your new plan starts today… renewal stops so you are not
  charged twice". Refusal codes handled (`week_pass_used` reloads,
  `no_profile` links to the profile, others show `error`).
- Success screen (86) reads `tier`, `interval`, `auto_renew` and
  `current_period_end` from checkout-status: "Gold is active · Renews
  automatically on …" or "Access until …"; then reload `/membership` and
  clear the `/home` cache.
- Team invoices (`requests[]`): banner + Pay → Paystack page in the app
  (no card sheet) → checkout-status for 30 s → `check_request` once.
- Receipts: "Recent receipts" from `receipts[]`; the Receipts screen now
  uses `GET /invoices` and fetches `?id=` for a fresh PDF link on every
  tap (retrying while "Preparing your receipt…").
- Removed: the old placeholder price table (`membership_plan.dart`) and
  the direct `subscriptions` / `membership_invoices` reads.

## 0p. December 2026 — payment screens 80–88 and the card-sheet crash

- **Crash fix:** Paystack's card sheet is a Material bottom sheet; the
  activity themes were plain `Theme.Black`, which crashes the app the
  moment the sheet opens. LaunchTheme/NormalTheme now use
  `Theme.MaterialComponents.NoActionBar` (+ `com.google.android.material`
  dependency), and R8 keeps Paystack's/Gson/Retrofit/kotlinx models.
- **Crash guard:** a marker is written before the sheet opens; if the app
  restarts with it still there, the sheet is skipped for 3 days and the
  Pay screen offers only Paystack's page in the app.
- **Screens:** 80 Pay (summary + Pay with card / Pay another way),
  82 Secure payment (app title bar, address line, footer), 83 Confirming,
  84 Still confirming (Carry on / Check again), 85 Didn't go through (Try
  card again / Pay another way, same payment), 86 Confirmed (Points: new
  balance; membership; Spark → order). 87 top-up sheet (suggested bundle,
  See all bundles, Pay with card / Pay another way, refund footnote) and
  88 "Request Tolu's number?" back in the chat.

## 0o. December 2026 — v4.1 every payment inside the app; v4.0 Covenant Sparks

**In-app payments (v4.1)** — `lib/services/in_app_payment.dart` runs every
payment (membership, Points, the number-exchange top-up, Sparks):
1. `POST /checkout` → `CheckoutStart` (`access_code`, `url`, `reference`,
   `return_url`, `payment.native_sheet`). The reference is saved at once
   (`PendingPaymentStore`).
2. `native_sheet` and a public key built in → Paystack's card sheet
   (`lib/services/paystack_sheet.dart`, `paystack_flutter_sdk`). Cancelled
   or declined → "Try card again" / "Pay another way". Sheet can't open →
   straight to the in-app page.
3. "Pay another way" / no sheet → `SecurePaymentScreen` (webview_flutter,
   "Secure payment", close button). Reaching `return_url` is blocked and
   closes it; banking-app links go to the phone.
4. `GET /checkout-status?reference=` every 3 s for 60 s (then every 5 s up
   to 3 min after the in-app page, for transfers). Closed by the member →
   checked once, then back to the choices.
5. App closed mid-payment: checked on start, on foreground and when a pay
   or wallet screen opens (`PendingPaymentWatcher`); paid → a snackbar on
   any screen (Sparks: "View" opens the order); pending > 24 h → cleared.

Set-up: `MainActivity` now extends `FlutterFragmentActivity`; compileSdk ≥ 35;
ProGuard keeps `com.paystack.**`. **Public key:** build with
`--dart-define=PAYSTACK_PUBLIC_KEY=pk_live_…` (live key with the live site).
Without it the app skips the sheet and uses the in-app page — still no
browser. No `launchUrl` to Paystack remains.

**Covenant Sparks (v4.0)** replaces the old direct-table Sparks screens:
shop (`GET /sparks`, categories, NGN/USD, emoji tile when no picture,
empty-shop text), product (`?id=`, share link), buy form driven by
`form` (recipient from `recipients` or "Just for me", note, date picker
from today WAT, address/timing, field-level errors for `date_*`,
`delivery_required`, `not_connected`), pay in-app → order screen. My
Sparks (`GET /spark-orders`, Sent / Received), order (`?id=`: status pill,
five-step progress, needs-review / reschedule / refund / dispute lines,
delivery block with `open_delivery` per tap, timeline in WAT, receipt PDF
refreshed before opening, Ask to cancel and Report a problem with up to 5
photos uploaded to `spark-evidence/<user id>/…`). Receipts screen: Sparks
rows open their order.

**Store review (v4.1 §9):** Apple and Google may require their own billing
for digital items (membership, Points). Check before submitting.

## 0n. December 2026 — v3.9 Covenant Points wired to the real API

- `lib/models/points.dart` now reads the exact v3.9 shapes: `wallet
  {purchased_balance, allowance_balance, total}`, `monthly_allowance`,
  `active_benefits {kind, target_id, expires_at}`, `unlocks`, `bundles
  {id, credits, ngn, usd, tagline, best}` (minor units), `activity
  {delta, kind, reason, balance_after}`, `usage`, `purchases`.
- Bundle ids are `starter/regular/plus/max`; the old `"240"` guess is gone
  (the Membership screen's points picker now opens Buy Points).
- Buying (§4): `POST /checkout` with `return_url` → Paystack in an in-app
  browser → `GET /checkout-status?reference=`. Checked every 4 s while the
  page is open (closed automatically once paid), then every 3 s for a
  minute after the member returns or taps "I've finished paying". Failed
  and still-confirming wording from the guide. Naira / US dollars switch.
- Top-up sheet (§5, `lib/widgets/top_up_sheet.dart`): "You need N more
  Points", too-small bundles marked, smallest covering bundle
  pre-selected. Used by the number exchange strip ("Top up to request"),
  warm-intro priority and every unlock. After payment the member is asked
  again — nothing is spent automatically. A server "not enough credits"
  answer reopens the sheet.
- Spending (§6): `POST /settings/points { kind }` for boosts, extra
  Pray & Connect, viewer insight and warm-intro priority (switch on
  `error`: `not_enough_points` / `rejected`); `unlock_chat_thread` for
  chat extras (pick a conversation); phone number → Chats; Spotlight
  reveal → Matches (needs a target). Extras already running are marked
  Active and not sold again (except extra Pray & Connect).
- Activity (§8–§9.1): `?limit=100`, kind icons, "Bought so far / Spent so
  far", "{left} of {monthly} plan Points left this month", and a Payments
  filter listing paid/failed Points payments (pending hidden).
- Recently ended benefits are worked out from spend lines in `activity`
  (the API has no list for them).
- Home's Covenant Points tile opens the wallet.

## 0m. December 2026 — Share your story, Ask a question, Covenant Points (41–44, 56–61)

- **41–42 Share your story** (`/community/love-stories/share`): title,
  couple, story (20+), optional photo (≤ 8 MB, shrunk on the phone) or
  video (≤ 60 MB) with caption → v3.3 §4 `POST /stories` `upload_url`,
  PUT, then `submit`. Then "Story received".
- **43–44 Ask a question** (`/community/ask-and-learn/ask`): category,
  question (10+), Ask anonymously → v3.3 §5 `POST /ask { action: ask }`.
  "Courtship" is sent as `Dating & courtship` (the guide's example); the
  other chips are sent as shown. **Backend to confirm:** `anonymous: true`
  is sent only when the switch is on. If the server answers 400 about
  it, the app does not re-send with the member's name. If it silently
  ignores the field, the name would show — please confirm it's honoured.
- **56–61 Covenant Points** (`/profile/points`, `buy`, `unlocks`,
  `benefits`, `activity`, `added`): read from `GET /settings/points`;
  field names inside `wallet`, `active_benefits`, `unlocks`, `bundles`
  and `activity` are read tolerantly (see `lib/models/points.dart`).
  Without that section the balance comes from `my_credit_wallet` and
  benefits from `my_boosts`. Unlocks and bundles fall back to the
  design's lists (80/₦2,200, 240/₦6,000, 500/₦11,500, 1,000/₦21,000).
  Spending: warm-intro priority → `buy_boost('intro_priority')`; extra
  Pray & Connect, profile boost, viewer insight → `POST /settings/points
  { kind }`; phone number and Spotlight reveal send the member to Chats /
  Matches where those happen. Buying: `POST /checkout { kind: points,
  bundle }` → Paystack → poll `checkout-status` (3 s × 20) for a new
  settled Points row → screen 61. "Top up" in warm intro and number
  exchange now opens Buy Points.

## 0l. December 2026 — v3.8 chat: starters, emoji, photos, voice notes, plan limits

- **Starters (22–23):** `GET /suggestions` once when the chat opens; shown
  while the chat has fewer than 3 messages, personal → icebreakers →
  daily prompt. A tap fills the box; nothing sends until Send.
- **Thread (24):** photos open full screen, voice notes play in place
  (`audioplayers`), long-press reacts. Placeholder bodies (📷 Photo,
  🎤/🎙 Voice note) are hidden next to their attachment. Links last an
  hour: the chat re-reads `GET /messages` before using one older than
  50 minutes, and when an image or voice note fails to load. A live
  message with a placeholder body triggers a re-read to get its link.
- **Emoji (25):** the app's own 24-emoji picker inserts at the cursor.
- **Photo (26):** gallery → shrunk to 1600 px / quality 80 on the phone
  (HEIC and oversized files re-encoded to JPG) → `POST /chat-upload` →
  PUT with the real content type → `POST /messages` with the caption.
- **Voice (27):** `record` package, AAC `.m4a` mono 64 kbps, stops and
  sends at `max_voice_seconds` (60); `duration_seconds` is sent.
- **Limits (28):** all wording and numbers come from `chat_media`. When
  `can_send` is false the photo and mic buttons dim and the limit panel
  shows; text and emoji still send. "See plans with more" opens
  `/profile/membership`, hidden on Platinum.
- `PublicApiException` now keeps the body's `error`, `code` and the whole
  JSON (`message` is preferred over `error` for the text shown).
- Android: `RECORD_AUDIO` permission; minSdk raised to 23 for `record`.

## 0k. December 2026 — v3.7 Matches ↔ Browse all, warm intro, number exchange

- **Home** shows two of today's matches; "See all" opens the Matches tab
  on Browse all (`/matches?view=browse`).
- **Matches tab (12–14):** a Today's matches | Browse all switch (app
  only; both lists kept in memory via an `IndexedStack`). The end-of-list
  card follows the last match ("You've seen all N for today", Browse all
  members, Shuffle a new set, upgrade line when `next_tier` is set).
  **Browse all** (`lib/screens/matches/browse_all_view.dart`): `GET /members`
  newest first, paged on scroll, opposite gender by default, Team badge
  (`is_staff`/`is_advisor`), heart = Save, `ignored_filters` shown with a
  lock and Upgrade. Search "by name, city or church" sends `search`,
  `location` and `denomination` in parallel and merges the results.
- **Warm intro (15–16):** `/warm-intro/:id` (`warm_intro_screen.dart`).
  Loads the latest request, `my_boosts` and `my_credit_wallet` together;
  an open request shows the progress (Requested → In review → Call booked
  → Introduced, Priority badge); otherwise the form with an optional
  note. "Jump the advisor queue" = `buy_boost('intro_priority')`, 100
  Points, or "Top up" under 100. The profile's card reads "Warm intro
  requested · {label}" while a request is open.
- **Number exchange in chat (17–20):** `lib/widgets/number_exchange_strip.dart`
  at the top of a conversation once the two are connected. Request (60
  Points, "Top up" under 60), waiting, Accept/Decline, then the number
  with Call (`tel:`), WhatsApp (`wa.me`) and Withdraw — shown in chat for
  48 hours after `responded_at`. Reloads on open, after each action and
  every 30 s. A message refused with `phone_detected` points the member
  to the strip. The same states are on the member profile's Contact card.
- **"Top up"** opens Membership for now; point it at the Points screen
  once that exists.

## 0j. December 2026 — v3.6 Home (Daily Spark), Daily Matches, Member profile; photo upload format

**Photo upload "Invalid body".** `/settings/media` now follows the v3.3
guide §8 exactly: `upload_url { kind: main_photo|photo|video, ext }` →
`{ upload_url, path, bucket }`; PUT; then `set_main { storage_path }` for
the main photo or `add { kind, storage_path, bytes }` for the gallery;
`delete { media_id }`. The main photo is its own slot (slot 1) on Photos.

**Home (01–05).** `lib/widgets/daily_spark_card.dart` on
`rpc('daily_spark_today')` / `rpc('answer_daily_spark', { _choice, _text })`:
choice and written kinds, results bars with "· your pick", quiz tick,
"Community results appear once 5 members have answered", streak and
next-bonus hints, points toast; Home reloads the Spark and `GET /home`
after answering. Tiles: Pray & Connect from `connect_usage`
(`daily_limit - used_today`, "Unlimited"), Membership, Covenant Points.

**Daily Matches (06–07).** Meter, Filters (full screen with the exact
v3.6 values; "Show N matches" counts live), the member's own ID-verified
switch (Gold/Platinum, off by default), New set (new seed), large cards
with Verified badge, match %, quote, three "Why you match" lines (`reasons[].text`
or plain strings), Pray & Connect / View full profile; locked cards
blurred with "Upgrade to unlock".

**Member profile (08–10).** Overview, "You both share" (`shared_answers`
as a list), photos & intro video, Faith & intentions, What makes them,
them, Their sound (`sound_*`), Contact locks (`contact_unlocked`,
`phone_unlocked`), Contact Exchange (`phone_exchange_for`,
`request_/respond_/revoke_phone_exchange`), Seek warm intro (checks for an
existing request), Block or report, sticky Pray & Connect / Save.

**Backend actions use `me.id` from `GET /home`** (cached per session in
`HomeRepository.me()`), not the sign-in id: Pray & Connect inserts into
`connection_requests` with the standard note; Save uses
`candidate_key = md5(profile id)` (new `crypto` dependency) with 23505 =
already saved; warm intro 23505 = already requested.

## 0i. December 2026 — v3.5 accounts, onboarding order, splash

**Why "nothing was saved".** Three things, all fixed:
1. The Spotlight answers lived only in memory. Confirming the email takes
   the member to their mail app and the website, and Android often closes
   the app meanwhile, so the answers were gone by the time they signed in.
   They're now kept in secure storage (`lib/utils/questionnaire_store.dart`)
   and written to the profile after the first sign-in
   (`lib/repositories/onboarding_repository.dart`, via `POST /settings/profile`,
   only filling fields that are still empty).
2. Sign-up never sent `full_name`, which v3.5 says the profile is created from.
3. The app used the PKCE auth flow with an `emailRedirectTo` back into the
   app. PKCE codes can only be exchanged on the phone that started the
   request, so the website could never finish confirmation or reset. The
   app now uses the implicit flow and sends **no** redirect address
   (v3.5 §1), and the deep-link listener is gone.

**v3.5 checklist:** `is_email_blocked` before sign-up; "You already have an
account" when sign-up returns no session and empty identities; mapped
messages for invalid credentials, unconfirmed email (with Resend), weak
password (422) and rate limits (429); `resend(type: signup)`;
`resetPasswordForEmail` without `redirectTo`; Reset link sent copy;
sign-out with local scope.

**Order after the questions:** Create account (10) → Check your inbox (11)
→ Sign in (12) → Spotlight welcome (13) → Add my photo (Photos, 72) or
Skip → Home. The router sends a member who signs in with answers still on
the device to screen 13, which saves them.

**Question 5 — phone number.** New step after location (8 steps total),
saved as `phone` and `whatsapp`.

**Answer → profile field mapping:** `name`→`full_name`, `gender`
Woman/Man→Female/Male, `age_bracket`→`age` (middle of the range),
`location`, `phone`→`phone`+`whatsapp`, `denomination`, `goal`,
`timeline_goal`→`timeline`. The raw answers also go as sign-up metadata.

**Splash / brand.** `BrandMark` and the new `BrandWordmark` draw the real
artwork (`assets/images/Covenant_Connect_Mark_White.png` and
`…Wordmark_White.png`, tinted). Splash follows screens 01→02, Welcome
follows 03. Android's native launch screen and Android 12+ splash are now
dark with the lime knot (no white flash), and the launcher icon is the
knot on black.

## 0h. December 2026 — v3.4 guide (Matches home + Member profile) and the Photos / Edit profile screens

**Matches tab (screens 62–66).** The bottom-nav Matches tab is now the
tier-based `GET /matches` deck (`lib/screens/matches/matches_screen.dart`).
"Browse everyone" (`GET /members`) moved to `/matches/browse`, linked from
the Matches header.

| v3.4 field / rule | Where it's handled |
| --- | --- |
| Filters `gender`, `goal`, `age_min`/`age_max`, `denomination`, `location`, `timeline`, `values`, `faith_level`, `verified=true` | `MatchFilters.toQuery()` in `lib/models/match_card.dart`; `values` is sent as one comma-separated param |
| `seed` keeps the deck stable on refresh | `SpotlightRepository.dailySeed()`: one seed per local day, shared by Home and Matches |
| `allowed_filters` / `filters_locked` / `filters_applied` | The filter sheet locks what the plan doesn't include (with the plan that unlocks it, from the guide's tier table); ignored filters show a lock on their chip and an upgrade notice naming them |
| `next_tier` | Every Upgrade button says "Upgrade to Silver/Gold/Platinum" |
| `summary`, `widened`, `verified_only` | Line under the header; "We widened your matches today"; "Showing verified members only" |
| `profile_ready: false` | "Complete your profile to see matches" → Edit profile |
| Locked cards | Blurred photo, initial + percent, Upgrade; tapping never opens the profile |
| `reveal: null` (Platinum) | No "more matches behind your plan" notice |

**Member profile (screens 67–71).** `member_profile_screen.dart` was
rebuilt on `GET /profile?id=`: photo carousel with page bars, match % (passed
from the tapped card via `extra`, or `percent` if the endpoint sends one),
"Why you match" from `shared_answers`, About / Faith / Relationship,
values/interests/traits/lifestyle chips with shared ones highlighted,
photos grid + full-screen viewer, intro video tile, and contact rows that
show 🔒 with the unlocking plan when the server returns `null`.
`shared_phone` (new `MemberProfileDetail.sharedPhone`) shows once both
members agreed. The ⋯ menu has Share (now the native share sheet via
`share_plus`), Report (`/match-report`) and Block (`/settings/blocked`).
A 404 shows "Member not available". Message opens `/chats/:id` when
`can_message` is true.

Not confirmed by the guide and worth checking with the backend team:
- **`shared_answers` shape.** Read as `{ field: [values] | value | {values: [...]} }`
  (`MemberProfileDetail.sharedValuesFor` / `whyYouMatch`).
- **Pray & Connect.** The guide says profile actions use "existing
  endpoints: Pray & Connect (`/connect`)", but no `/connect` request shape
  is documented anywhere we have, so the app still inserts into
  `connection_requests` as before.
- **Intro video playback** needs `video_player`; the tile shows the video
  and its length only.

**Photos & intro video (screens 72–75).** New `photos_screen.dart`
(six-slot grid, tips, source sheet), `adjust_photo_screen.dart` (4:5 crop
with pinch/drag, live upload %, "Photo uploaded" screen) and
`lib/repositories/my_media_repository.dart` on the confirmed
`/settings/media` section: `upload_url` → PUT → `add` / `set_main` /
`delete`. **The field names inside those actions are guesses**
(`kind`, `file_name`, `content_type`, `size_bytes`, `storage_path`, `id`,
responses `upload_url`/`storage_path`/`media`) and every response is read
defensively; fix them in that one file once confirmed. Photos are cropped
and re-encoded to JPEG in an isolate (`lib/services/photo_processing.dart`,
`image` package), capped at 5 MB; videos at 60 s / 50 MB. Route:
`/profile/settings/photos` (root-level, like the other settings pages, so
it opens above Settings and Edit profile; this means no bottom nav on that
screen, unlike the mock). New packages: `image_picker`, `image`; iOS
camera / photo library / microphone usage strings added to `Info.plist`.

**Edit profile (screens 76–79).** Rebuilt to the new design: label-above
fields, dropdowns for age / gender / genotype / denomination / faith
commitment / goal / timeline / love language / marital status, chips for
core values (max 5) / interests / lifestyle, counters on headline (120)
and quote (500), and client-side checks ("You must be 18 or older.",
"Enter a valid email address.") with an "N fields need attention" banner.
"Not editable here" links to Plan & billing, Verification and Photos.
Option lists live in `lib/data/profile_options.dart` and are shared with
the Matches filter sheet; a member's saved value is always kept even when
it isn't in a list. Still `GET/POST /settings/profile`, sending only
changed fields.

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
| Love Stories (read-only testimonials, submission form) | `lib/repositories/love_stories_repository.dart` |

Screens now call these repositories instead of `lib/data/mock_data.dart`
(which is down to the questionnaire's static option lists plus a small
client-side rotation of prayer-prompt scriptures for the Home dashboard —
see §4).

### Second pass: the screens revealed in the later screenshot batch

A second batch of screenshots (dashboard, the rest of the Spotlight
questionnaire, forgot-password flow, Browse/Chat/Membership variants,
Community hub, Love Stories, and the real Profile & Settings design)
added or replaced the following:

| Screen | File | Backend |
| --- | --- | --- |
| Home dashboard (replaces Events as the Home tab) | `lib/screens/home/home_dashboard_screen.dart` | `my_profile`, `spotlight_candidates`, `connect_usage`, `sound_content` (first item), `notifications` (unread count) |
| Full 7-step Spotlight questionnaire | `lib/screens/questionnaire/spotlight_screen.dart` | None yet — answers only leave `QuestionnaireStore` as sign-up metadata (§1) |
| Spotlight completion screen | `lib/screens/questionnaire/spotlight_welcome_screen.dart` | None — display only |
| Forgot password / link sent | `lib/screens/auth/forgot_password_screen.dart`, `lib/screens/auth/reset_link_sent_screen.dart` | `auth.resetPasswordForEmail` (existing `AuthRepository` method, just given its own screens) |
| Change password (with strength checklist) | `lib/screens/auth/reset_password_screen.dart` | `auth.updateUser` (unchanged) |
| Notifications list | `lib/screens/notifications/notifications_screen.dart` | `notifications` table — this is the screen §4's "no bell UI yet" note asked for |
| Community hub | `lib/screens/community/community_hub_screen.dart` | `community_events` (for the "Happening now" card); the other five tiles route to their own screens |
| Love Stories | `lib/screens/community/love_stories_screen.dart` | `love_stories` (read), `love_story_submissions` (write, via "Share your story") — **new tables, not in the original guide**, see §3 |
| Ask & Learn / Daily Wisdom / Sparks | `lib/screens/community/coming_soon_screen.dart` (shared placeholder) | Superseded in the third pass below — these three now have real screens |

### Third pass: Events detail/RSVP, Ask & Learn, Daily Wisdom, Covenant Sound revamp, Sparks

A third batch of screenshots (Events list with Upcoming/Live/Past tabs,
an event detail + RSVP bottom sheet + "You're going" confirmation, Ask &
Learn, Daily Wisdom, a revamped Covenant Sound hub + teaching detail +
full-screen player, and a full Sparks marketplace) added or replaced the
following. Every table below marked **"new, not in the original guide"**
was invented for this pass — none of them appear in the integration
guide's table list, so treat the column names as a starting guess, not a
contract, and expect a `relation "..." does not exist` Postgrest error
until the backend team builds them (several repositories below already
catch that and degrade gracefully rather than crashing).

| Screen | File | Backend |
| --- | --- | --- |
| Events list (Upcoming/Live/Past tabs, featured card) | `lib/screens/events/events_screen.dart` | `community_events`, `event_rsvp_board()` |
| Event detail + RSVP bottom sheet | `lib/screens/events/event_detail_screen.dart` | `community_events` (single row), `event_rsvps` (insert/delete), `event_rsvp_board()` |
| RSVP-confirmed ("You're going") | `lib/screens/events/event_confirmed_screen.dart` | Same as detail, plus `attendeeUserIds()` for the avatar strip. "Add to calendar" / "Share" / "Remind me" are **UI-only** — no calendar-export or reminder-scheduling call exists in the guide |
| Ask & Learn | `lib/screens/community/ask_learn_screen.dart`, `lib/repositories/ask_learn_repository.dart` | `community_questions` — **new table, not in the original guide** |
| Daily Wisdom | `lib/screens/community/daily_wisdom_screen.dart`, `lib/repositories/daily_wisdom_repository.dart` | `daily_wisdom` (today's row) + `saved_wisdom` (a member's saved reflections) — **new tables**; falls back to the existing client-side `MockData.promptForToday()` rotation if `daily_wisdom` doesn't exist yet |
| Covenant Sound hub (now-playing hero, Packs, Challenges) | `lib/screens/sound/sound_screen.dart` | `sound_content` (existing) + `sound_packs` / `sound_challenges` / `sound_challenge_participants` — **new tables**; both sections silently show nothing if their table doesn't exist, rather than erroring the whole hub |
| Sound teaching detail (player UI, like/save/share, reflections) | `lib/screens/sound/sound_detail_screen.dart` | `sound_content` (single row), `sound_likes`/`sound_saves` (existing toggle methods), `sound_reflections` — this pass adds the **read** side (`SoundRepository.reflections()`); writing already existed |
| Full-screen "Now Playing" player | `lib/screens/sound/now_playing_screen.dart` | `sound_content` (current + up-next list). **Playback is UI-only** — no audio-player package is in `pubspec.yaml`, and `pub get` couldn't be run in the sandbox this was built in to add one. The play/pause button and scrub bar are a local animation only; wire `just_audio` or `audioplayers` against `SoundItem.audioUrl` to make it real |
| Sparks marketplace (grid + "Your orders") | `lib/screens/sparks/sparks_screen.dart` | `sparks`, `spark_orders` (count only) — **new tables** |
| Spark detail | `lib/screens/sparks/spark_detail_screen.dart` | `sparks` (single row) |
| Send this Spark (recipient, note, address, price breakdown) | `lib/screens/sparks/send_spark_screen.dart` | Recipient list from the existing `SpotlightRepository.myAcceptedConnections()` + `ProfileRepository.profileDetails()` (same resolution ChatListScreen already does); checkout via `PublicApiClient.post('/api/public/start-spark-checkout', ...)` — **not a confirmed endpoint**, same honest pattern as membership checkout: a 404 shows "not available yet" rather than faking success |
| Spark sent confirmation | `lib/screens/sparks/spark_sent_screen.dart` | `spark_orders` (single row, re-fetched by id) — reached **only** on a genuine successful checkout response |
| Your orders list | `lib/screens/sparks/spark_orders_screen.dart` | `spark_orders` — no screenshot was supplied for this specific list; it's a plain list built from the same table the other two Sparks screens already read, not a separate assumption |

The Events route also gained nested detail/confirmation routes
(`/community/events/:id`, `/community/events/:id/confirmed`), Covenant
Sound gained `/community/sound/:id` and
`/community/sound/now-playing/:id`, and Sparks gained
`/community/sparks/:id`, `/community/sparks/:id/send`,
`/community/sparks/sent/:orderId`, and `/community/sparks/orders` — see
the updated route map in README.md.

The bottom nav also changed shape: **Home / Matches / Chats / Community /
Profile**, replacing the original Home / Browse / Chats / Sound /
Profile. "Browse" is now reached at `/matches` (same `BrowseScreen`,
just a renamed route); "Sound" moved under Community
(`/community/sound`, same `SoundScreen`); Events moved under Community
too (`/community/events`, same `EventsScreen`).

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

## 3. Schema status — confirmed (v2) vs. still unconfirmed

Everything in the table below labeled **confirmed** matches a real
table/column/RPC name in the v2 guide's table reference (§13) or its
common-fetches/common-writes lists (§3/§4) — these are no longer
assumptions. Everything labeled **unconfirmed** is still a guess this
code has to make because the v2 guide doesn't cover it either (mostly
the `/api/public/...` REST endpoints, which the guide describes only as
"server functions" without exact routes/payloads).

| Table / RPC | Status | Notes | Where |
| --- | --- | --- | --- |
| `profiles`, `connection_requests`, `messages`, `profile_likes`, `profile_views`, `saved_matches`, `warm_intro_requests` | **Confirmed** | See §0's table for the exact column corrections applied | `lib/models/profile.dart`, `lib/repositories/spotlight_repository.dart`, `lib/repositories/messaging_repository.dart` |
| `community_events`, `event_rsvps` | **Confirmed** | `host`, `format`, `cover_image_path`/`cover_image_url`, `details`; RSVPs are `status` transitions, not insert/delete. `event_rsvp_board()` is **not** in the guide — replaced with a direct count query on `event_rsvps` | `lib/models/community_event.dart`, `lib/repositories/events_repository.dart` |
| `community_questions` | **Confirmed** | Single Q&A feed (`question`/`answer`/`author`/`likes`/`asked_by`), not the invented article/question split. `author`/`date_label` look trigger-filled on insert (not asserted client-side) | `lib/models/community_question.dart`, `lib/repositories/ask_learn_repository.dart` |
| `daily_wisdom`, `wisdom_saves` | **Confirmed** | `date_label` is a sequential "Day N" label matched via `sort_order` (day-of-year rotation), not a calendar date; `wisdom_saves` has no privacy toggle | `lib/models/daily_wisdom.dart`, `lib/repositories/daily_wisdom_repository.dart` |
| `sound_content`, `sound_categories`, `sound_likes`, `sound_saves`, `sound_reflections`, `sound_challenges`, `sound_challenge_progress` | **Confirmed** | YouTube-based content; `sound_categories` replaces the invented `sound_packs`; progress is per-day, no participants table | `lib/repositories/sound_repository.dart`, `lib/models/sound_item.dart`, `lib/models/sound_pack.dart` |
| `vendors`, `spark_services`, `spark_orders` | **Confirmed** | Replaces the invented flat `sparks` table entirely. `spark_orders` insert is confirmed directly allowed by RLS ("Members create their own spark orders") — see the unconfirmed row below for what that insert doesn't cover | `lib/models/spark.dart`, `lib/repositories/sparks_repository.dart` |
| `credit_wallets`, `credit_ledger`, `credit_purchases`, `credit_boosts`, `covenant_points_events`, `my_credit_wallet()` | **Confirmed** | Only the wallet total is read so far (`ProfileRepository.covenantPointsTotal()`); ledger/boosts/spend RPCs are available but not called from any screen yet | `lib/repositories/profile_repository.dart` |
| `subscriptions`, `membership_invoices` | **Confirmed** (read-only for members) | No insert/update rule is listed for members on `subscriptions` — upgrading/cancelling still requires the backend | `lib/repositories/membership_repository.dart` |
| `notifications`, `notification_preferences` | **Confirmed** | `profile_id` (not `user_id`), `read_at` (not a boolean), `description` (not `body`). Preference columns are fully listed in §13 but still rendered dynamically rather than hard-coded (see §4 below) | `lib/repositories/notifications_repository.dart` |
| `love_stories` | **Confirmed** | No `love_story_submissions` staging table — members insert straight into `love_stories`; this app sets `status: 'pending'` on submission as the considerate reading of the moderation columns present, not because RLS enforces it | `lib/models/love_story.dart`, `lib/repositories/love_stories_repository.dart` |
| `POST /api/public/mobile/checkout`, `GET /api/public/mobile/checkout-status` | **Confirmed (v3)** | Exact request/response shapes for membership, the 7-Day Gold Pass, and Points bundles, plus the poll-for-up-to-60s pattern. Replaces the old `/api/public/start-checkout` guess entirely | `lib/repositories/membership_repository.dart` |
| `GET /api/public/mobile/matches`, `GET /api/public/mobile/members` | **Confirmed (v3)** | Replaces `spotlight_candidates()`/`spotlight_candidate_details()`/`spotlight_resolve_candidate()` entirely — those RPCs are removed from this codebase, not just flagged | `lib/repositories/spotlight_repository.dart` |
| Membership pricing | **Still unconfirmed — no source exists** | There is **no `platform_settings` table and no documented pricing endpoint** in either the v2 or v3 guides (v3 covers matches/members/checkout, not pricing). `MembershipRepository.fetchPlans()` still shows hard-coded placeholder NGN prices, clearly flagged in its doc comment | `lib/repositories/membership_repository.dart` |
| Covenant Points bundle identifiers | **Still unconfirmed** | v3 confirms the checkout request *shape* (`{"kind":"points","bundle":"240",...}`) but not which bundle values are actually on sale — the Membership screen's "Buy Covenant Points" picker offers a placeholder guess | `lib/screens/membership/membership_screen.dart` |
| `/api/public/start-spark-checkout` (removed), `/api/public/cancel-auto-renew` | **Unconfirmed endpoint** | Sparks checkout no longer uses a guessed endpoint at all — it inserts into `spark_orders` directly (RLS-confirmed). `cancel-auto-renew` has no RPC and isn't covered by v3 either, so it's still a guessed path | `lib/repositories/sparks_repository.dart`, `lib/repositories/membership_repository.dart` |
| `touch_last_seen()`, `media_upload_usage()`/`media_tier_limits()` | **Unconfirmed** | Not in v2's function list and not covered by v3 | `lib/repositories/profile_repository.dart`, `lib/repositories/media_repository.dart` |
| `connect_usage()` return shape | **Unconfirmed** | Exact key names for "connects used today"/"daily limit" aren't given. `HomeDashboardScreen._extractInt` tries several likely keys and falls back to 0 | `lib/screens/home/home_dashboard_screen.dart` |
| `EventSpeaker` (`community_events.speakers` inner shape) | **Unconfirmed** | `speakers` is confirmed `jsonb`, but every example row is `[]`, so its inner object shape is still a guess | `lib/models/community_event.dart` |
| `spark_services.image_url` / `vendors.logo_url` | **Unconfirmed shape** | Named `_url` but live under a *private* storage bucket (`spark-images`) per §10 — could be a plain external URL or a storage path needing a signed link. `RemoteImage` tries both | `lib/widgets/remote_image.dart` |

None of these need a client-side change if they're wrong — each is
isolated to the one file listed, so a mismatch is a one-file fix.

**`profiles.age`** is a number, but the Spotlight questionnaire's age
step collects a *bracket* ("25-30") to match the design. The bracket
string itself is what's sent as sign-up metadata (key `age_bracket`) —
nothing currently converts it to a single representative int for
`profiles.age`. If the backend trigger that reads sign-up metadata
expects a plain integer age, either add that conversion in
`SpotlightScreen` before sign-up, or have the trigger parse the bracket
itself.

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
