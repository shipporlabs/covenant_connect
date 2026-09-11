# Covenant Connect — Flutter App

A Flutter rebuild of the Covenant Connect mobile screens (splash, welcome,
sign-in, Spotlight questionnaire, member profile, browse, chat, membership,
community events, and sound), matching the supplied designs — colors, type
scale, spacing, corner radii, and the no-bubble chat rule — as closely as
Flutter allows.

## Getting started

```bash
flutter pub get
flutter run
```

Requires Flutter 3.22+ (Dart 3.3+). The app opens on the splash screen and
auto-navigates to the welcome screen after ~1.6s.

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
five-tab bottom nav (Home / Browse / Chats / Sound / Profile) — each tab
keeps its own navigation stack, so pushing a detail screen (a member
profile from Browse, or Membership from Profile) still shows the bottom
nav underneath, matching the source screenshots.

Two screens deliberately escape the shell and hide the bottom nav, because
that's what the designs show:
- the full conversation view (`/chats/:id`)
- profile settings (`/profile/settings`)

Route map:

| Path                          | Screen                  | Bottom nav visible? |
|--------------------------------|--------------------------|----------------------|
| `/splash`                     | Splash                   | —                    |
| `/welcome`                     | Welcome / onboarding     | —                    |
| `/sign-in`                     | Sign in                  | —                    |
| `/questionnaire`               | Spotlight questionnaire  | —                    |
| `/home`                        | Community events         | ✅ (Home tab)         |
| `/browse`                      | Browse members grid      | ✅ (Browse tab)       |
| `/browse/member/:id`           | Member profile           | ✅ (Browse tab)       |
| `/chats`                       | Chat list                | ✅ (Chats tab)        |
| `/chats/:id`                   | Full conversation        | ❌                    |
| `/sound`                       | The Covenant Sound       | ✅ (Sound tab)        |
| `/profile`                     | Profile home             | ✅ (Profile tab)      |
| `/profile/membership`          | Membership plans         | ✅ (Profile tab)      |
| `/profile/settings`            | Settings                 | ❌                    |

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
- **Bottom nav icons** — currently Material icons (`Icons.favorite_border`,
  etc.), matching the simple glyphs in the designs. See
  `assets/icons/README.md` if you want custom SVGs instead.

## A note on the Profile Settings screen

The 11th design file (`13-profile-settings.svg`) couldn't be read when
this was built — it didn't render as an image and wasn't present on disk.
`lib/screens/settings/profile_settings_screen.dart` was written to match
the rest of the app's visual language (same cards, spacing, type scale)
rather than traced from that file. Worth a side-by-side check against the
real design once you can share it as a PNG/JPG.

## Mock data → real backend

Everything currently reads from `lib/data/mock_data.dart`. Since the CEO's
brief is to reuse the existing Supabase backend, the natural next step is
a `repositories/` layer that fetches the same shapes (`Member`,
`Conversation`, `CommunityEvent`, `SoundItem`, `MembershipPlan`) from
Supabase and swaps out `MockData.*` call sites one screen at a time.

## Known gaps / things to sanity-check yourself

This was built and manually reviewed (brace/paren balance, constant and
route cross-referencing) without access to the Flutter/Dart SDK in the
environment it was written in, so it hasn't been run through
`flutter analyze` or `flutter run` yet. Do that first:

```bash
flutter pub get
flutter analyze
```

and fix anything that surfaces — most likely candidates are minor
lint-level things (unused imports, `const` opportunities) rather than
structural bugs, but treat this as a first pass, not a final one.
