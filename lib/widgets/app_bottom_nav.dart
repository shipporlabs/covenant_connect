import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

class NavItemData {
  const NavItemData({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

const List<NavItemData> kNavItems = [
  NavItemData(icon: Icons.home_outlined, label: 'Home'),
  NavItemData(icon: Icons.favorite_border, label: 'Matches'),
  NavItemData(icon: Icons.chat_bubble_outline, label: 'Chats'),
  NavItemData(icon: Icons.groups_outlined, label: 'Community'),
  NavItemData(icon: Icons.person_outline, label: 'Profile'),
];

/// The persistent 5-item bottom nav. 190px (63dp) tall, active item gets a
/// 14% lime rounded backing behind its icon.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.badgeCounts = const {},
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Maps a nav item's index (see [kNavItems]) to an unread/pending count
  /// to show as a small badge on its icon — e.g. `{2: unreadMessageCount}`
  /// for the Chats tab. An index with no entry, or a count of 0, gets no
  /// badge at all.
  final Map<int, int> badgeCounts;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppDimens.bottomNavHeight,
      decoration: BoxDecoration(
        color: AppColors.inkDeep,
        border: Border(top: BorderSide(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
      ),
      child: Row(
        children: List.generate(kNavItems.length, (i) {
          final item = kNavItems[i];
          final active = i == currentIndex;
          final count = badgeCounts[i] ?? 0;
          return Expanded(
            child: InkWell(
              onTap: () => onTap(i),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space1),
                        decoration: BoxDecoration(
                          color: active ? AppColors.navActiveBacking : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                        ),
                        child: Icon(
                          item.icon,
                          size: 20,
                          color: active ? AppColors.lime : AppColors.muted,
                        ),
                      ),
                      if (count > 0)
                        Positioned(
                          top: -2,
                          right: 4,
                          child: _NavBadge(count: count),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.label,
                    style: AppTextStyles.secondary(color: active ? AppColors.lime : AppColors.muted).copyWith(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      fontSize: 8.3,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// The small red counter pill shown on a nav icon — "1" to "9", then "9+"
/// past that so it never has to grow past two characters.
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count > 9 ? '9+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.alert,
        shape: label.length > 1 ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: label.length > 1 ? BorderRadius.circular(8) : null,
        border: Border.all(color: AppColors.inkDeep, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: AppTextStyles.label(color: AppColors.cream).copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      ),
    );
  }
}