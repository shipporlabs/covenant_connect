import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

/// Caps label above a boxed field, as on the account screens (10–12).
/// Password fields ([obscureText]) get a lime "Show"/"Hide" toggle.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.obscureText = false,
    this.keyboardType,
    this.hint,
    this.onChanged,
    this.errorText,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController? controller;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden = widget.obscureText;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = AppDimens.borderWidth]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          borderSide: BorderSide(color: color, width: width),
        );
    final isEmail = widget.keyboardType == TextInputType.emailAddress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
        const SizedBox(height: AppDimens.space2),
        TextField(
          controller: widget.controller,
          obscureText: _hidden,
          keyboardType: widget.keyboardType,
          autocorrect: !widget.obscureText && !isEmail,
          enableSuggestions: !widget.obscureText,
          textCapitalization: TextCapitalization.none,
          autofillHints: widget.autofillHints,
          textInputAction: widget.textInputAction,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          style: AppTextStyles.body().copyWith(fontSize: 15),
          cursorColor: AppColors.lime,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 15),
            errorText: widget.errorText,
            filled: true,
            fillColor: AppColors.cardFillDark,
            contentPadding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space4),
            suffixIcon: widget.obscureText
                ? TextButton(
                    onPressed: () => setState(() => _hidden = !_hidden),
                    child: Text(_hidden ? 'Show' : 'Hide', style: AppTextStyles.body(color: AppColors.lime).copyWith(fontSize: 14)),
                  )
                : null,
            border: border(AppColors.cardBorderDark),
            enabledBorder: border(AppColors.cardBorderDark),
            focusedBorder: border(AppColors.lime, 1.4),
            errorBorder: border(AppColors.alert),
            focusedErrorBorder: border(AppColors.alert, 1.4),
          ),
        ),
      ],
    );
  }
}
