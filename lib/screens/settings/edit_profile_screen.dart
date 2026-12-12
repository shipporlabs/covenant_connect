import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/profile_options.dart';
import '../../repositories/settings_repository.dart';
import '../../services/backend_error.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_button.dart';

/// Edit profile — design pack screens 76–79, backed by
/// `GET/POST /settings/profile` (v3.3 guide §9). GET returns
/// `{ profile, completion: { percent, missing }, genotype_options }`;
/// POST takes **only the fields that changed** and returns the updated
/// profile. Fields outside the guide's allowed list come back as
/// `400 Invalid fields`, so only those are offered here.
///
/// - 76 About you: name, headline (120), age, gender, genotype ("Only
///   shared with your matches"), location, profession, education.
/// - 77 Faith and Relationship, plus "Your quote" (500).
/// - 78 Core values (pick up to 5), interests and lifestyle as chips,
///   and contact details (WhatsApp "Shared only when you both agree").
/// - 79 Validation: "N fields need attention" banner, inline errors
///   (18+, valid email), and the "Not editable here" rows linking to
///   Plan & billing, ID verification and Photos & intro video.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

/// Free-text fields and their limits.
const _textFields = <String, int?>{
  'full_name': 80,
  'headline': 120,
  'location': 80,
  'profession': 80,
  'education': 120,
  'church_role': 80,
  'practices': null,
  'approach': 120,
  'accountability': 120,
  'quote': 500,
  'traits': null,
  'whatsapp': 30,
  'phone': 30,
  'instagram': 60,
  'contact_email': 120,
};

/// Comma-separated list fields kept as text (no fixed option list yet).
const _textListFields = {'practices', 'traits'};

/// Single-choice fields shown as dropdowns.
const _choiceFields = ['age', 'gender', 'genotype', 'denomination', 'faith_level', 'goal', 'timeline', 'love_language', 'marital_status'];

