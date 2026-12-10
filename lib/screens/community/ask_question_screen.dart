import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/ask_learn_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';

/// Screen 43 — Ask a question. Category, the question (10+ characters)
/// and Ask anonymously. Sends `POST /ask { action: ask }` (v3.3 §5) and
/// opens screen 44.
class AskQuestionScreen extends StatefulWidget {
  const AskQuestionScreen({super.key, this.initialCategory});

  final String? initialCategory;

  /// Shown label → the category sent to the server.
  static const categories = {
    'Courtship': 'Dating & courtship',
    'Purity': 'Purity',
    'Finances': 'Finances',
    'Family': 'Family',
    'Faith & prayer': 'Faith & prayer',
  };

  @override
  State<AskQuestionScreen> createState() => _AskQuestionScreenState();
}

class _AskQuestionScreenState extends State<AskQuestionScreen> {
  final _repository = AskLearnRepository();
  final _question = TextEditingController();
  late String _category = AskQuestionScreen.categories.containsKey(widget.initialCategory)
      ? widget.initialCategory!
      : AskQuestionScreen.categories.keys.first;
  bool _anonymous = true;
  bool _sending = false;
  bool _tried = false;

  String? get _error => _tried && _question.text.trim().length < 10 ? 'Please write at least 10 characters.' : null;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() => _tried = true);
    if (_error != null) return;
    setState(() => _sending = true);
    try {
      await _repository.ask(
        category: AskQuestionScreen.categories[_category]!,
        question: _question.text.trim(),
        anonymous: _anonymous,
      );
      if (mounted) context.pushReplacement('/community/ask-and-learn/ask/sent', extra: _anonymous);
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: Column(
          children: [
            TitleBar(title: 'Ask a question', onBack: () => context.pop()),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Our counsellors answer questions each week.', style: AppTextStyles.body()),
                    const SizedBox(height: AppDimens.space6),
                    const SectionLabel('Category'),
                    const SizedBox(height: AppDimens.space3),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final c in AskQuestionScreen.categories.keys)
                          SquareChip(label: c, selected: c == _category, onTap: () => setState(() => _category = c)),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space4),
                    BoxedField(
                      label: 'Your question',
                      controller: _question,
                      hint: 'Write your question here...',
                      minLines: 8,
                      maxLines: 14,
                      maxLength: 1000,
                      errorText: _error,
                      onChanged: (_) {
                        if (_tried) setState(() {});
                      },
                    ),
                    const SizedBox(height: AppDimens.space5),
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 12, 14, 12),
                      decoration: BoxDecoration(
                        color: kFieldFill,
                        border: Border.all(color: AppColors.cream.withOpacity(0.15)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Ask anonymously', style: AppTextStyles.heading()),
                                const SizedBox(height: 2),
                                Text('Your name is hidden from members', style: AppTextStyles.secondary()),
                              ],
                            ),
                          ),
                          Switch(
                            value: _anonymous,
                            onChanged: (v) => setState(() => _anonymous = v),
                            activeColor: AppColors.ink,
                            activeTrackColor: AppColors.lime,
                            inactiveThumbColor: AppColors.cream,
                            inactiveTrackColor: AppColors.cream.withOpacity(0.15),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space6),
                    BigPrimaryButton(label: 'Send question', onPressed: _send, busy: _sending),
                    const SizedBox(height: AppDimens.space4),
                    Center(
                      child: Text(
                        'Minimum 10 characters. Answers appear on your dashboard.',
                        style: AppTextStyles.secondary(),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Screen 44 — Question sent.
class QuestionSentScreen extends StatelessWidget {
  const QuestionSentScreen({super.key, required this.anonymous});
  final bool anonymous;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkDeep,
      body: SafeArea(
        child: ResultScreenBody(
          icon: const Icon(Icons.priority_high, color: AppColors.lime, size: 64),
          title: 'Question sent',
          body: anonymous ? 'A counsellor will answer soon.\nYou asked anonymously.' : 'A counsellor will answer soon.',
          note: 'Answered questions appear under Ask & Learn.\nYou will be notified when yours is published.',
          primaryLabel: 'Back to Ask & Learn',
          onPrimary: () => context.go('/community/ask-and-learn'),
          secondaryLabel: 'Ask another question',
          onSecondary: () => context.pushReplacement('/community/ask-and-learn/ask'),
        ),
      ),
    );
  }
}
