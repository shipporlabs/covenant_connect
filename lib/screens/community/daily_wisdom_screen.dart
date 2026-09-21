import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/daily_wisdom.dart';
import '../../repositories/daily_wisdom_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Matches the "Daily Wisdom" design: date header, a verse-of-the-day
/// card, a reflection input, and a "Saved wisdom" list. Reached from the
/// Community hub's "Daily Wisdom" tile (/community/daily-wisdom),
/// replacing the earlier ComingSoonScreen placeholder there.
class DailyWisdomScreen extends StatefulWidget {
  const DailyWisdomScreen({super.key});

  @override
  State<DailyWisdomScreen> createState() => _DailyWisdomScreenState();
}

class _DailyWisdomScreenState extends State<DailyWisdomScreen> {
  final _repository = DailyWisdomRepository();
  final _reflectionController = TextEditingController();
  DailyWisdom? _today;
  List<SavedWisdom> _saved = [];
  bool _loading = true;
  bool _saving = false;
  bool _shareReflection = false;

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
      final today = await _repository.today();
      final saved = await _repository.savedWisdom();
      if (mounted) {
        setState(() {
          _today = today;
          _saved = saved;
        });
      }
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveReflection() async {
    final today = _today;
    final text = _reflectionController.text.trim();
    if (today == null || text.isEmpty) return;
    setState(() => _saving = true);
    try {
      await _repository.saveReflection(
        verse: today.verse,
        reference: today.reference,
        reflection: text,
        isPrivate: !_shareReflection,
      );
      _reflectionController.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reflection saved.')));
      _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = _today;
    final now = DateTime.now();
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final dateLabel = '${months[now.month - 1]} ${now.day}, ${now.year}';

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
            : Padding(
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
                              Text('DAILY WISDOM', style: AppTextStyles.heading()),
                              Text(dateLabel, style: AppTextStyles.secondary()),
                            ],
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        color: AppColors.lime,
                        child: ListView(
                          padding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
                          children: [
                            if (today != null)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(AppDimens.space5),
                                decoration: BoxDecoration(
                                  color: AppColors.cardFillActive,
                                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                  border: Border.all(color: AppColors.lime.withOpacity(0.4), width: AppDimens.borderWidth),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('VERSE OF THE DAY', style: AppTextStyles.label(color: AppColors.lime)),
                                    const SizedBox(height: AppDimens.space3),
                                    Text(today.verse, style: AppTextStyles.displaySmall().copyWith(fontSize: 20)),
                                    const SizedBox(height: AppDimens.space2),
                                    Text(today.reference, style: AppTextStyles.secondary()),
                                    if ((today.reflection ?? '').isNotEmpty) ...[
                                      const SizedBox(height: AppDimens.space3),
                                      Text(today.reflection!, style: AppTextStyles.body()),
                                    ],
                                    const SizedBox(height: AppDimens.space3),
                                    TextButton(
                                      onPressed: () {},
                                      style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                                      child: Text('Read the passage →', style: AppTextStyles.bodyBold(color: AppColors.lime)),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: AppDimens.space5),
                            Text('Your reflection', style: AppTextStyles.bodyBold()),
                            const SizedBox(height: AppDimens.space2),
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.cardFillDark,
                                borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                              ),
                              padding: const EdgeInsets.all(AppDimens.space3),
                              child: TextField(
                                controller: _reflectionController,
                                maxLines: 4,
                                style: AppTextStyles.body(),
                                decoration: InputDecoration(
                                  hintText: 'What does this verse stir in you today?',
                                  hintStyle: AppTextStyles.secondary(),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppDimens.space2),
                            Row(
                              children: [
                                Switch(
                                  value: _shareReflection,
                                  activeColor: AppColors.lime,
                                  onChanged: (v) => setState(() => _shareReflection = v),
                                ),
                                Expanded(child: Text('Share with the community (off = private, just for you)', style: AppTextStyles.secondary())),
                              ],
                            ),
                            const SizedBox(height: AppDimens.space3),
                            PrimaryButton(
                              label: _saving ? 'Saving…' : 'Save reflection',
                              onPressed: _saving ? null : _saveReflection,
                            ),
                            const SizedBox(height: AppDimens.space6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Saved wisdom', style: AppTextStyles.bodyBold()),
                                if (_saved.isNotEmpty)
                                  Text('View all', style: AppTextStyles.secondary(color: AppColors.lime)),
                              ],
                            ),
                            const SizedBox(height: AppDimens.space3),
                            if (_saved.isEmpty)
                              Text('Nothing saved yet — your reflections will show up here.', style: AppTextStyles.secondary())
                            else
                              for (final item in _saved) ...[
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(AppDimens.space3),
                                  margin: const EdgeInsets.only(bottom: AppDimens.space3),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardFillDark,
                                    borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                                    border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.reference, style: AppTextStyles.label(color: AppColors.lime)),
                                      const SizedBox(height: 4),
                                      Text(item.reflection, style: AppTextStyles.body()),
                                    ],
                                  ),
                                ),
                              ],
                          ],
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
