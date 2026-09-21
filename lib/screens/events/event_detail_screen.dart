import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/community_event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/member_avatar.dart';

/// Full event page: cover, title, date/time/host/format rows,
/// description, speakers, attending count, and an RSVP button that opens
/// [_RsvpSheet] before actually calling `EventsRepository.rsvp`.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.eventId});

  final String eventId;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _repository = EventsRepository();
  CommunityEvent? _event;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final event = await _repository.eventDetails(widget.eventId);
      if (mounted) setState(() => _event = event);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openRsvpSheet() async {
    final event = _event;
    if (event == null) return;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.inkDeep,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimens.radiusCard * 2))),
      builder: (context) => _RsvpSheet(event: event),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await _repository.rsvp(event.id);
      if (mounted) context.push('/community/events/${event.id}/confirmed');
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRsvp() async {
    final event = _event;
    if (event == null) return;
    setState(() => _busy = true);
    try {
      await _repository.cancelRsvp(event.id);
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('RSVP cancelled.')));
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading || event == null
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppDimens.space3),
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => context.pop(),
                          icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text('EVENT', style: AppTextStyles.heading()),
                              Text(event.rsvped ? "You're confirmed" : 'All times in WAT', style: AppTextStyles.secondary()),
                            ],
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                      child: Container(
                        height: 220,
                        width: double.infinity,
                        decoration: BoxDecoration(border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: MemberAvatar(storagePath: event.coverStoragePath, bucket: AppConfig.bucketEventMedia),
                            ),
                            if (event.formatLabel != null || event.isOnline)
                              Positioned(
                                top: AppDimens.space3,
                                left: AppDimens.space3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: AppColors.lime, width: AppDimens.borderWidth),
                                  ),
                                  child: Text(event.isOnline ? 'WEBINAR' : 'IN PERSON', style: AppTextStyles.label(color: AppColors.lime)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Text(event.title, style: AppTextStyles.displayMedium().copyWith(fontSize: 24)),
                    const SizedBox(height: AppDimens.space4),
                    _InfoRow(label: 'Date', value: _dateOnly(event)),
                    _InfoRow(label: 'Time', value: event.dateLabel.contains('·') ? event.dateLabel.split('·').last.trim() : event.dateLabel),
                    if (event.hostName != null) _InfoRow(label: 'Host', value: event.hostName!),
                    _InfoRow(label: 'Format', value: event.formatLabel ?? (event.isOnline ? 'Online' : event.location), isLast: event.description == null && event.speakers.isEmpty),
                    if (event.description != null) ...[
                      const SizedBox(height: AppDimens.space4),
                      Text(event.description!, style: AppTextStyles.body(color: AppColors.muted)),
                    ],
                    if (event.speakers.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space6),
                      Text('SPEAKERS', style: AppTextStyles.label(color: AppColors.muted)),
                      const SizedBox(height: AppDimens.space3),
                      for (final speaker in event.speakers) ...[
                        Container(
                          padding: const EdgeInsets.all(AppDimens.space3),
                          decoration: BoxDecoration(
                            color: AppColors.cardFillDark,
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 44,
                                height: 44,
                                child: MemberAvatar(storagePath: speaker.avatarStoragePath, borderRadius: 22),
                              ),
                              const SizedBox(width: AppDimens.space3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(speaker.name, style: AppTextStyles.bodyBold()),
                                    if (speaker.role != null) Text(speaker.role!, style: AppTextStyles.secondary(color: AppColors.lime)),
                                    if (speaker.bio != null) ...[
                                      const SizedBox(height: 2),
                                      Text(speaker.bio!, style: AppTextStyles.secondary()),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppDimens.space3),
                      ],
                    ],
                    const SizedBox(height: AppDimens.space4),
                    if (event.attendingCount != null)
                      Text('${event.attendingCount} members attending', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                    const SizedBox(height: AppDimens.space3),
                    if (event.rsvped)
                      SecondaryButton(
                        label: _busy ? '...' : 'Cancel my RSVP',
                        borderColor: AppColors.alert.withOpacity(0.5),
                        foregroundColor: AppColors.alert,
                        onPressed: _busy ? null : _cancelRsvp,
                      )
                    else
                      PrimaryButton(label: _busy ? '...' : 'RSVP — save my place', onPressed: _busy ? null : _openRsvpSheet),
                    const SizedBox(height: AppDimens.space6),
                  ],
                ),
              ),
      ),
    );
  }

  static String _dateOnly(CommunityEvent event) {
    if (event.startsAt == null) return event.dateLabel;
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['January','February','March','April','May','June','July','August','September','October','November','December'];
    final d = event.startsAt!.toLocal();
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.isLast = false});
  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
      decoration: BoxDecoration(
        border: isLast ? null : Border(bottom: BorderSide(color: AppColors.cardBorderDark, width: AppDimens.borderWidth)),
      ),
      child: Row(
        children: [
          Text(label, style: AppTextStyles.secondary()),
          const Spacer(),
          Text(value, style: AppTextStyles.bodyBold()),
        ],
      ),
    );
  }
}

