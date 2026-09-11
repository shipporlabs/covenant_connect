# assets/images

Drop your exported design assets here. Suggested filenames (the code
already has comments pointing at these):

- `logo.png` or `logo.svg` — the interlocking-knot brand mark used on the
  splash screen and as the small header icon on Browse / Community events
  / Sound. Until you add this, `lib/widgets/brand_mark.dart` draws a
  hand-approximated version so the app still looks right.
- `splash-background.png` — if the splash screens radial glow / grid
  texture should be a real image rather than the flat colour used now.
- Any real member photos, if/when you move off the illustrated
  head-and-shoulders placeholder in `lib/widgets/avatar_placeholder.dart`.

If you add an SVG and want to render it directly (rather than exporting a
PNG), add the `flutter_svg` package to pubspec.yaml and swap the
`Image.asset(...)` calls accordingly.
