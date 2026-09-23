import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../repositories/notifications_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_card.dart';

/// Reached from the bell icon on the Home dashboard. The integration
/// guide's §7 note ("There's no bell/in-app-alerts UI yet... Add a bell
/// icon and a simple list screen when you're ready") is exactly what
/// this is — a plain read/mark-read list over the `notifications` table,
/// with a Realtime subscription for anything that arrives while open.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _repository = NotificationsRepository();
  List<AppNotification> _notifications = [];
  bool _loading = true;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _repository.subscribe((n) {
      if (mounted) setState(() => _notifications = [n, ..._notifications]);
    }).then((channel) {
      if (mounted) {
        _channel = channel;
      } else if (channel != null) {
        Supabase.instance.client.removeChannel(channel);
      }
    });
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final notifications = await _repository.fetchAll();
      if (mounted) setState(() => _notifications = notifications);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(AppNotification notification) async {
    if (notification.read) return;
    setState(() {
      _notifications = _notifications
          .map((n) => n.id == notification.id
              ? AppNotification(id: n.id, title: n.title, body: n.body, createdAt: n.createdAt, kind: n.kind, readAt: DateTime.now())
              : n)
          .toList();
    });
    try {
      await _repository.markRead(notification.id);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  void dispose() {
    if (_channel != null) Supabase.instance.client.removeChannel(_channel!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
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
                  Text('Notifications', style: AppTextStyles.heading()),
                ],
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _notifications.isEmpty
                        ? Center(child: Text('Nothing yet.', style: AppTextStyles.secondary()))
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView.separated(
                              itemCount: _notifications.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppDimens.space3),
                              itemBuilder: (context, i) {
                                final n = _notifications[i];
                                return AppCard(
                                  active: !n.read,
                                  onTap: () => _markRead(n),
                                  child: Row(
                                    children: [
                                      if (!n.read)
                                        Padding(
                                          padding: const EdgeInsets.only(right: AppDimens.space2),
                                          child: Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                                          ),
                                        ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(n.title, style: AppTextStyles.bodyBold()),
                                            const SizedBox(height: 2),
                                            Text(n.body, style: AppTextStyles.secondary()),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