class _RsvpSheet extends StatefulWidget {
  const _RsvpSheet({required this.event});
  final CommunityEvent event;

  @override
  State<_RsvpSheet> createState() => _RsvpSheetState();
}

class _RsvpSheetState extends State<_RsvpSheet> {
  bool _remind24h = true;
  bool _remind1h = true;
  bool _addToCalendar = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.cardBorderDark, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: AppDimens.space4),
            Text('Confirm your place', style: AppTextStyles.displaySmall().copyWith(fontSize: 18)),
            const SizedBox(height: AppDimens.space1),
            Text('${widget.event.dateLabel}${widget.event.isOnline ? ' · Online' : ''}', style: AppTextStyles.secondary()),
            const SizedBox(height: AppDimens.space4),
            Container(
              padding: const EdgeInsets.all(AppDimens.space3),
              decoration: BoxDecoration(
                color: AppColors.cardFillActive,
                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                border: Border.all(color: AppColors.lime, width: AppDimens.borderWidth),
              ),
              child: Row(
                children: [
                  const Icon(Icons.star, color: AppColors.lime, size: 16),
                  const SizedBox(width: AppDimens.space2),
                  Expanded(child: Text('Members-only · included in your plan', style: AppTextStyles.bodyBold())),
                ],
              ),
            ),
            const SizedBox(height: AppDimens.space3),
            _SheetToggleRow(
              title: 'Remind me 24 hours before',
              subtitle: 'Email and in-app',
              value: _remind24h,
              onChanged: (v) => setState(() => _remind24h = v),
            ),
            _SheetToggleRow(
              title: 'Remind me 1 hour before',
              subtitle: 'In-app only',
              value: _remind1h,
              onChanged: (v) => setState(() => _remind1h = v),
            ),
            _SheetToggleRow(
              title: 'Add to my calendar',
              subtitle: 'Google, Apple or Outlook',
              value: _addToCalendar,
              onChanged: (v) => setState(() => _addToCalendar = v),
            ),
            const SizedBox(height: AppDimens.space3),
            Text('A joining link appears here and in your email once you RSVP.', style: AppTextStyles.secondary()),
            const SizedBox(height: AppDimens.space4),
            PrimaryButton(label: 'Confirm my place', onPressed: () => context.pop(true)),
            const SizedBox(height: AppDimens.space3),
            Center(
              child: TextButton(onPressed: () => context.pop(false), child: Text('Not now', style: AppTextStyles.secondary())),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetToggleRow extends StatelessWidget {
  const _SheetToggleRow({required this.title, required this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimens.space3),
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
      decoration: BoxDecoration(
        color: AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyBold()),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTextStyles.secondary()),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: AppColors.ink,
            activeTrackColor: AppColors.lime,
            inactiveThumbColor: AppColors.muted,
            inactiveTrackColor: AppColors.cardFillDark,
          ),
        ],
      ),
    );
  }
}
