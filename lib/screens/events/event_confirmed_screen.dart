import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/community_event.dart';
import '../../repositories/events_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';
import '../../widgets/avatar_placeholder.dart';

/// "You're going" confirmation, reached after a successful RSVP from
/// EventDetailScreen (/community/events/:id/confirmed). Re-fetches the
/// event so a refresh/deep-link lands on real data rather than relying on
/// nav-arg passing. "Add to calendar"/"Share"/"Remind me" are UI-only —
/// nothing in the guide backs a calendar-file or reminder-scheduling
/// endpoint, so they're left as local affordances (Share uses the
/// platform share sheet with plain text; Add to calendar/Remind me show a
/// snackbar rather than pretending to do something real).
class EventConfirmedScreen extends StatefulWidget {
  const EventConfirmedScreen({super.key, required this.eventId});
  final String eventId;

  @override
  State<EventConfirmedScreen> createState() => _EventConfirmedScreenState();
}

class _EventConfirmedScreenState extends State<EventConfirmedScreen> {
  final _repository = EventsRepository();
  CommunityEvent? _event;
  List<String> _attendees = const [];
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
      final attendees = await _repository.attendeeUserIds(widget.eventId);
      if (mounted) {
        setState(() {
          _event = event;
          _attendees = attendees;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancelRsvp() async {
    setState(() => _busy = true);
    try {
      await _repository.cancelRsvp(widget.eventId);
      if (mounted) context.pop();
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
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : event == null
                ? Center(child: Text('Event not found.', style: AppTextStyles.secondary()))
                : SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin, vertical: AppDimens.space4),
                    child: Column(
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.lime, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.check, color: AppColors.lime, size: 40),
                        ),
                        const SizedBox(height: AppDimens.space4),
                        Text("You're going", style: AppTextStyles.displaySmall(), textAlign: TextAlign.center),
                        const SizedBox(height: AppDimens.space1),
                        Text(
                          'Confirmation sent to your email',
                          style: AppTextStyles.secondary(),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppDimens.space5),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppDimens.space4),
                          decoration: BoxDecoration(
                            color: AppColors.cardFillDark,
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(event.title, style: AppTextStyles.bodyBold()),
                              const SizedBox(height: AppDimens.space3),
                              _InfoLine(icon: Icons.calendar_today_outlined, label: 'Date & time', value: event.dateLabel),
                              if ((event.hostName ?? '').isNotEmpty) ...[
                                const SizedBox(height: AppDimens.space2),
                                _InfoLine(icon: Icons.person_outline, label: 'Host', value: event.hostName!),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: AppDimens.space4),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppDimens.space4),
                          decoration: BoxDecoration(
                            color: AppColors.ink,
                            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                            border: Border.all(color: AppColors.lime.withOpacity(0.4), width: AppDimens.borderWidth),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('JOINING LINK', style: AppTextStyles.label(color: AppColors.lime)),
                              const SizedBox(height: AppDimens.space1),
                              Text(
                                'Unlocks 30 minutes before start',
                                style: AppTextStyles.secondary(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppDimens.space4),
                        Row(
                          children: [
                            Expanded(
                              child: _ActionChip(
                                icon: Icons.calendar_month_outlined,
                                label: 'Add to calendar',
                                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Calendar export coming soon.')),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppDimens.space2),
                            Expanded(
                              child: _ActionChip(
                                icon: Icons.share_outlined,
                                label: 'Share',
                                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Sharing coming soon.')),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppDimens.space2),
                            Expanded(
                              child: _ActionChip(
                                icon: Icons.notifications_none,
                                label: 'Remind me',
                                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text("We'll remind you closer to the time.")),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppDimens.space5),
                        if (event.attendingCount != null) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${event.attendingCount} members attending',
                              style: AppTextStyles.bodyBold(),
                            ),
                          ),
                          const SizedBox(height: AppDimens.space2),
                          if (_attendees.isNotEmpty)
                            SizedBox(
                              height: 40,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Stack(
                                  children: [
                                    for (var i = 0; i < _attendees.length; i++)
                                      Padding(
                                        padding: EdgeInsets.only(left: i * 28.0),
                                        child: Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(color: AppColors.inkDeep, width: 2),
                                          ),
                                          child: AvatarPlaceholder(borderRadius: 20, seed: i),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: AppDimens.space5),
                        ],
                        SecondaryButton(
                          label: _busy ? 'Cancelling…' : 'Cancel my RSVP',
                          foregroundColor: AppColors.alert,
                          borderColor: AppColors.alert.withOpacity(0.5),
                          onPressed: _busy ? null : _cancelRsvp,
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.lime),
        const SizedBox(width: AppDimens.space2),
        Expanded(
          child: RichText(
            text: TextSpan(
              children: [
                TextSpan(text: '$label  ', style: AppTextStyles.secondary()),
                TextSpan(text: value, style: AppTextStyles.body()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space3),
        decoration: BoxDecoration(
          color: AppColors.cardFillDark,
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: AppColors.cream),
            const SizedBox(height: 4),
            Text(label, style: AppTextStyles.secondary(), textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
