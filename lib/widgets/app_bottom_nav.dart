import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

class NavItemData {
  const NavItemData({required this.icon, required this.activeIcon, required this.label});
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

const List<NavItemData> kNavItems = [
  NavItemData(icon: Icons.home_outlined, activeIcon: Icons.home_outlined, label: 'Home'),
  NavItemData(icon: Icons.favorite_border, activeIcon: Icons.favorite_border, label: 'Matches'),
  NavItemData(icon: Icons.chat_bubble_outline, activeIcon: Icons.chat_bubble_outline, label: 'Chats'),
  NavItemData(icon: Icons.groups_outlined, activeIcon: Icons.groups_outlined, label: 'Community'),
  NavItemData(icon: Icons.person_outline, activeIcon: Icons.person_outline, label: 'Profile'),
];

/// The persistent 5-item bottom nav, matching the "15-dashboard" design:
/// flat bar with a hairline top border; the active tab is shown by a lime
/// icon + bold lime label (no filled backing), the rest are muted.
///
/// [badgeCounts] maps a tab index to an unread count (e.g. `{2: 3}` puts
/// a "3" badge on Chats). A count of 0 or a missing entry shows nothing.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.badgeCounts = const {},
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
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
          final color = active ? AppColors.lime : AppColors.muted;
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
                      Icon(active ? item.activeIcon : item.icon, size: 22, color: color),
                      if (count > 0)
                        Positioned(top: -4, right: -9, child: _NavBadge(count: count)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    style: AppTextStyles.secondary(color: color).copyWith(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      fontSize: 9,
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

/// Small red unread pill: shows 1–9, then "9+".
class _NavBadge extends StatelessWidget {
  const _NavBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = count > 9 ? '9+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: AppColors.alert,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.inkDeep, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(text, style: AppTextStyles.label(color: AppColors.cream).copyWith(fontSize: 9, height: 1.1)),
    );
  }
}