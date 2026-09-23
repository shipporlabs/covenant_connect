# Covenant Connect — Flutter App

A Flutter rebuild of the Covenant Connect mobile screens — splash, welcome,
sign-in, the full 7-step Spotlight questionnaire, forgot-password/reset
flow, the Home dashboard, member profile, browse/matches, chat, membership,
a Community hub (events, Love Stories, sound, and more), notifications, and
profile & settings — matching the supplied designs: colors, type scale,
spacing, corner radii, and the no-bubble chat rule, as closely as Flutter
allows.

The bottom nav is **Home / Matches / Chats / Community / Profile**.

## Getting started

```bash
flutter pub get
flutter run
```

Requires Flutter 3.22+ (Dart 3.3+). The app opens on the splash screen,
checks for a real Supabase session, and routes to `/home` if one exists
or `/welcome` if not.

## Backend

This app is wired to the real Covenant Connect Supabase backend — see
**[BACKEND_INTEGRATION.md](./BACKEND_INTEGRATION.md)** for what's wired
up, the native setup still required (deep links, Google Sign-In), and a
consolidated list of every schema assumption made along the way that's
worth checking against `src/integrations/supabase/types.ts`.

## Project structure

```
lib/
  theme/          Colors, spacing/radius tokens, text styles, ThemeData
  routing/        go_router setup (bottom-nav shell + full-screen routes)
  widgets/        Shared building blocks (buttons, cards, pills, avatar,
                  bottom nav, brand mark, text field, screen header)
  models/         Plain data classes (Member, Conversation, CommunityEvent,
                  SoundItem, MembershipPlan)
  data/           Mock data standing in for the real Supabase-backed API
  screens/        One folder per screen area
assets/
  images/         Your exported logo/photos go here — see its README
  icons/          Custom icon assets, if you want to replace the built-in
                  Material icons used for the bottom nav — see its README
  fonts/          Only needed if you bundle fonts locally instead of using
                  google_fonts — see its README
```

## Navigation

Built with `go_router`. There's one `StatefulShellRoute` powering the
five-tab bottom nav (**Home / Matches / Chats / Community / Profile**) —
each tab keeps its own navigation stack, so pushing a detail screen (a
member profile from Matches, or Membership from Profile) still shows the
bottom nav underneath, matching the source screenshots.

A few screens deliberately escape the shell and hide the bottom nav,
because that's what the designs show:
- the full conversation view (`/chats/:id`)
- notifications (`/notifications`)
- profile settings (`/profile/settings`)
- the whole auth/questionnaire flow
- the full-screen Covenant Sound player (`/community/sound/now-playing/:id`)
- the Send-a-Spark flow and its confirmation (`/community/sparks/:id/send`, `/community/sparks/sent/:orderId`)

Route map:

| Path                            | Screen                          | Bottom nav visible? |
|----------------------------------|----------------------------------|----------------------|
| `/splash`                       | Splash                           | —                    |
| `/welcome`                      | Welcome / onboarding             | —                    |
| `/sign-in`                      | Sign in                          | —                    |
| `/auth/forgot-password`         | Forgot password                  | —                    |
| `/auth/reset-link-sent`         | Reset link sent                  | —                    |
| `/auth/reset-password`          | Set a new password               | —                    |
| `/questionnaire`                | Spotlight questionnaire (7 steps)| —                    |
| `/questionnaire/welcome`        | Spotlight complete               | —                    |
| `/home`                         | Home dashboard                   | ✅ (Home tab)         |
| `/matches`                      | Browse/matches grid              | ✅ (Matches tab)      |
| `/matches/member/:id`           | Member profile                   | ✅ (Matches tab)      |
| `/chats`                        | Chat list                        | ✅ (Chats tab)        |
| `/chats/:id`                    | Full conversation — `:id` is the **other member's `profiles.id`**, not a connection/thread id (the real `messages` table has no thread FK, see BACKEND_INTEGRATION.md §0) | ❌ |
| `/notifications`                | Notifications                    | ❌                    |
| `/community`                    | Community hub                    | ✅ (Community tab)    |
| `/community/love-stories`       | Love Stories                     | ✅ (Community tab)    |
| `/community/events`             | Community events (Upcoming/Live/Past) | ✅ (Community tab) |
| `/community/events/:id`         | Event detail + RSVP               | ✅ (Community tab)    |
| `/community/events/:id/confirmed` | RSVP confirmed ("You're going") | ✅ (Community tab)    |
| `/community/sound`              | The Covenant Sound hub           | ✅ (Community tab)    |
| `/community/sound/:id`          | Sound teaching detail             | ✅ (Community tab)    |
| `/community/sound/now-playing/:id` | Full-screen Now Playing        | ❌                    |
| `/community/ask-and-learn`      | Ask & Learn                       | ✅ (Community tab)    |
| `/community/daily-wisdom`       | Daily Wisdom                      | ✅ (Community tab)    |
| `/community/sparks`             | Sparks marketplace                | ✅ (Community tab)    |
| `/community/sparks/:id`         | Spark detail                      | ✅ (Community tab)    |
| `/community/sparks/:id/send`    | Send this Spark                   | ❌                    |
| `/community/sparks/sent/:orderId` | Spark sent confirmation         | ❌                    |
| `/community/sparks/orders`      | Your orders                       | ✅ (Community tab)    |
| `/profile`                      | Profile home                     | ✅ (Profile tab)      |
| `/profile/membership`           | Membership plans                 | ✅ (Profile tab)      |
| `/profile/settings`             | Profile & settings               | ❌                    |

