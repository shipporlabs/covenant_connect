import 'package:flutter/material.dart';
import '../../models/event.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';

/// Back chevron, a caps title and a small line under it ("All times shown
/// in WAT", "Happening now").
class EventsHeader extends StatelessWidget {
  const EventsHeader({super.key, required this.title, this.subtitle, required this.onBack});
  final String title;
  final String? subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: AppDimens.space1,
            child: IconButton(onPressed: onBack, icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30)),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title.toUpperCase(), style: AppTextStyles.heading().copyWith(letterSpacing: 0.4)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: AppTextStyles.secondary()),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The cover: the event picture, or the tinted calendar tile, with an
/// outlined badge ("HAPPENING NOW", "REPLAY AVAILABLE").
class EventCover extends StatelessWidget {
  const EventCover({super.key, this.imageUrl, this.badge, this.height = 150});
  final String? imageUrl;
  final String? badge;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tile = Container(color: kTintFill, alignment: Alignment.center, child: const Icon(Icons.calendar_today_outlined, color: AppColors.lime, size: 40));
    final url = imageUrl;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url == null) tile else Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => tile),
          if (badge != null)
            Positioned(
              left: 14,
              top: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(color: AppColors.inkDeep.withOpacity(0.55), border: Border.all(color: AppColors.lime)),
                child: Text(badge!.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime).copyWith(fontSize: 11)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Lime-bordered tinted box with a dot: "You're going · Live now".
class EventStatusBox extends StatelessWidget {
  const EventStatusBox({super.key, required this.title, this.body, this.icon});
  final String title;
  final String? body;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: kTintFill, border: Border.all(color: AppColors.lime.withOpacity(0.7))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          icon ??
              const Padding(
                padding: EdgeInsets.only(top: 5),
                child: Icon(Icons.circle, size: 12, color: AppColors.lime),
              ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.heading()),
                if (body != null) ...[
                  const SizedBox(height: 4),
                  Text(body!, style: AppTextStyles.secondary()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dark box with a lime caps label ("MEETING LINK", "RECORDING").
class EventInfoBox extends StatelessWidget {
  const EventInfoBox({super.key, required this.label, required this.lines});
  final String label;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime)),
          for (final l in lines) ...[
            const SizedBox(height: 6),
            Text(l, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8))),
          ],
        ],
      ),
    );
  }
}

/// "Date ........ Saturday 12 December 2026".
class EventKv extends StatelessWidget {
  const EventKv(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.12)))),
      child: Row(
        children: [
          Text(label, style: AppTextStyles.body(color: AppColors.muted)),
          const SizedBox(width: AppDimens.space4),
          Expanded(child: Text(value, textAlign: TextAlign.right, style: AppTextStyles.body())),
        ],
      ),
    );
  }
}

/// Outlined full-width button (Maybe, Change my RSVP, Back to…).
class EventOutlineButton extends StatelessWidget {
  const EventOutlineButton({super.key, required this.label, required this.onPressed, this.selected = false});
  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: selected ? kTintFill : kFieldFill,
          side: BorderSide(color: selected ? AppColors.lime : AppColors.cream.withOpacity(0.18)),
          shape: const RoundedRectangleBorder(),
        ),
        child: Text(label.toUpperCase(), style: AppTextStyles.bodyBold(color: selected ? AppColors.lime : AppColors.cream)),
      ),
    );
  }
}

class EventSpeakerCard extends StatelessWidget {
  const EventSpeakerCard({super.key, required this.speaker});
  final EventSpeaker speaker;

  @override
  Widget build(BuildContext context) {
    final s = speaker;
    final placeholder = Container(
      color: kTintFill,
      alignment: Alignment.center,
      child: const Icon(Icons.person_outline, color: AppColors.lime, size: 26),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: SizedBox(
              width: 48,
              height: 48,
              child: s.photoUrl == null
                  ? placeholder
                  : Image.network(s.photoUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: AppTextStyles.heading()),
                if (s.role != null) Text(s.role!, style: AppTextStyles.secondary(color: AppColors.lime)),
                if (s.bio != null) ...[
                  const SizedBox(height: 4),
                  Text(s.bio!, style: AppTextStyles.secondary()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
