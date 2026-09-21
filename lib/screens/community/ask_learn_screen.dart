import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../models/community_question.dart';
import '../../repositories/ask_learn_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_header.dart';

const _categories = ['All', 'Courtship', 'Purity', 'Finances', 'Family'];

/// Matches the "Ask & Learn" design: search field, category pills, a
/// featured question card, then a list of Q&A/article rows. Reached from
/// the Community hub's "Ask & Learn" tile (/community/ask-and-learn),
/// replacing the earlier ComingSoonScreen placeholder there.
class AskLearnScreen extends StatefulWidget {
  const AskLearnScreen({super.key});

  @override
  State<AskLearnScreen> createState() => _AskLearnScreenState();
}

class _AskLearnScreenState extends State<AskLearnScreen> {
  final _repository = AskLearnRepository();
  String _category = 'All';
  String _query = '';
  List<CommunityQuestion> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await _repository.fetchAll(category: _category);
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectCategory(String category) async {
    setState(() => _category = category);
    await _load();
  }

  List<CommunityQuestion> get _visible {
    if (_query.isEmpty) return _items;
    final q = _query.toLowerCase();
    return _items.where((i) => i.title.toLowerCase().contains(q)).toList();
  }

  Future<void> _openAskDialog() async {
    final controller = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Ask a question', style: AppTextStyles.bodyBold()),
        content: TextField(
          controller: controller,
          maxLines: 4,
          style: AppTextStyles.body(),
          decoration: InputDecoration(
            hintText: 'What would you like to ask the community?',
            hintStyle: AppTextStyles.secondary(),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.cardBorderDark)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => context.pop(false), child: Text('Cancel', style: AppTextStyles.secondary())),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text('Post', style: AppTextStyles.bodyBold(color: AppColors.lime)),
          ),
        ],
      ),
    );
    if (submitted != true || controller.text.trim().isEmpty) return;
    try {
      await _repository.askQuestion(title: controller.text.trim(), category: _category == 'All' ? null : _category);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Question posted.')));
      _load();
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _visible;
    final featured = items.where((i) => i.featured).isNotEmpty ? items.firstWhere((i) => i.featured) : null;
    final rest = featured == null ? items : items.where((i) => i.id != featured.id).toList();

    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppDimens.space3),
              const ScreenHeader(title: 'Ask & Learn', subtitle: 'Questions the family has answered together'),
              const SizedBox(height: AppDimens.space4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                decoration: BoxDecoration(
                  color: AppColors.cardFillDark,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCard),
                  border: Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, size: 18, color: AppColors.muted),
                    const SizedBox(width: AppDimens.space2),
                    Expanded(
                      child: TextField(
                        style: AppTextStyles.body(),
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Search a question or topic',
                          hintStyle: AppTextStyles.secondary(),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.space3),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppDimens.space2),
                  itemBuilder: (context, i) {
                    final c = _categories[i];
                    final active = c == _category;
                    return GestureDetector(
                      onTap: () => _selectCategory(c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: active ? AppColors.lime : AppColors.cardFillDark,
                          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                          border: active ? null : Border.all(color: AppColors.cardBorderDark, width: AppDimens.borderWidth),
                        ),
                        child: Text(c, style: AppTextStyles.label(color: active ? AppColors.ink : AppColors.cream)),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppDimens.space4),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : items.isEmpty
                        ? Center(child: Text('No questions yet — be the first to ask.', style: AppTextStyles.secondary()))
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppColors.lime,
                            child: ListView(
                              children: [
                                if (featured != null) ...[
                                  Text('FEATURED', style: AppTextStyles.label(color: AppColors.muted)),
                                  const SizedBox(height: AppDimens.space2),
                                  _QuestionCard(item: featured, featured: true),
                                  const SizedBox(height: AppDimens.space4),
                                ],
                                for (final item in rest) ...[
                                  _QuestionCard(item: item),
                                  const SizedBox(height: AppDimens.space3),
                                ],
                                const SizedBox(height: AppDimens.space6),
                              ],
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAskDialog,
        backgroundColor: AppColors.lime,
        foregroundColor: AppColors.ink,
        icon: const Icon(Icons.add),
        label: const Text('Ask a question'),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({required this.item, this.featured = false});
  final CommunityQuestion item;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppDimens.space4),
      decoration: BoxDecoration(
        color: featured ? AppColors.cardFillActive : AppColors.cardFillDark,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: featured ? AppColors.lime.withOpacity(0.4) : AppColors.cardBorderDark, width: AppDimens.borderWidth),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(item.isArticle ? Icons.article_outlined : Icons.help_outline, size: 16, color: AppColors.lime),
              const SizedBox(width: AppDimens.space2),
              Text(item.isArticle ? 'ARTICLE' : 'QUESTION', style: AppTextStyles.label(color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: AppDimens.space2),
          Text(item.title, style: AppTextStyles.bodyBold()),
          const SizedBox(height: AppDimens.space2),
          Row(
            children: [
              if ((item.authorName ?? '').isNotEmpty) ...[
                Text(item.authorName!, style: AppTextStyles.secondary()),
                Text('  ·  ', style: AppTextStyles.secondary()),
              ],
              if (item.isArticle && item.minutesRead != null)
                Text('${item.minutesRead} min read', style: AppTextStyles.secondary())
              else
                Text('${item.answerCount} answers', style: AppTextStyles.secondary()),
            ],
          ),
        ],
      ),
    );
  }
}
