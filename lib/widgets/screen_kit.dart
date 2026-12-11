import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

/// Shared pieces for the form, result and Points screens (41–44, 56–61).

const kFieldFill = Color(0xFF111210);
const kTintFill = Color(0xFF23270F);
final kTintBorder = AppColors.lime.withOpacity(0.35);

/// Centered caps title with a back chevron ("SHARE YOUR STORY").
class TitleBar extends StatelessWidget {
  const TitleBar({super.key, required this.title, this.onBack});
  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: AppDimens.space1,
            child: IconButton(
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56),
            child: Text(
              title.toUpperCase(),
              style: AppTextStyles.heading().copyWith(letterSpacing: 0.4),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Muted caps section label ("PHOTO OR VIDEO", "ACTIVE RIGHT NOW").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.divider = false});
  final String text;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
        if (divider) ...[
          const SizedBox(height: AppDimens.space3),
          Divider(height: 1, thickness: 1, color: AppColors.cream.withOpacity(0.12)),
        ],
      ],
    );
  }
}

/// Label over a dark boxed text field (screens 41 and 43).
class BoxedField extends StatelessWidget {
  const BoxedField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.minLines = 1,
    this.maxLines = 1,
    this.errorText,
    this.maxLength,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int minLines;
  final int maxLines;
  final String? errorText;
  final int? maxLength;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final error = errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.bodyBold(color: AppColors.muted)),
        const SizedBox(height: AppDimens.space2),
        Container(
          decoration: BoxDecoration(
            color: kFieldFill,
            border: Border.all(color: error != null ? AppColors.alert : AppColors.cream.withOpacity(0.15)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: TextField(
            controller: controller,
            minLines: minLines,
            maxLines: maxLines,
            maxLength: maxLength,
            onChanged: onChanged,
            textCapitalization: TextCapitalization.sentences,
            style: AppTextStyles.body(),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: AppTextStyles.body(color: AppColors.muted),
              border: InputBorder.none,
              isDense: true,
              counterText: '',
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error, style: AppTextStyles.secondary(color: AppColors.alert)),
        ],
      ],
    );
  }
}

/// Lime-tinted note box ("You will get a notification once it is
/// published.").
class TintNote extends StatelessWidget {
  const TintNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(color: kTintFill, border: Border.all(color: kTintBorder)),
      child: Text(text, style: AppTextStyles.body().copyWith(height: 1.5)),
    );
  }
}

/// Big lime 56dp-tall primary button used on these screens.
class BigPrimaryButton extends StatelessWidget {
  const BigPrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: busy ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.lime,
          foregroundColor: AppColors.ink,
          disabledBackgroundColor: AppColors.lime.withOpacity(0.45),
          shape: const RoundedRectangleBorder(),
          elevation: 0,
        ),
        child: busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink))
            : Text(label, style: AppTextStyles.heading(color: AppColors.ink)),
      ),
    );
  }
}

class BigSecondaryButton extends StatelessWidget {
  const BigSecondaryButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: AppColors.cream.withOpacity(0.25)),
          shape: const RoundedRectangleBorder(),
        ),
        child: Text(label, style: AppTextStyles.body(color: AppColors.cream.withOpacity(0.85))),
      ),
    );
  }
}

/// Screens 42, 44 and 61: a big tinted circle, a serif headline, a
/// sentence, a tinted note, then a primary and a secondary button.
class ResultScreenBody extends StatelessWidget {
  const ResultScreenBody({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.note,
    this.middle,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  final Widget icon;
  final String title;
  final String body;
  final String? note;
  final Widget? middle;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String secondaryLabel;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.pageMargin),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: AppDimens.space6),
              Container(
                width: 136,
                height: 136,
                decoration: BoxDecoration(
                  color: kTintFill,
                  shape: BoxShape.circle,
                  border: Border.all(color: kTintBorder),
                ),
                alignment: Alignment.center,
                child: icon,
              ),
              const SizedBox(height: AppDimens.space6),
              Text(title, style: AppTextStyles.displayLarge(), textAlign: TextAlign.center),
              const SizedBox(height: AppDimens.space3),
              Text(
                body,
                style: AppTextStyles.body(color: AppColors.muted).copyWith(height: 1.55),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimens.space6),
              if (middle != null) ...[middle!, const SizedBox(height: AppDimens.space4)],
              if (note != null) ...[TintNote(note!), const SizedBox(height: AppDimens.space6)],
              BigPrimaryButton(label: primaryLabel, onPressed: onPrimary),
              const SizedBox(height: AppDimens.space3),
              BigSecondaryButton(label: secondaryLabel, onPressed: onSecondary),
              const SizedBox(height: AppDimens.space6),
            ],
          ),
        ),
      ),
    );
  }
}

/// Square chip used for categories and filters (Courtship, All…).
class SquareChip extends StatelessWidget {
  const SquareChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? AppColors.lime : kFieldFill,
          border: Border.all(color: selected ? AppColors.lime : AppColors.cream.withOpacity(0.15)),
        ),
        child: Text(label, style: AppTextStyles.body(color: selected ? AppColors.ink : AppColors.cream.withOpacity(0.85))),
      ),
    );
  }
}