## Design-to-dp conversion

The designs are a 1080×2340px canvas — a 360×780dp phone at 3×. Every
measurement in `lib/theme/app_dimens.dart` is that spec's px value divided
by 3, so if you need to add a new measurement, follow the same rule
(`px / 3`) rather than eyeballing it. Colors and font sizes work the same
way in `app_colors.dart` and `app_text_styles.dart`.

## Fonts

Gloock (display) and Outfit (heading/body/secondary/label) are fetched at
runtime via the `google_fonts` package — no font files need to be bundled
for the app to render correctly. See `assets/fonts/README.md` if you'd
rather bundle them locally.

## Adding your real assets

Nothing here blocks you from swapping placeholders for the real thing:

- **Logo** — `lib/widgets/brand_mark.dart` currently hand-draws an
  approximation of the interlocking-knot mark. Drop the real export into
  `assets/images/` and swap the `CustomPaint` for an `Image.asset` call.
- **Avatars** — `lib/widgets/avatar_placeholder.dart` recreates the
  gradient head-and-shoulders illustration used throughout the designs
  (there are no real photos in the source screens). Swap it for
  `Image.asset`/`Image.network` when you have real member photos.
- **Bottom nav icons** — currently Material icons (`Icons.home_outlined`,
  `Icons.favorite_border`, `Icons.chat_bubble_outline`,
  `Icons.groups_outlined`, `Icons.person_outline`), matching the simple
  glyphs in the designs. See `assets/icons/README.md` if you want custom
  SVGs instead.

## A note on the Profile Settings screen

`13-profile-settings.svg`/`19-profile-settings.png` were unreadable in an
earlier pass, so this screen was first built from the rest of the app's
visual language rather than traced from the real design. Those files are
now readable, and `lib/screens/settings/profile_settings_screen.dart` has
been rebuilt to match: avatar + profile-completeness bar, then Account /
Matching / Notifications / Privacy & Support sections, ending in a red
"Delete my account" row.

## A note on Covenant Sound playback

The "Now Playing" full-screen player (`lib/screens/sound/now_playing_screen.dart`)
and the play/pause controls on the Sound hub/detail screens are **UI
only** — no audio ever actually plays. No audio-player package
(`just_audio`, `audioplayers`, etc.) is in `pubspec.yaml`, and `pub get`
couldn't be run in the sandbox this was built in to add one. Wire a real
player against `SoundItem.audioUrl` when you add the package; nothing
else about these screens needs to change.

## Mock data → real backend

Done — see [BACKEND_INTEGRATION.md](./BACKEND_INTEGRATION.md). What's
left in `lib/data/mock_data.dart` is just the Spotlight questionnaire's
static option lists and a small client-side rotation of prayer-prompt
scriptures shown on the Home dashboard (no backend table for that exists
in the guide).

## Known gaps / things to sanity-check yourself

This was built and manually reviewed (brace/paren balance, every model
field cross-checked against every screen's usage, every repository
method cross-checked against every call site, every route cross-
referenced) without access to the Flutter/Dart SDK in the environment it
was written in, so it hasn't been run through `flutter analyze` or
`flutter run` yet. Do that first:

```bash
flutter pub get
flutter analyze
```

and fix anything that surfaces. See
[BACKEND_INTEGRATION.md](./BACKEND_INTEGRATION.md) §3 for the schema
assumptions most likely to need a tweak once you have
`src/integrations/supabase/types.ts` in hand, and §2 for the native
platform setup (deep links, Google Sign-In) still required before auth
fully works end to end.
