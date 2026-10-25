import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../repositories/settings_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Edit profile — backed by `GET/POST /settings/profile` (v3.3 mobile API
/// guide §9). GET returns `{ profile, completion: { percent, missing },
/// genotype_options }`; POST takes **only the fields that changed** and
/// returns the updated profile. Any field outside the guide's allowed
/// list comes back as `400 Invalid fields`, so only those are offered
/// here.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

enum _Kind { text, number, multiline, list }

class _FieldDef {
  const _FieldDef(this.key, this.label, {this.kind = _Kind.text, this.hint});
  final String key;
  final String label;
  final _Kind kind;
  final String? hint;
}

class _Section {
  const _Section(this.title, this.fields);
  final String title;
  final List<_FieldDef> fields;
}

const _sections = <_Section>[
  _Section('About you', [
    _FieldDef('full_name', 'Full name'),
    _FieldDef('headline', 'Headline', kind: _Kind.multiline, hint: 'e.g. Worship leader and product designer'),
    _FieldDef('quote', 'Favourite quote', kind: _Kind.multiline),
    _FieldDef('age', 'Age', kind: _Kind.number),
    _FieldDef('location', 'Location', hint: 'City, Country'),
    _FieldDef('profession', 'Profession'),
    _FieldDef('education', 'Education'),
  ]),
  _Section('Faith', [
    _FieldDef('denomination', 'Denomination'),
    _FieldDef('faith_level', 'Faith level'),
    _FieldDef('church_role', 'Church role'),
    _FieldDef('core_values', 'Core values', kind: _Kind.list, hint: 'Separate with commas'),
    _FieldDef('practices', 'Spiritual practices', kind: _Kind.list, hint: 'Separate with commas'),
  ]),
  _Section('Looking for', [
    _FieldDef('goal', 'What you are praying for'),
    _FieldDef('timeline', 'Timeline'),
    _FieldDef('approach', 'Approach'),
    _FieldDef('marital_status', 'Marital status'),
    _FieldDef('love_language', 'Love language'),
    _FieldDef('accountability', 'Accountability'),
  ]),
  _Section('Lifestyle', [
    _FieldDef('interests', 'Interests', kind: _Kind.list, hint: 'Separate with commas'),
    _FieldDef('traits', 'Traits', kind: _Kind.list, hint: 'Separate with commas'),
    _FieldDef('lifestyle', 'Lifestyle', kind: _Kind.list, hint: 'Separate with commas'),
  ]),
  _Section('Contact', [
    _FieldDef('instagram', 'Instagram'),
    _FieldDef('contact_email', 'Contact email'),
    _FieldDef('phone', 'Phone'),
    _FieldDef('whatsapp', 'WhatsApp'),
  ]),
];

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _repository = SettingsRepository();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String> _original = {};

  String? _gender;
  String? _originalGender;
  String? _genotype;
  String? _originalGenotype;
  List<String> _genotypeOptions = const ['AA', 'AS', 'SS', 'AC'];
  int _percent = 0;
  List<String> _missing = const [];

  bool _loading = true;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    for (final section in _sections) {
      for (final f in section.fields) {
        _controllers[f.key] = TextEditingController()..addListener(_onChanged);
      }
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  static String _asText(dynamic v) {
    if (v == null) return '';
    if (v is List) return v.map((e) => e.toString()).join(', ');
    return v.toString();
  }

  void _apply(Map<String, dynamic> profile) {
    _original.clear();
    for (final section in _sections) {
      for (final f in section.fields) {
        final text = _asText(profile[f.key]);
        _original[f.key] = text;
        final c = _controllers[f.key]!;
        c.removeListener(_onChanged);
        c.text = text;
        c.addListener(_onChanged);
      }
    }
    _gender = profile['gender']?.toString();
    _originalGender = _gender;
    _genotype = profile['genotype']?.toString();
    _originalGenotype = _genotype;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await _repository.getSection('profile').timeout(const Duration(seconds: 20));
      final profile = result['profile'] is Map ? Map<String, dynamic>.from(result['profile'] as Map) : <String, dynamic>{};
      final completion = result['completion'] is Map ? Map<String, dynamic>.from(result['completion'] as Map) : <String, dynamic>{};
      final options = result['genotype_options'];
      if (mounted) {
        setState(() {
          _apply(profile);
          _percent = (completion['percent'] is num) ? (completion['percent'] as num).toInt() : 0;
          _missing = completion['missing'] is List ? (completion['missing'] as List).map((e) => e.toString()).toList() : const [];
          if (options is List && options.isNotEmpty) _genotypeOptions = options.map((e) => e.toString()).toList();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _failed = true);
        BackendError.showSnackBar(context, error);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Only the fields the member actually changed, converted to the types
  /// the API expects (`age` as an int, list fields as arrays).
  Map<String, dynamic> _changes() {
    final changes = <String, dynamic>{};
    for (final section in _sections) {
      for (final f in section.fields) {
        final now = _controllers[f.key]!.text.trim();
        if (now == (_original[f.key] ?? '').trim()) continue;
        switch (f.kind) {
          case _Kind.number:
            final n = int.tryParse(now);
            if (n != null) changes[f.key] = n;
          case _Kind.list:
            changes[f.key] = now.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          case _Kind.text:
          case _Kind.multiline:
            changes[f.key] = now;
        }
      }
    }
    if (_gender != _originalGender && _gender != null) changes['gender'] = _gender;
    if (_genotype != _originalGenotype && _genotype != null) changes['genotype'] = _genotype;
    return changes;
  }

  Future<void> _save() async {
    final changes = _changes();
    if (changes.isEmpty) return;
    setState(() => _saving = true);
    try {
      final result = await _repository.postSection('profile', changes);
      if (!mounted) return;
      // The POST returns the updated profile; re-seed from it so the
      // "unsaved changes" state resets.
      final updated = result['profile'] is Map ? Map<String, dynamic>.from(result['profile'] as Map) : null;
      setState(() {
        if (updated != null) _apply(updated);
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated.')));
      _load(); // refresh the completion meter
    } catch (error) {
      if (mounted) BackendError.showSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (_changes().isEmpty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ink,
        title: Text('Discard changes?', style: AppTextStyles.bodyBold()),
        content: Text('You have unsaved edits to your profile.', style: AppTextStyles.secondary()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Discard', style: AppTextStyles.bodyBold(color: AppColors.alert))),
        ],
      ),
    );
    return leave == true;
  }

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: AppTextStyles.secondary(),
        hintStyle: AppTextStyles.secondary(color: AppColors.muted.withOpacity(0.6)),
        filled: true,
        fillColor: AppColors.cardFillDark,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          borderSide: BorderSide(color: AppColors.cardBorderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          borderSide: const BorderSide(color: AppColors.lime),
        ),
      );

  Widget _dropdown(String label, String? value, List<String> options, ValueChanged<String?> onChanged) {
    final items = {...options, if (value != null && value.isNotEmpty) value}.toList();
    return DropdownButtonFormField<String>(
      value: (value != null && value.isNotEmpty) ? value : null,
      dropdownColor: AppColors.ink,
      style: AppTextStyles.body(),
      iconEnabledColor: AppColors.muted,
      decoration: _decoration(label),
      items: [for (final o in items) DropdownMenuItem(value: o, child: Text(o))],
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _changes().isNotEmpty;
    return PopScope(
      canPop: !dirty,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        final leave = await _confirmDiscard();
        if (leave && context.mounted) context.pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AppDimens.space2, AppDimens.space3, AppDimens.pageMargin, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () async {
                        if (await _confirmDiscard() && context.mounted) context.pop();
                      },
                      icon: const Icon(Icons.chevron_left, color: AppColors.cream),
                    ),
                    Text('Edit profile', style: AppTextStyles.heading()),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.lime))
                    : _failed
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text("Couldn't load your profile.", style: AppTextStyles.body()),
                                const SizedBox(height: AppDimens.space3),
                                TextButton(onPressed: _load, child: Text('Try again', style: AppTextStyles.bodyBold(color: AppColors.lime))),
                              ],
                            ),
                          )
                        : ListView(
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space6),
                            children: [
                              _CompletionCard(percent: _percent, missing: _missing),
                              for (final section in _sections) ...[
                                const SizedBox(height: AppDimens.space5),
                                Text(section.title.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
                                const SizedBox(height: AppDimens.space3),
                                for (final f in section.fields) ...[
                                  if (f.key == 'age') ...[
                                    TextField(
                                      controller: _controllers[f.key],
                                      keyboardType: TextInputType.number,
                                      style: AppTextStyles.body(),
                                      decoration: _decoration(f.label),
                                    ),
                                    const SizedBox(height: AppDimens.space3),
                                    _dropdown('Gender', _gender, const ['Male', 'Female'], (v) => setState(() => _gender = v)),
                                    const SizedBox(height: AppDimens.space3),
                                    _dropdown('Genotype', _genotype, _genotypeOptions, (v) => setState(() => _genotype = v)),
                                  ] else
                                    TextField(
                                      controller: _controllers[f.key],
                                      keyboardType: f.kind == _Kind.multiline ? TextInputType.multiline : TextInputType.text,
                                      maxLines: f.kind == _Kind.multiline ? 3 : 1,
                                      minLines: 1,
                                      textCapitalization: f.key == 'contact_email' ? TextCapitalization.none : TextCapitalization.sentences,
                                      style: AppTextStyles.body(),
                                      decoration: _decoration(f.label, hint: f.hint),
                                    ),
                                  const SizedBox(height: AppDimens.space3),
                                ],
                              ],
                            ],
                          ),
              ),
              if (!_loading && !_failed)
                Container(
                  padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space3),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cardBorderDark))),
                  child: PrimaryButton(label: _saving ? 'Saving...' : 'Save changes', onPressed: (!dirty || _saving) ? null : _save),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompletionCard extends StatelessWidget {
  const _CompletionCard({required this.percent, required this.missing});
  final int percent;
  final List<String> missing;

  @override
  Widget build(BuildContext context) {
    final p = percent.clamp(0, 100);
    return Container(
      padding: const EdgeInsets.all(AppDimens.space4),
      decoration: BoxDecoration(
        color: AppColors.cardFillActive,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: AppColors.lime.withOpacity(0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('PROFILE COMPLETE', style: AppTextStyles.label(color: AppColors.lime)),
              const Spacer(),
              Text('$p%', style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ],
          ),
          const SizedBox(height: AppDimens.space2),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: p / 100,
              minHeight: 4,
              backgroundColor: AppColors.cream.withOpacity(0.12),
              valueColor: const AlwaysStoppedAnimation(AppColors.lime),
            ),
          ),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: AppDimens.space2),
            Text(
              'Still to add: ${missing.take(4).map((m) => m.replaceAll('_', ' ')).join(', ')}',
              style: AppTextStyles.secondary().copyWith(fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}