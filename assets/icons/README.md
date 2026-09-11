# assets/icons

Most icons in this build use Flutter built-in Material icon set
(Icons.favorite_border, Icons.grid_view_rounded, Icons.chat_bubble_outline,
Icons.play_circle_outline, Icons.person_outline, etc.) since the source
designs use simple universal glyphs for the bottom nav and inline actions.

Drop custom icon assets here if you want pixel-exact versions instead —
e.g. nav-home.svg, nav-browse.svg, nav-chats.svg, nav-sound.svg,
nav-profile.svg — and swap the Icon(...) widgets in
lib/widgets/app_bottom_nav.dart for Image.asset(...) or
SvgPicture.asset(...) calls.