/// Multi-choice chip groups.
const _chipFields = ['core_values', 'interests', 'lifestyle'];

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _repository = SettingsRepository();
  final _scroll = ScrollController();
  final Map<String, TextEditingController> _text = {};
  final Map<String, String?> _choice = {};
  final Map<String, List<String>> _chips = {};

  Map<String, dynamic> _original = const {};
  List<String> _genotypeOptions = const ['AA', 'AS', 'SS', 'AC'];
  int _percent = 0;
  List<String> _missing = const [];
  String? _tier;
  bool _verified = false;

  Map<String, String> _errors = const {};
  bool _loading = true;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    for (final key in _textFields.keys) {
      _text[key] = TextEditingController()..addListener(_onChanged);
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {
      // Clear a field's error as soon as the member edits it.
      if (_errors.isNotEmpty) _errors = _validate(onlyExisting: true);
    });
  }

  // --- value helpers -------------------------------------------------

  static String _asText(dynamic v) {
    if (v == null) return '';
    if (v is List) return v.map((e) => e.toString()).join(', ');
    return v.toString();
  }

  static List<String> _asList(dynamic v) {
    if (v is List) return v.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
    if (v is String && v.trim().isNotEmpty) return v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    return [];
  }

  void _apply(Map<String, dynamic> profile) {
    _original = Map<String, dynamic>.from(profile);
    for (final key in _textFields.keys) {
      final c = _text[key]!;
      c.removeListener(_onChanged);
      c.text = _asText(profile[key]);
      c.addListener(_onChanged);
    }
    for (final key in _choiceFields) {
      final v = profile[key];
      _choice[key] = (v == null || v.toString().trim().isEmpty) ? null : v.toString();
    }
    for (final key in _chipFields) {
      _chips[key] = _asList(profile[key]);
    }
    _tier = profile['membership_tier']?.toString() ?? _tier;
    if (profile['is_verified'] is bool) _verified = profile['is_verified'] as bool;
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
          _errors = const {};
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

  // --- changes & validation -----------------------------------------

  /// Only the fields the member changed, typed the way the API expects
  /// (`age` as an int, list fields as arrays).
  Map<String, dynamic> _changes() {
    final changes = <String, dynamic>{};
    for (final key in _textFields.keys) {
      final now = _text[key]!.text.trim();
      if (now == _asText(_original[key]).trim()) continue;
      changes[key] = _textListFields.contains(key)
          ? now.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
          : now;
    }
    for (final key in _choiceFields) {
      final now = _choice[key];
      final was = _original[key]?.toString();
      if ((now ?? '') == (was ?? '')) continue;
      if (now == null) continue;
      changes[key] = key == 'age' ? int.tryParse(now) ?? now : now;
    }
    for (final key in _chipFields) {
      final now = _chips[key] ?? const [];
      final was = _asList(_original[key]);
      if (now.length == was.length && now.every(was.contains)) continue;
      changes[key] = now;
    }
    return changes;
  }

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  /// Field key → message. With [onlyExisting], only re-checks fields that
  /// already had an error, so errors clear as the member fixes them but
  /// new ones don't pop up mid-typing.
  Map<String, String> _validate({bool onlyExisting = false}) {
    final errors = <String, String>{};
    bool check(String key) => !onlyExisting || _errors.containsKey(key);

    if (check('full_name') && _text['full_name']!.text.trim().isEmpty) {
      errors['full_name'] = 'Enter your name.';
    }
    final age = int.tryParse(_choice['age'] ?? '');
    if (check('age') && age != null && age < 18) {
      errors['age'] = 'You must be 18 or older.';
    }
    final email = _text['contact_email']!.text.trim();
    if (check('contact_email') && email.isNotEmpty && !_emailPattern.hasMatch(email)) {
      errors['contact_email'] = 'Enter a valid email address.';
    }
    if (check('core_values') && (_chips['core_values']?.length ?? 0) > ProfileOptions.maxCoreValues) {
      errors['core_values'] = 'Pick up to ${ProfileOptions.maxCoreValues}.';
    }
    return errors;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final errors = _validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      return;
    }
    final changes = _changes();
    if (changes.isEmpty) return;
    setState(() => _saving = true);
    try {
      final result = await _repository.postSection('profile', changes);
      if (!mounted) return;
      final updated = result['profile'] is Map ? Map<String, dynamic>.from(result['profile'] as Map) : null;
      setState(() {
        if (updated != null) {
          _apply(updated);
        } else {
          _apply({..._original, ...changes});
        }
        _errors = const {};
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

  // --- building blocks ----------------------------------------------

  InputDecoration _decoration({String? hint, String? error}) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppDimens.radiusCard),
          borderSide: BorderSide(color: c),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: AppTextStyles.body(color: AppColors.muted.withOpacity(0.6)).copyWith(fontSize: 14),
      filled: true,
      fillColor: const Color(0xFF111111),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: 15),
      counterText: '',
      errorText: error,
      errorStyle: AppTextStyles.body(color: AppColors.alert).copyWith(fontSize: 12.5),
      enabledBorder: border(AppColors.cardBorderDark),
      focusedBorder: border(AppColors.lime),
      errorBorder: border(AppColors.alert),
      focusedErrorBorder: border(AppColors.alert),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: AppDimens.space4, bottom: AppDimens.space2),
        child: Text(text, style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 12.5)),
      );

  Widget _helper(String text) => Padding(
        padding: const EdgeInsets.only(top: AppDimens.space1),
        child: Text(text, style: AppTextStyles.secondary().copyWith(fontSize: 11)),
      );

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: AppDimens.space8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted).copyWith(fontSize: 11)),
            const SizedBox(height: AppDimens.space2),
            Divider(color: AppColors.cardBorderDark, height: 1),
          ],
        ),
      );

  Widget _textField(
    String key,
    String label, {
    String? hint,
    String? helper,
    bool multiline = false,
    bool showCounter = false,
    TextInputType? keyboard,
  }) {
    final max = _textFields[key];
    final controller = _text[key]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        TextField(
          controller: controller,
          maxLength: max,
          maxLines: multiline ? 5 : 1,
          minLines: multiline ? 3 : 1,
          keyboardType: keyboard ?? (multiline ? TextInputType.multiline : TextInputType.text),
          textCapitalization: (key == 'contact_email' || key == 'instagram') ? TextCapitalization.none : TextCapitalization.sentences,
          autocorrect: key != 'contact_email' && key != 'instagram',
          style: AppTextStyles.body().copyWith(fontSize: 14),
          decoration: _decoration(hint: hint, error: _errors[key]),
        ),
        if (showCounter && max != null)
          Align(
            alignment: multiline ? Alignment.centerRight : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: AppDimens.space1),
              child: Text('${controller.text.length} / $max', style: AppTextStyles.secondary().copyWith(fontSize: 11)),
            ),
          ),
        if (helper != null) _helper(helper),
      ],
    );
  }

  Widget _dropdown(String key, String label, List<String> options, {String? helper}) {
    final value = _choice[key];
    final items = ProfileOptions.withCurrent(options, [if (value != null) value]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.ink,
          style: AppTextStyles.body().copyWith(fontSize: 14),
          icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.muted),
          decoration: _decoration(hint: 'Select', error: _errors[key]),
          items: [for (final o in items) DropdownMenuItem(value: o, child: Text(o))],
          onChanged: (v) => setState(() {
            _choice[key] = v;
            if (_errors.isNotEmpty) _errors = _validate(onlyExisting: true);
          }),
        ),
        if (helper != null) _helper(helper),
      ],
    );
  }

  Widget _chipGroup(String key, List<String> options, {int? max}) {
    final selected = _chips[key] ?? <String>[];
    final all = ProfileOptions.withCurrent(options, selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (max != null) _label('Pick up to $max') else const SizedBox(height: AppDimens.space4),
        Wrap(
          spacing: AppDimens.space2,
          runSpacing: AppDimens.space2,
          children: [
            for (final o in all)
              Builder(builder: (context) {
                final on = selected.any((s) => s.toLowerCase() == o.toLowerCase());
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      final list = [...selected];
                      if (on) {
                        list.removeWhere((s) => s.toLowerCase() == o.toLowerCase());
                      } else {
                        if (max != null && list.length >= max) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(content: Text('You can pick up to $max.')));
                          return;
                        }
                        list.add(o);
                      }
                      _chips[key] = list;
                      if (_errors.isNotEmpty) _errors = _validate(onlyExisting: true);
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space2 + 1),
                    decoration: BoxDecoration(
                      color: on ? const Color(0xFF1E2208) : Colors.transparent,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: on ? AppColors.lime : AppColors.cardBorderDark, width: on ? 1.5 : 1),
                    ),
                    child: Text(o, style: AppTextStyles.body(color: on ? AppColors.lime : AppColors.cream.withOpacity(0.75)).copyWith(fontSize: 13.5)),
                  ),
                );
              }),
          ],
        ),
        if (_errors[key] != null) ...[
          const SizedBox(height: AppDimens.space1),
          Text(_errors[key]!, style: AppTextStyles.body(color: AppColors.alert).copyWith(fontSize: 12.5)),
        ],
      ],
    );
  }

  Widget _linkRow(String label, String value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppDimens.space4),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cardBorderDark))),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppTextStyles.body().copyWith(fontSize: 14))),
            Text(value, style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 12.5)),
            const SizedBox(width: AppDimens.space2),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dirty = !_loading && _changes().isNotEmpty;
    final ages = [for (var a = 18; a <= 80; a++) '$a'];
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
              SizedBox(
                width: double.infinity,
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: AppDimens.space1,
                      child: IconButton(
                        onPressed: () async {
                          if (await _confirmDiscard() && context.mounted) context.pop();
                        },
                        icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 28),
                      ),
                    ),
                    Text('EDIT PROFILE', style: AppTextStyles.heading().copyWith(letterSpacing: 0.4)),
                    Positioned(
                      right: AppDimens.space2,
                      child: TextButton(
                        onPressed: (!dirty || _saving) ? null : _save,
                        child: Text(
                          _saving ? 'Saving' : 'Save',
                          style: AppTextStyles.heading(color: (!dirty || _saving) ? AppColors.muted : AppColors.lime),
                        ),
                      ),
                    ),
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
                            controller: _scroll,
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space8),
                            children: [
                              if (_errors.isNotEmpty) _ErrorBanner(count: _errors.length),
                              _Completion(percent: _percent, missing: _missing),

                              // 76 — About you
                              _section('About you'),
                              _textField('full_name', 'Full name'),
                              _textField('headline', 'Headline', hint: 'e.g. Joyful, steady, rooted in Christ', showCounter: true),
                              _dropdown('age', 'Age', ages),
                              _dropdown('gender', 'Gender', ProfileOptions.genders),
                              _dropdown('genotype', 'Genotype', _genotypeOptions, helper: 'Only shared with your matches'),
                              _textField('location', 'Location', hint: 'e.g. Lekki, Lagos'),
                              _textField('profession', 'Profession'),
                              _textField('education', 'Education'),

                              // 77 — Faith & Relationship
                              _section('Faith'),
                              _dropdown('denomination', 'Denomination', ProfileOptions.denominations),
                              _dropdown('faith_level', 'Faith commitment', ProfileOptions.faithLevels),
                              _textField('church_role', 'Church role', hint: 'e.g. Choir member'),
                              _textField('practices', 'Spiritual practices', hint: 'Separate with commas'),
                              _section('Relationship'),
                              _dropdown('goal', 'Relationship goal', ProfileOptions.goals),
                              _dropdown('timeline', 'Timeline', ProfileOptions.timelines),
                              _dropdown('love_language', 'Love language', ProfileOptions.loveLanguages),
                              _dropdown('marital_status', 'Marital status', ProfileOptions.maritalStatuses),
                              _textField('approach', 'Approach', hint: 'How you would like to get to know someone'),
                              _textField('accountability', 'Accountability', hint: 'e.g. My pastor and small group'),
                              _textField('quote', 'Your quote', multiline: true, showCounter: true),

                              // 78 — Values, interests, lifestyle, contact
                              _section('Core values'),
                              _chipGroup('core_values', ProfileOptions.coreValues, max: ProfileOptions.maxCoreValues),
                              _section('Interests'),
                              _chipGroup('interests', ProfileOptions.interests),
                              _section('Lifestyle'),
                              _chipGroup('lifestyle', ProfileOptions.lifestyle),
                              _textField('traits', 'Traits', hint: 'Separate with commas'),
                              _section('Contact details'),
                              _textField('whatsapp', 'WhatsApp', keyboard: TextInputType.phone, helper: 'Shared only when you both agree'),
                              _textField('phone', 'Phone', keyboard: TextInputType.phone, helper: 'Visible to Gold members and above'),
                              _textField('instagram', 'Instagram', hint: '@handle', helper: 'Visible to Silver members and above, or once connected'),
                              _textField('contact_email', 'Contact email', keyboard: TextInputType.emailAddress),

                              // 79 — Not editable here
                              _section('Not editable here'),
                              _linkRow('Plan', '${tierDisplayName(_tier)} · Plan & billing', () => context.push('/profile/membership')),
                              _linkRow(
                                'Verification',
                                _verified ? 'Verified' : 'ID verification',
                                () => context.push('/profile/verification'),
                              ),
                              _linkRow('Main photo', 'Photos & intro video', () => context.push('/profile/settings/photos')),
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

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimens.space4),
      padding: const EdgeInsets.symmetric(horizontal: AppDimens.space4, vertical: AppDimens.space4),
      decoration: BoxDecoration(
        color: AppColors.alert.withOpacity(0.10),
        border: Border.all(color: AppColors.alert.withOpacity(0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.alert),
          const SizedBox(width: AppDimens.space3),
          Text(
            '$count field${count == 1 ? '' : 's'} need${count == 1 ? 's' : ''} attention',
            style: AppTextStyles.bodyBold(color: AppColors.alert).copyWith(fontSize: 14.5),
          ),
        ],
      ),
    );
  }
}

class _Completion extends StatelessWidget {
  const _Completion({required this.percent, required this.missing});
  final int percent;
  final List<String> missing;

  @override
  Widget build(BuildContext context) {
    final p = percent.clamp(0, 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Profile $p% complete', style: AppTextStyles.body(color: AppColors.muted).copyWith(fontSize: 13)),
        const SizedBox(height: AppDimens.space2),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: p / 100,
            minHeight: 5,
            backgroundColor: AppColors.cream.withOpacity(0.12),
            valueColor: const AlwaysStoppedAnimation(AppColors.lime),
          ),
        ),
        if (missing.isNotEmpty) ...[
          const SizedBox(height: AppDimens.space2),
          Text(
            'Still to add: ${missing.take(4).map((m) => m.replaceAll('_', ' ')).join(', ')}',
            style: AppTextStyles.secondary().copyWith(fontSize: 11),
          ),
        ],
      ],
    );
  }
}
