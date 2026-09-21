import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/app_config.dart';
import '../../models/sound_item.dart';
import '../../models/sound_pack.dart';
import '../../repositories/sound_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/member_avatar.dart';

/// A teaching's detail page: cover/video area, TEACHING tag, title, a
/// like/save/share row, and a reflections thread. Tapping the play
/// button pushes NowPlayingScreen. Reached at /community/sound/:id.
class SoundDetailScreen extends StatefulWidget {
  const SoundDetailScreen({super.key, required this.soundId});
  final String soundId;

  @override
  State<SoundDetailScreen> createState() => _SoundDetailScreenState();
}

class _SoundDetailScreenState extends State<SoundDetailScreen> {
  final _repository = SoundRepository();
  final _reflectionController = TextEditingController();
  SoundItem? _item;
  List<SoundReflection> _reflections = [];
  bool _loading = true;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reflectionController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final item = await _repository.soundDetails(widget.soundId);
      final reflections = await _repository.reflections(widget.soundId);
      if (mounted) {
        setState(() {
          _item = item;
          _reflections = reflections;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle({required bool like}) async {
    final item = _item;
    if (item == null) return;
    try {
      if (like) {
        await _repository.toggleLike(item.id, liked: !item.liked);
      } else {
        await _repository.toggleSave(item.id, saved: !item.saved);
      }
      _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  Future<void> _postReflection() async {
    final text = _reflectionController.text.trim();
    if (text.isEmpty) return;
    setState(() => _posting = true);
    try {
      await _repository.addReflection(widget.soundId, text);
      _reflectionController.clear();
      _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : item == null
                ? Center(child: Text('Not found.', style: AppTextStyles.secondary()))
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space2, vertical: AppDimens.space2),
                        child: Row(
                          children: [
                            IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, color: AppColors.cream)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
                          children: [
                            InkWell(
                              onTap: () => context.push('/community/sound/now-playing/${item.id}'),
                              borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                child: SizedBox(
                                  height: 200,
                                  width: double.infinity,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: MemberAvatar(storagePath: item.thumbnailStoragePath, bucket: AppConfig.bucketSoundThumbnails),
                                      ),
                                      Center(
                                        child: Container(
                                          width: 56,
                                          height: 56,
                                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.lime, width: 1.5)),
                                          child: const Icon(Icons.play_arrow, color: AppColors.lime, size: 28),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppDimens.space4),
                            Text(item.category.toUpperCase(), style: AppTextStyles.label(color: AppColors.lime)),
                            const SizedBox(height: 4),
                            Text(item.title, style: AppTextStyles.displaySmall().copyWith(fontSize: 20)),
                            const SizedBox(height: 4),
                            Text(item.duration, style: AppTextStyles.secondary()),
                            const SizedBox(height: AppDimens.space4),
                            Row(
                              children: [
                                _ActionButton(
                                  icon: item.liked ? Icons.favorite : Icons.favorite_border,
                                  active: item.liked,
                                  label: 'Like',
                                  onTap: () => _toggle(like: true),
                                ),
                                const SizedBox(width: AppDimens.space3),
                                _ActionButton(
                                  icon: item.saved ? Icons.bookmark : Icons.bookmark_border,
                                  active: item.saved,
                                  label: 'Save',
                                  onTap: () => _toggle(like: false),
                                ),
                                const SizedBox(width: AppDimens.space3),
                                _ActionButton(icon: Icons.share_outlined, active: false, label: 'Share', onTap: () {}),
                              ],
                            ),
                            const SizedBox(height: AppDimens.space6),
                            Text('Reflections', style: AppTextStyles.bodyBold()),
                            const SizedBox(height: AppDimens.space2),
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.cardFillDark,
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _reflectionController,
                                      style: AppTextStyles.body(),
                                      decoration: InputDecoration(
                                        hintText: 'Share what this stirred in you…',
                                        hintStyle: AppTextStyles.secondary(),
                                        border: InputBorder.none,
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: _posting ? null : _postReflection,
                                    icon: const Icon(Icons.send, color: AppColors.lime, size: 18),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppDimens.space4),
                            if (_reflections.isEmpty)
                              Text('Be the first to reflect.', style: AppTextStyles.secondary())
                            else
                              for (final r in _reflections) ...[
                                Padding(
                                  padding: const EdgeInsets.only(bottom: AppDimens.space3),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(width: 32, height: 32, child: MemberAvatar(storagePath: null, borderRadius: 16)),
                                      const SizedBox(width: AppDimens.space2),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(r.authorName ?? 'A member', style: AppTextStyles.bodyBold().copyWith(fontSize: 13)),
                                            const SizedBox(height: 2),
                                            Text(r.body, style: AppTextStyles.body()),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            const SizedBox(height: AppDimens.space6),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.active, required this.label, required this.onTap});
  final IconData icon;
  final bool active;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDimens.radiusPill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3, vertical: AppDimens.space2),
        decoration: BoxDecoration(
          color: active ? AppColors.cardFillActive : AppColors.cardFillDark,
          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
          border: Border.all(color: active ? AppColors.lime : AppColors.cardBorderDark, width: AppDimens.borderWidth),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: active ? AppColors.lime : AppColors.cream),
            const SizedBox(width: 6),
            Text(label, style: AppTextStyles.label(color: active ? AppColors.lime : AppColors.cream)),
          ],
        ),
      ),
    );
  }
}
