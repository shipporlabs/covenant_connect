# assets/fonts

This project fetches Gloock and Outfit via the google_fonts package at
runtime (see lib/theme/app_text_styles.dart), so you do not need to put
files here for the app to look right.

If you would rather bundle the fonts locally (e.g. for fully offline
builds, or app-store review reasons), download the .ttf files from
https://fonts.google.com/specimen/Gloock and
https://fonts.google.com/specimen/Outfit, place them here as:

  Gloock-Regular.ttf
  Outfit-Regular.ttf
  Outfit-Bold.ttf

then uncomment the fonts: block at the bottom of pubspec.yaml and replace
every GoogleFonts.gloock() / GoogleFonts.outfit() call in
lib/theme/app_text_styles.dart with TextStyle(fontFamily: "Gloock"/"Outfit").
