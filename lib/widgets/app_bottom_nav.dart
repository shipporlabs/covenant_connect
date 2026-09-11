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
  NavItemData(icon: Icons.favorite_border, label: 'Home'),
  NavItemData(icon: Icons.grid_view_rounded, label: 'Browse'),
  NavItemData(icon: Icons.chat_bubble_outline, label: 'Chats'),
  NavItemData(icon: Icons.play_circle_outline, label: 'Sound'),
  NavItemData(icon: Icons.person_outline, label: 'Profile'),
];

/// The persistent 5-item bottom nav. 190px (63dp) tall, active item gets a
/// 14% lime rounded backing behind its icon.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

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
          return Expanded(
            child: InkWell(
              onTap: () => onTap(i),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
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
