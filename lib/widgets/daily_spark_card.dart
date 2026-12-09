import 'package:flutter/material.dart';
import '../repositories/daily_spark_repository.dart';
import '../services/backend_error.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

/// The Daily Spark on Home — screens 01–05, v3.6 §2.3.
///
/// - 01/02 choice kinds: options as buttons; picking one lights it up
///   and enables "Answer · +5 Points".
/// - 04 written kinds: a 280-character box, "Only you and our team can
///   see your answer."
/// - 03/05 answered: results as percentage bars with "· your pick" (and
///   a tick on the correct quiz option), or "Community results appear
///   once 5 members have answered." until there are five answers.
///
/// After a successful answer it shows the points toast and calls
/// [onAnswered] so Home reloads the Spark and the Points tile.
class DailySparkCard extends StatefulWidget {
  const DailySparkCard({super.key, required this.spark, required this.onAnswered});

  final DailySpark spark;
  final VoidCallback onAnswered;

  @override
  State<DailySparkCard> createState() => _DailySparkCardState();
}

class _DailySparkCardState extends State<DailySparkCard> {
  final _repository = DailySparkRepository();
  final _text = TextEditingController();
  int? _picked;
  bool _sending = false;

  static const _cardFill = Color(0xFF15190A);
  static const _optionFill = Color(0xFF1C2109);
  static const _barFill = Color(0xFF333D12);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DailySparkCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spark.questionId != widget.spark.questionId) {
      _picked = null;
      _text.clear();
    }
  }

  bool get _canAnswer =>
      !_sending && (widget.spark.isWritten ? _text.text.trim().isNotEmpty : _picked != null);

  Future<void> _answer() async {
    final spark = widget.spark;
    setState(() => _sending = true);
    try {
      final reward = spark.isWritten
          ? await _repository.answer(text: _text.text.trim())
          : await _repository.answer(choice: _picked);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: AppColors.cream,
            behavior: SnackBarBehavior.floating,
            shape: const RoundedRectangleBorder(),
            content: Row(
              children: [
                const Icon(Icons.check, color: AppColors.lightForeground),
                const SizedBox(width: AppDimens.space3),
                Expanded(child: Text(reward.toast, style: AppTextStyles.bodyBold(color: AppColors.lightForeground).copyWith(fontSize: 14))),
              ],
            ),
          ),
        );
      widget.onAnswered();
    } catch (error) {
      if (!mounted) return;
      BackendError.showSnackBar(context, error);
      // "You already answered today's Spark." → reload the card.
      if (BackendError.messageFor(error).toLowerCase().contains('already answered')) widget.onAnswered();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spark = widget.spark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AppDimens.space4, AppDimens.space4, AppDimens.space4, AppDimens.space4),
      decoration: BoxDecoration(
        color: _cardFill,
        border: Border.all(color: AppColors.lime.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_outlined, size: 15, color: AppColors.lime),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'THE DAILY SPARK · ${spark.kindLabel.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label(color: AppColors.lime),
                ),
              ),
              if (spark.streak > 0) ...[
                const Icon(Icons.local_fire_department_outlined, size: 16, color: AppColors.lime),
                const SizedBox(width: 3),
                Text('${spark.streak}-day streak', style: AppTextStyles.secondary().copyWith(fontSize: 12)),
              ],
            ],
          ),
          const SizedBox(height: AppDimens.space3),
          Text(spark.prompt, style: AppTextStyles.displaySmall().copyWith(fontSize: 21, height: 1.2)),
          const SizedBox(height: AppDimens.space4),
          if (spark.answered) ..._answered(spark) else ..._unanswered(spark),
        ],
      ),
    );
  }

  List<Widget> _unanswered(DailySpark spark) {
    final next = DailySpark.nextBonus(spark.streak);
    return [
      if (spark.isWritten) ...[
        TextField(
          controller: _text,
          maxLength: DailySpark.maxTextLength,
          minLines: 3,
          maxLines: 5,
          onChanged: (_) => setState(() {}),
          style: AppTextStyles.body().copyWith(fontSize: 14, height: 1.5),
          cursorColor: AppColors.lime,
          decoration: InputDecoration(
            hintText: spark.kind == 'sentence' ? 'Finish the sentence…' : 'Write your answer…',
            hintStyle: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 14),
            filled: true,
            fillColor: Colors.black,
            counterStyle: AppTextStyles.secondary().copyWith(fontSize: 11),
            contentPadding: const EdgeInsets.all(AppDimens.space4),
            enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.lime)),
            focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: AppColors.lime, width: 1.4)),
          ),
        ),
        Text('Only you and our team can see your answer.', style: AppTextStyles.secondary().copyWith(fontSize: 12)),
        const SizedBox(height: AppDimens.space3),
      ] else ...[
        for (var i = 0; i < spark.options.length; i++) ...[
          _OptionButton(
            label: spark.options[i],
            selected: _picked == i,
            onTap: _sending ? null : () => setState(() => _picked = i),
          ),
          const SizedBox(height: AppDimens.space2),
        ],
        const SizedBox(height: AppDimens.space1),
      ],
      Row(
        children: [
          SizedBox(
            height: 46,
            child: ElevatedButton(
              onPressed: _canAnswer ? _answer : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.lime,
                foregroundColor: AppColors.lightForeground,
                disabledBackgroundColor: const Color(0xFF333D12),
                disabledForegroundColor: AppColors.lime.withOpacity(0.55),
                elevation: 0,
                shape: const RoundedRectangleBorder(),
                padding: const EdgeInsets.symmetric(horizontal: AppDimens.space6),
              ),
              child: Text(_sending ? 'SAVING…' : 'ANSWER · +5 POINTS', style: AppTextStyles.bodyBold(color: _canAnswer ? AppColors.lightForeground : AppColors.lime.withOpacity(0.55))),
            ),
          ),
          const SizedBox(width: AppDimens.space3),
          if (next != null)
            Expanded(
              child: Text(
                '${next.daysLeft} more day${next.daysLeft == 1 ? '' : 's'} to a +${next.bonus} streak bonus',
                style: AppTextStyles.secondary().copyWith(fontSize: 12),
              ),
            ),
        ],
      ),
    ];
  }

  List<Widget> _answered(DailySpark spark) {
    final next = DailySpark.nextBonus(spark.streak);
    final pct = spark.percentages;
    final footer = next == null
        ? 'Come back tomorrow for a new Spark.'
        : 'Come back tomorrow for a new Spark — ${next.daysLeft} more day${next.daysLeft == 1 ? '' : 's'} to +${next.bonus} bonus Points.';
    return [
      if (spark.isWritten) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppDimens.space4),
          decoration: BoxDecoration(color: Colors.black, border: Border.all(color: AppColors.lime.withOpacity(0.6))),
          child: Text(spark.myText ?? '', style: AppTextStyles.body().copyWith(fontSize: 14, height: 1.5)),
        ),
        const SizedBox(height: AppDimens.space2),
        Text('Only you and our team can see your answer.', style: AppTextStyles.secondary().copyWith(fontSize: 12)),
      ] else ...[
        for (var i = 0; i < spark.options.length; i++) ...[
          _ResultBar(
            label: spark.options[i],
            percent: pct?[i],
            mine: spark.myChoice == i,
            correct: spark.kind == 'quiz' && spark.correctIndex == i,
          ),
          const SizedBox(height: AppDimens.space2),
        ],
        if (pct == null)
          Padding(
            padding: const EdgeInsets.only(top: AppDimens.space1),
            child: Text('Community results appear once 5 members have answered.', style: AppTextStyles.secondary().copyWith(fontSize: 12)),
          ),
      ],
      const SizedBox(height: AppDimens.space2),
      Text(footer, style: AppTextStyles.secondary().copyWith(fontSize: 12)),
    ];
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space4),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF262C0E) : _DailySparkCardState._optionFill,
          border: Border.all(color: selected ? AppColors.lime : AppColors.cream.withOpacity(0.15), width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppTextStyles.body().copyWith(fontSize: 14.5))),
            selected
                ? const Icon(Icons.check_circle, color: AppColors.lime, size: 22)
                : Icon(Icons.radio_button_unchecked, color: AppColors.cream.withOpacity(0.3), size: 22),
          ],
        ),
      ),
    );
  }
}

class _ResultBar extends StatelessWidget {
  const _ResultBar({required this.label, required this.percent, required this.mine, required this.correct});
  final String label;
  final int? percent;
  final bool mine;
  final bool correct;

  @override
  Widget build(BuildContext context) {
    final p = percent;
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: _DailySparkCardState._optionFill,
        border: Border.all(color: mine ? AppColors.lime : AppColors.cream.withOpacity(0.08), width: mine ? 1.5 : 1),
      ),
      child: Stack(
        children: [
          if (p != null)
            FractionallySizedBox(
              widthFactor: (p / 100).clamp(0.0, 1.0),
              heightFactor: 1,
              child: Container(color: _DailySparkCardState._barFill),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          mine ? '$label · your pick' : label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body().copyWith(fontSize: 14),
                        ),
                      ),
                      if (correct) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.check, size: 16, color: AppColors.lime),
                      ],
                    ],
                  ),
                ),
                if (p != null) Text('$p%', style: AppTextStyles.bodyBold().copyWith(fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
