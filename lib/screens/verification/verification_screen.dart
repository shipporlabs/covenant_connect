import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/verification.dart';
import '../../repositories/verification_repository.dart';
import '../../services/secure_screen.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/screen_kit.dart';

/// ID verification — mobile API v4.4, screens 110–127.
///
/// One screen with three views: the status page (built from `phase`),
/// the five-step form, and the "Submitted for review" confirmation.
/// Screenshots are blocked while it is open (§9) and nothing — files,
/// previews, links — is kept on the device.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

const _amber = Color(0xFFE8A13A);
const _amberFill = Color(0xFF2B2111);
const _redFill = Color(0xFF2A1314);
const _stepTitles = ['Identity document', 'Selfie with your document', 'Where you live', 'Your safety contact', 'Check and submit'];
const _stepLabels = ['Identity document', 'Selfie', 'Address', 'Next of kin', 'Review and submit'];

int _stepForField(String field) {
  if (field.startsWith('document')) return 1;
  if (field.startsWith('selfie')) return 2;
  if (field.startsWith('kin')) return 4;
  if (const ['address_line', 'city', 'state', 'country', 'years_at_address'].contains(field)) return 3;
  return 5;
}

int _stepForKey(String key) => switch (key) {
      'document' => 1,
      'selfie' => 2,
      'address' => 3,
      'kin' => 4,
      _ => 5,
    };

class _UploadError {
  const _UploadError(this.kind, this.title, this.body);
  final String kind;
  final String title;
  final String body;
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _repo = VerificationRepository();

  VerificationScreenData? _data;
  String? _loadError;

  /// null = status page; 1–5 = that step of the form.
  int? _step;
  bool _submittedView = false;
  bool _saving = false;
  String? _uploadingKind;
  double _progress = 0;
  _UploadError? _uploadError;
  final Map<String, String> _fieldErrors = {};
  bool _consent = false;

  final _docNumber = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _country = TextEditingController();
  final _kinName = TextEditingController();
  final _kinPhone = TextEditingController();
  final _kinEmail = TextEditingController();
  String? _docType;
  DateTime? _expiry;
  String? _years;
  String? _relationship;

  Verification? get _v => _data?.verification;

  @override
  void initState() {
    super.initState();
    SecureScreen.enable();
    _load();
  }

  @override
  void dispose() {
    SecureScreen.disable();
    for (final c in [_docNumber, _address, _city, _state, _country, _kinName, _kinPhone, _kinEmail]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- data

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final data = await _repo.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _fill(data.verification);
      });
    } on VerificationException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  /// Copies saved values into the form. After a save only the keys that
  /// were sent are refreshed, so unsaved edits on other steps survive.
  void _fill(Verification v, {Set<String>? only}) {
    bool want(String k) => only == null || only.contains(k);
    if (want('document_type')) _docType = v.value('document_type');
    if (want('document_number')) _docNumber.text = v.value('document_number') ?? '';
    if (want('document_expiry')) _expiry = DateTime.tryParse(v.value('document_expiry') ?? '');
    if (want('address_line')) _address.text = v.value('address_line') ?? '';
    if (want('city')) _city.text = v.value('city') ?? '';
    if (want('state')) _state.text = v.value('state') ?? '';
    if (want('country')) _country.text = v.value('country') ?? '';
    if (want('years_at_address')) _years = v.value('years_at_address');
    if (want('kin_name')) _kinName.text = v.value('kin_name') ?? '';
    if (want('kin_relationship')) _relationship = v.value('kin_relationship');
    if (want('kin_phone')) _kinPhone.text = v.value('kin_phone') ?? '';
    if (want('kin_email')) _kinEmail.text = v.value('kin_email') ?? '';
  }

  String? _iso(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> _stepFields(int step) => switch (step) {
        1 => {'document_type': _docType, 'document_number': _docNumber.text.trim(), 'document_expiry': _iso(_expiry)},
        3 => {
            'address_line': _address.text.trim(),
            'city': _city.text.trim(),
            'state': _state.text.trim(),
            'country': _country.text.trim(),
            'years_at_address': _years,
          },
        4 => {
            'kin_name': _kinName.text.trim(),
            'kin_relationship': _relationship,
            'kin_phone': _kinPhone.text.trim(),
            'kin_email': _kinEmail.text.trim(),
          },
        _ => <String, dynamic>{},
      };

  /// Only the fields that differ from what's saved; empty → null (clears).
  Map<String, dynamic> _changed(int step) {
    final v = _v;
    if (v == null) return {};
    final out = <String, dynamic>{};
    _stepFields(step).forEach((k, value) {
      final now = (value ?? '').toString();
      final saved = v.value(k) ?? '';
      if (now != saved) out[k] = now.isEmpty ? null : now;
    });
    return out;
  }

  /// Format checks the server would refuse anyway — caught here so the
  /// member sees them under the field straight away.
  bool _checkFormat(int step) {
    _fieldErrors.clear();
    if (step == 4) {
      final phone = _kinPhone.text.trim();
      if (phone.isNotEmpty && !RegExp(r'^[0-9 +()\-.]{7,20}$').hasMatch(phone)) {
        _fieldErrors['kin_phone'] = 'Use 7–20 digits, with the country code (for example +234).';
      }
      final email = _kinEmail.text.trim();
      if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        _fieldErrors['kin_email'] = 'Enter a valid email address.';
      }
    }
    setState(() {});
    return _fieldErrors.isEmpty;
  }

  bool _stepReady(int step) {
    final v = _v;
    if (v == null) return false;
    return switch (step) {
      1 => _docType != null && _docNumber.text.trim().isNotEmpty && v.document.uploaded,
      2 => v.selfie.uploaded,
      3 => _address.text.trim().isNotEmpty && _city.text.trim().isNotEmpty && _country.text.trim().isNotEmpty,
      4 => _kinName.text.trim().isNotEmpty && _kinPhone.text.trim().isNotEmpty,
      _ => v.canSubmit && _consent,
    };
  }

  /// Saves the current step. [then] is the step to open afterwards, or
  /// null for the status page ("Save and finish later").
  Future<void> _saveStep(int step, {int? then, bool leave = false}) async {
    if (!_checkFormat(step)) return;
    final fields = _changed(step);
    if (fields.isNotEmpty) {
      setState(() => _saving = true);
      try {
        final res = await _repo.save(fields);
        if (!mounted) return;
        setState(() {
          _data = _data!.merge(res);
          _fill(_data!.verification, only: fields.keys.toSet());
        });
      } on VerificationException catch (e) {
        if (mounted) _handleRefusal(e);
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    if (!mounted) return;
    setState(() {
      _uploadError = null;
      _step = leave ? null : then;
    });
    if (leave) _snack('Your progress is saved.');
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      final res = await _repo.submit();
      if (!mounted) return;
      setState(() {
        _data = _data!.merge(res);
        _step = null;
        _submittedView = true;
        _consent = false;
      });
    } on VerificationException catch (e) {
      if (mounted) _handleRefusal(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _handleRefusal(VerificationException e) {
    switch (e.code) {
      case 'invalid':
        final field = e.field;
        if (field != null) {
          setState(() {
            _fieldErrors[field] = e.message;
            _step = _stepForField(field);
          });
        } else {
          _snack(e.message);
        }
      case 'incomplete':
        if (e.missing.isNotEmpty) {
          final labels = e.missing.map((m) => m.label.toLowerCase()).join(', ');
          setState(() => _step = _stepForKey(e.missing.first.step));
          _snack('Still needed: $labels.');
        } else {
          _snack(e.message);
        }
        _load();
      case 'locked':
        _snack('Your ID is already verified.');
        setState(() => _step = null);
        _load();
      case 'file_missing':
        _snack(e.message);
        _load();
      default:
        _snack(e.message);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ------------------------------------------------------------- uploads

  Future<void> _chooseDocumentSource() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF0E100B),
      shape: const RoundedRectangleBorder(),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space5, AppDimens.pageMargin, AppDimens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add your document', style: AppTextStyles.displaySmall()),
              const SizedBox(height: AppDimens.space2),
              Text(
                'We ask for your camera or files only to add this document. Only you and our review team can open it.',
                style: AppTextStyles.secondary(),
              ),
              const SizedBox(height: AppDimens.space4),
              _SheetOption(icon: Icons.photo_camera_outlined, label: 'Take a photo', onTap: () => Navigator.pop(sheet, 'camera')),
              _SheetOption(icon: Icons.photo_library_outlined, label: 'Choose from photos', onTap: () => Navigator.pop(sheet, 'gallery')),
              _SheetOption(icon: Icons.description_outlined, label: 'Choose a PDF or file', onTap: () => Navigator.pop(sheet, 'file')),
            ],
          ),
        ),
      ),
    );
    if (choice != null) await _pickAndUpload('document', choice);
  }

  Future<void> _pickAndUpload(String kind, String source) async {
    final data = _data;
    if (data == null || _uploadingKind != null) return;
    final allowed = kind == 'selfie' ? data.options.selfieExtensions : data.options.documentExtensions;
    String? tempPath;
    var usedFilePicker = false;
    setState(() => _uploadError = null);
    try {
      Uint8List bytes;
      String name;
      if (source == 'file') {
        usedFilePicker = true;
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: allowed,
          withData: true,
        );
        final file = (result == null || result.files.isEmpty) ? null : result.files.first;
        if (file == null || file.bytes == null) return;
        bytes = file.bytes!;
        name = file.name;
        // Its cache copy is cleared below with clearTemporaryFiles().
      } else {
        final x = await ImagePicker().pickImage(
          source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
          preferredCameraDevice: kind == 'selfie' ? CameraDevice.front : CameraDevice.rear,
          maxWidth: 2000,
          maxHeight: 2000,
          imageQuality: 85,
        );
        if (x == null) return;
        tempPath = x.path;
        bytes = await x.readAsBytes();
        name = x.name.isNotEmpty ? x.name : x.path;
      }
      final dot = name.lastIndexOf('.');
      var ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : 'jpg';
      if (ext == 'jpeg' && !allowed.contains('jpeg')) ext = 'jpg';
      if (!allowed.contains(ext)) {
        setState(() => _uploadError = _UploadError(kind, "That file type isn't accepted", 'Use one of: ${allowed.join(', ')}.'));
        return;
      }
      if (bytes.length > data.options.maxBytes) {
        final mb = (data.options.maxBytes / (1024 * 1024)).round();
        setState(() => _uploadError = _UploadError(kind, 'That file is over ${mb}MB', 'Please upload a smaller copy, or retake the photo.'));
        return;
      }
      setState(() {
        _uploadingKind = kind;
        _progress = 0;
      });
      final res = await _repo.uploadAndAttach(
        kind: kind,
        ext: ext,
        contentType: _contentType(ext),
        bytes: bytes,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() => _data = _data!.merge(res));
    } on PlatformException catch (e) {
      final denied = e.code.contains('access_denied') || e.code.contains('permission');
      if (mounted) {
        setState(() => _uploadError = _UploadError(
              kind,
              denied ? 'Camera or photos access is off' : "Couldn't open that",
              denied ? 'Allow camera access in Settings to take a photo.' : (e.message ?? 'Please try again.'),
            ));
      }
    } on VerificationException catch (e) {
      if (mounted) {
        setState(() => _uploadError = _UploadError(
              kind,
              switch (e.code) {
                'file_too_large' => 'That file is too large',
                'unsupported_type' => "That file type isn't accepted",
                'file_missing' => "We couldn't find that upload",
                _ => "That didn't upload",
              },
              e.message,
            ));
      }
    } catch (e) {
      if (mounted) setState(() => _uploadError = _UploadError(kind, "That didn't upload", 'Please try again.'));
    } finally {
      // §9: no copies of the document or selfie stay on the device.
      if (tempPath != null) {
        try {
          final f = File(tempPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      if (usedFilePicker) {
        try {
          await FilePicker.platform.clearTemporaryFiles();
        } catch (_) {}
      }
      if (mounted) setState(() => _uploadingKind = null);
    }
  }

  String _contentType(String ext) => switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'heic' => 'image/heic',
        'heif' => 'image/heif',
        'pdf' => 'application/pdf',
        _ => 'image/jpeg',
      };

  Future<void> _contactSupport() async {
    final url = _data?.supportUrl ?? 'https://covenantconnect.app/support';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  // ------------------------------------------------------------ navigation

  void _openFromAction() {
    final v = _v!;
    // In review / sent back / not approved: open "Check and submit",
    // where every step has an Edit link. Otherwise open current_step.
    final step = const ['in_review', 'more_info', 'rejected'].contains(v.phase) ? 5 : v.currentStep.clamp(1, 5).toInt();
    setState(() {
      _fieldErrors.clear();
      _uploadError = null;
      _step = step;
    });
  }

  void _back() {
    if (_submittedView) {
      setState(() => _submittedView = false);
    } else if (_step != null) {
      setState(() {
        _fieldErrors.clear();
        _uploadError = null;
        _step = _step! > 1 ? _step! - 1 : null;
      });
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/profile');
    }
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final step = _step;
    return PopScope(
      canPop: step == null && !_submittedView,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.inkDeep,
        body: SafeArea(
          child: Column(
            children: [
              _Header(
                subtitle: step == null || v == null ? null : 'Step $step of ${v.totalSteps} · ${_stepLabels[step - 1]}',
                progress: step,
                total: v?.totalSteps ?? 5,
                onBack: _submittedView ? null : _back,
              ),
              Expanded(
                child: v == null
                    ? _loadingOrError()
                    : _submittedView
                        ? _submittedBody()
                        : step == null
                            ? _statusBody(v)
                            : _stepBody(v, step),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loadingOrError() {
    final err = _loadError;
    if (err == null) return const Center(child: CircularProgressIndicator(color: AppColors.lime));
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(err, style: AppTextStyles.body(color: AppColors.muted), textAlign: TextAlign.center),
            const SizedBox(height: AppDimens.space4),
            BigSecondaryButton(label: 'Tap to retry', onPressed: _load),
          ],
        ),
      ),
    );
  }

  // 120 — Submitted for review.
  Widget _submittedBody() {
    final copy = _data!.copy;
    return ResultScreenBody(
      icon: const Icon(Icons.check_rounded, color: AppColors.lime, size: 72),
      title: 'Submitted for review',
      body: 'Thank you. Your ID check is now with our review team. There is nothing more you need to do.',
      middle: _Bullets(
        title: 'What happens next',
        items: [
          copy.reviewTime ?? 'Our review team checks your document and selfie — usually within two working days',
          "We'll send you a notice and an email with the result",
          copy.retention ?? 'Your images stay private and are deleted 90 days after review',
        ],
      ),
      primaryLabel: 'View status',
      onPrimary: () => setState(() => _submittedView = false),
      secondaryLabel: 'Back to profile',
      onSecondary: () => context.canPop() ? context.pop() : context.go('/profile'),
    );
  }

  // 110, 116, 118, 119, 122–126 — the status page.
  Widget _statusBody(Verification v) {
    final copy = _data!.copy;
    final (Color fill, Color border, IconData icon, Color iconColor) = switch (v.phase) {
      'requested' => (_amberFill, _amber.withOpacity(0.55), Icons.mail_outline, _amber),
      'more_info' => (_amberFill, _amber.withOpacity(0.55), Icons.warning_amber_rounded, _amber),
      'rejected' => (_redFill, AppColors.alert.withOpacity(0.55), Icons.warning_amber_rounded, AppColors.alert),
      'approved' => (kTintFill, kTintBorder, Icons.verified_user_outlined, AppColors.lime),
      'in_review' => (kTintFill, kTintBorder, Icons.schedule, AppColors.lime),
      'in_progress' => (kTintFill, kTintBorder, Icons.check_rounded, AppColors.lime),
      _ => (kFieldFill, AppColors.cream.withOpacity(0.15), Icons.shield_outlined, AppColors.cream),
    };
    final headline = v.headline ??
        switch (v.phase) {
          'approved' => 'Your identity is verified',
          'in_review' => 'Your ID check is in review',
          'more_info' => 'We need a little more',
          'rejected' => 'Not approved yet',
          'requested' => 'Our team has asked you to verify',
          'in_progress' => 'Step ${v.currentStep} of ${v.totalSteps}',
          _ => 'Verify your identity',
        };
    final message = v.message ??
        switch (v.phase) {
          'approved' => 'Your verified badge is live on your profile.',
          'in_review' => copy.reviewTime ?? 'Reviews usually take up to two working days.',
          'in_progress' => 'Your progress is saved. Finish the remaining steps and submit.',
          _ => 'Confirm who you are once to carry the verified badge. It takes a few minutes.',
        };
    final (String? bulletsTitle, List<String> bullets) = switch (v.phase) {
      'in_review' => (
          'While you wait',
          [
            copy.reviewTime ?? 'Reviews usually take up to two working days',
            'You can still correct a detail or replace a photo',
            "We'll notify you as soon as it's checked",
          ]
        ),
      'more_info' => (
          'To fix this',
          ['Open the step the note mentions and replace or correct it', 'Then submit again from Review and submit']
        ),
      'rejected' => (
          'You can try again',
          [
            'Use a clear, valid government-issued ID',
            'Make sure the name matches your profile and the selfie shows the same document',
          ]
        ),
      'approved' => (null, const <String>[]),
      _ => (
          'What we accept',
          [
            "NIN slip, national ID card, driver's licence, international passport or voter's card",
            'Clear photo, all four corners visible, no glare',
            'A selfie holding the same document beside your face',
          ]
        ),
    };
    final steps = v.steps.isNotEmpty
        ? v.steps
        : [
            for (var i = 0; i < 5; i++)
              VerificationStep(
                key: const ['document', 'selfie', 'address', 'kin', 'review'][i],
                number: i + 1,
                label: _stepLabels[i],
                state: i == 0 ? 'current' : 'todo',
                statusLabel: i == 4 ? 'Not submitted' : 'Not started',
              ),
          ];
    final docType = v.value('document_type');
    final masked = v.value('document_number_masked');

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            color: AppColors.lime,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space6),
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  decoration: BoxDecoration(color: fill, border: Border.all(color: border)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: iconColor, size: 32),
                      const SizedBox(width: AppDimens.space4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(headline, style: AppTextStyles.heading()),
                            const SizedBox(height: 4),
                            Text(message, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.75)).copyWith(height: 1.45)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (v.approved) ...[
                  const SizedBox(height: AppDimens.space5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _KeyValue('Verified on', v.decidedAt == null ? '—' : verificationDate(v.decidedAt!))),
                      Expanded(child: _KeyValue('Document', [docType, masked].whereType<String>().join(' · '))),
                    ],
                  ),
                  const SizedBox(height: AppDimens.space3),
                  Divider(height: 1, color: AppColors.cream.withOpacity(0.12)),
                ],
                const SizedBox(height: AppDimens.space4),
                for (final s in steps)
                  _StepRow(
                    step: s,
                    onTap: v.canEdit && s.number >= 1 && s.number <= 5
                        ? () => setState(() {
                              _fieldErrors.clear();
                              _uploadError = null;
                              _step = s.number;
                            })
                        : null,
                  ),
                if (bulletsTitle != null) ...[
                  const SizedBox(height: AppDimens.space6),
                  _Bullets(title: bulletsTitle, items: bullets),
                ],
                if (v.approved) ...[
                  const SizedBox(height: AppDimens.space6),
                  _NoteBox(copy.retention ?? 'Your documents stay private and are deleted 90 days after review. You can ask for your data to be removed at any time.'),
                ],
              ],
            ),
          ),
        ),
        _BottomBar(
          children: [
            if (v.approved)
              BigPrimaryButton(label: 'View my profile', onPressed: () => context.go('/profile'))
            else if (v.canEdit)
              BigPrimaryButton(label: v.actionLabel ?? 'Start verification', onPressed: _openFromAction),
            const SizedBox(height: AppDimens.space3),
            BigSecondaryButton(label: 'Contact support', onPressed: _contactSupport),
          ],
        ),
      ],
    );
  }

  // 111–117, 121, 127 — the form.
  Widget _stepBody(Verification v, int step) {
    final ready = _stepReady(step);
    final busy = _saving || _uploadingKind != null;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space4, AppDimens.pageMargin, AppDimens.space6),
            children: [
              Text(_stepTitles[step - 1], style: AppTextStyles.displayMedium()),
              const SizedBox(height: AppDimens.space4),
              ...switch (step) {
                1 => _documentStep(v),
                2 => _selfieStep(v),
                3 => _addressStep(),
                4 => _kinStep(),
                _ => _reviewStep(v),
              },
            ],
          ),
        ),
        _BottomBar(
          children: [
            if (v.canEdit)
              Center(
                child: TextButton(
                  onPressed: busy ? null : () => _saveStep(step, leave: true),
                  child: Text('Save and finish later', style: AppTextStyles.body(color: AppColors.lime)),
                ),
              ),
            const SizedBox(height: AppDimens.space2),
            Row(
              children: [
                if (step > 1) ...[
                  SizedBox(width: 110, child: BigSecondaryButton(label: 'Back', onPressed: busy ? null : _back)),
                  const SizedBox(width: AppDimens.space3),
                ],
                Expanded(
                  child: BigPrimaryButton(
                    label: step == 5 ? 'Submit for review' : 'Save and continue',
                    busy: _saving,
                    onPressed: !ready || busy
                        ? null
                        : () {
                            if (step == 5) {
                              _submit();
                            } else {
                              _saveStep(step, then: step + 1);
                            }
                          },
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _documentStep(Verification v) {
    final copy = _data!.copy;
    return [
      _PickerField(
        label: 'Document type',
        value: _docType,
        hint: 'Choose a document',
        onTap: v.canEdit
            ? () async {
                final pick = await _pickOption(
                  title: 'Document type',
                  subtitle: 'Choose the document you will photograph.',
                  options: _data!.options.documentTypes,
                  selected: _docType,
                );
                if (pick != null) setState(() => _docType = pick);
              }
            : null,
        error: _fieldErrors['document_type'],
      ),
      const SizedBox(height: AppDimens.space4),
      _Field(
        label: 'Document number',
        controller: _docNumber,
        hint: 'As printed on the document',
        maxLength: 40,
        error: _fieldErrors['document_number'],
        enabled: v.canEdit,
        onChanged: (_) => setState(() => _fieldErrors.remove('document_number')),
      ),
      const SizedBox(height: AppDimens.space4),
      Text('Expiry date (if any)', style: AppTextStyles.bodyBold(color: AppColors.muted)),
      const SizedBox(height: AppDimens.space2),
      Row(
        children: [
          SizedBox(
            width: 200,
            child: _BoxTap(
              text: _expiry == null
                  ? null
                  : '${_expiry!.day.toString().padLeft(2, '0')} / ${_expiry!.month.toString().padLeft(2, '0')} / ${_expiry!.year}',
              hint: 'DD / MM / YYYY',
              error: _fieldErrors['document_expiry'] != null,
              onTap: v.canEdit
                  ? () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _expiry ?? now,
                        firstDate: DateTime(now.year - 30),
                        lastDate: DateTime(now.year + 30),
                      );
                      if (d != null) setState(() => _expiry = d);
                    }
                  : null,
            ),
          ),
          if (_expiry != null && v.canEdit)
            IconButton(
              onPressed: () => setState(() => _expiry = null),
              icon: Icon(Icons.close, color: AppColors.muted.withOpacity(0.8)),
              tooltip: 'Clear',
            ),
        ],
      ),
      if (_fieldErrors['document_expiry'] != null) ...[
        const SizedBox(height: 6),
        Text(_fieldErrors['document_expiry']!, style: AppTextStyles.secondary(color: AppColors.alert)),
      ],
      const SizedBox(height: AppDimens.space4),
      Text('Photo of your document', style: AppTextStyles.bodyBold(color: AppColors.muted)),
      const SizedBox(height: AppDimens.space2),
      _UploadBox(
        file: v.document,
        uploading: _uploadingKind == 'document',
        progress: _progress,
        canEdit: v.canEdit,
        addedLabel: 'Document added',
        emptyIcon: Icons.description_outlined,
        emptyTitle: 'Add a photo of your document',
        emptyHint: copy.documentHint ?? 'All four corners visible, no glare, text readable. JPG, PNG or PDF up to 10MB.',
        buttonLabel: _uploadError?.kind == 'document' ? 'Try again' : 'Take photo or choose file',
        onPick: _chooseDocumentSource,
      ),
      if (_uploadError?.kind == 'document') ...[const SizedBox(height: AppDimens.space4), _ErrorBox(_uploadError!)],
    ];
  }

  List<Widget> _selfieStep(Verification v) {
    final copy = _data!.copy;
    return [
      _UploadBox(
        file: v.selfie,
        uploading: _uploadingKind == 'selfie',
        progress: _progress,
        canEdit: v.canEdit,
        addedLabel: 'Selfie added',
        emptyIcon: Icons.photo_camera_outlined,
        emptyTitle: 'Take a selfie holding your document',
        emptyHint: copy.selfieHint ?? 'Face clearly visible in good light, holding the same document beside your face. Photo up to 10MB.',
        buttonLabel: _uploadError?.kind == 'selfie' ? 'Try again' : 'Open camera',
        onPick: () => _pickAndUpload('selfie', 'camera'),
      ),
      if (_uploadError?.kind == 'selfie') ...[const SizedBox(height: AppDimens.space4), _ErrorBox(_uploadError!)],
      const SizedBox(height: AppDimens.space6),
      if (v.selfie.uploaded)
        const _Bullets(
          title: 'Before you continue',
          items: [
            'Your face and the document are both in the frame',
            'The document is the same one you photographed in step 1',
            'Nothing is cropped or blurred',
          ],
        )
      else
        const _Bullets(
          title: 'For a clear selfie',
          items: [
            'Face fully visible in good light, no hat or sunglasses',
            'Hold the same document beside your face',
            'Keep the document text readable',
          ],
        ),
    ];
  }

  List<Widget> _addressStep() {
    final editable = _v!.canEdit;
    return [
      _Field(label: 'Residential address', controller: _address, maxLength: 200, error: _fieldErrors['address_line'], enabled: editable, onChanged: (_) => setState(() {})),
      const SizedBox(height: AppDimens.space4),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _Field(label: 'City', controller: _city, maxLength: 80, error: _fieldErrors['city'], enabled: editable, onChanged: (_) => setState(() {}))),
          const SizedBox(width: AppDimens.space3),
          Expanded(child: _Field(label: 'State / region', controller: _state, maxLength: 80, error: _fieldErrors['state'], enabled: editable)),
        ],
      ),
      const SizedBox(height: AppDimens.space4),
      _Field(label: 'Country', controller: _country, maxLength: 80, error: _fieldErrors['country'], enabled: editable, onChanged: (_) => setState(() {})),
      const SizedBox(height: AppDimens.space4),
      _PickerField(
        label: 'How long at this address (optional)',
        value: _years,
        hint: 'Choose one',
        error: _fieldErrors['years_at_address'],
        onTap: editable
            ? () async {
                final pick = await _pickOption(
                  title: 'How long at this address',
                  options: _data!.options.yearsAtAddress,
                  selected: _years,
                  clearable: true,
                );
                if (pick != null) setState(() => _years = pick.isEmpty ? null : pick);
              }
            : null,
      ),
      const SizedBox(height: AppDimens.space6),
      const _NoteBox('Your address is used only to confirm your identity. Other members never see it.'),
    ];
  }

  List<Widget> _kinStep() {
    final editable = _v!.canEdit;
    return [
      _Field(label: 'Next of kin full name', controller: _kinName, maxLength: 120, error: _fieldErrors['kin_name'], enabled: editable, capitalization: TextCapitalization.words, onChanged: (_) => setState(() {})),
      const SizedBox(height: AppDimens.space4),
      _PickerField(
        label: 'Relationship (optional)',
        value: _relationship,
        hint: 'Choose one',
        error: _fieldErrors['kin_relationship'],
        onTap: editable
            ? () async {
                final pick = await _pickOption(
                  title: 'Relationship',
                  options: _data!.options.relationships,
                  selected: _relationship,
                  clearable: true,
                );
                if (pick != null) setState(() => _relationship = pick.isEmpty ? null : pick);
              }
            : null,
      ),
      const SizedBox(height: AppDimens.space4),
      _Field(
        label: 'Phone number',
        controller: _kinPhone,
        hint: '+234 801 234 5678',
        maxLength: 20,
        keyboard: TextInputType.phone,
        error: _fieldErrors['kin_phone'],
        enabled: editable,
        onChanged: (_) => setState(() => _fieldErrors.remove('kin_phone')),
      ),
      const SizedBox(height: AppDimens.space4),
      _Field(
        label: 'Email (optional)',
        controller: _kinEmail,
        hint: 'name@example.com',
        keyboard: TextInputType.emailAddress,
        capitalization: TextCapitalization.none,
        error: _fieldErrors['kin_email'],
        enabled: editable,
        onChanged: (_) => setState(() => _fieldErrors.remove('kin_email')),
      ),
      const SizedBox(height: AppDimens.space6),
      _NoteBox(_data!.copy.kinNote ??
          'Your next of kin is a safety contact only. We never show these details to other members and only reach out in a genuine emergency.'),
    ];
  }

  List<Widget> _reviewStep(Verification v) {
    final missing = v.missing;
    bool miss(String field) => missing.any((m) => m.field == field);
    final docType = v.value('document_type');
    final number = v.value('document_number_masked') ?? v.value('document_number');
    final docMissing = docType == null || number == null;
    final docText = docMissing
        ? [if (docType == null) 'Document type missing', if (number == null) 'Document number missing'].join(' · ')
        : '$docType · $number';
    final filesMissing = !v.document.uploaded || !v.selfie.uploaded;
    final filesText = '${v.document.uploaded ? 'Document added' : 'Document missing'} · ${v.selfie.uploaded ? 'Selfie added' : 'Selfie missing'}';
    final addressParts = [v.value('address_line'), v.value('city'), v.value('state'), v.value('country')].whereType<String>();
    final addressMissing = miss('address_line') || miss('city') || miss('country') || addressParts.isEmpty;
    final addressText = addressMissing
        ? (addressParts.isEmpty
            ? 'Address missing'
            : missing.where((m) => m.step == 'address').map((m) => '${m.label} missing').join(' · '))
        : addressParts.join(', ');
    final kinName = v.value('kin_name');
    final kinRel = v.value('kin_relationship');
    final kinPhone = v.value('kin_phone');
    final kinMissing = kinName == null || kinPhone == null;
    final kinText = kinMissing
        ? [if (kinName == null) 'Name missing', if (kinPhone == null) 'Phone number missing'].join(' · ')
        : '$kinName${kinRel == null ? '' : ' ($kinRel)'} · $kinPhone';
    void edit(int s) => setState(() => _step = s);

    return [
      _ReviewRow(label: 'Document', value: docText, warn: docMissing, onEdit: v.canEdit ? () => edit(1) : null),
      _ReviewRow(label: 'Files', value: filesText, warn: filesMissing, onEdit: v.canEdit ? () => edit(v.document.uploaded ? 2 : 1) : null),
      _ReviewRow(label: 'Address', value: addressText, warn: addressMissing, onEdit: v.canEdit ? () => edit(3) : null),
      _ReviewRow(label: 'Next of kin', value: kinText, warn: kinMissing, onEdit: v.canEdit ? () => edit(4) : null),
      const SizedBox(height: AppDimens.space4),
      GestureDetector(
        onTap: () => setState(() => _consent = !_consent),
        child: Container(
          padding: const EdgeInsets.all(AppDimens.space4),
          decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: _consent ? AppColors.lime : Colors.transparent,
                  border: Border.all(color: _consent ? AppColors.lime : AppColors.cream.withOpacity(0.4)),
                ),
                child: _consent ? const Icon(Icons.check, size: 18, color: AppColors.ink) : null,
              ),
              const SizedBox(width: AppDimens.space3),
              Expanded(
                child: Text(
                  _data!.copy.consent ??
                      'I confirm these details are mine and true. I understand Covenant Connect stores my document and selfie privately, that only trained reviewers on the Covenant Connect team can open them, that the images are deleted 90 days after a decision, and that I can ask for my data to be removed at any time.',
                  style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8)).copyWith(height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
      if (missing.isNotEmpty) ...[
        const SizedBox(height: AppDimens.space4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: _amberFill, border: Border.all(color: _amber.withOpacity(0.55))),
          child: Text(
            'Still needed: ${missing.map((m) => m.label.toLowerCase()).join(', ')}.',
            style: AppTextStyles.body(color: _amber),
          ),
        ),
      ],
    ];
  }

  /// Screen 113 — a radio list in a bottom sheet. Returns '' when
  /// [clearable] and the member picks "None".
  Future<String?> _pickOption({
    required String title,
    String? subtitle,
    required List<String> options,
    String? selected,
    bool clearable = false,
  }) {
    var current = selected;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E100B),
      shape: const RoundedRectangleBorder(),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.85),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space3, AppDimens.pageMargin, AppDimens.space4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(width: 44, height: 4, color: AppColors.cream.withOpacity(0.3)),
                  ),
                  const SizedBox(height: AppDimens.space5),
                  Text(title, style: AppTextStyles.displaySmall()),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppDimens.space2),
                    Text(subtitle, style: AppTextStyles.secondary()),
                  ],
                  const SizedBox(height: AppDimens.space4),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final o in options)
                          _RadioRow(label: o, selected: o == current, onTap: () => setSheet(() => current = o)),
                        if (clearable)
                          _RadioRow(label: 'Prefer not to say', selected: current == null, onTap: () => setSheet(() => current = null)),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimens.space4),
                  BigPrimaryButton(
                    label: 'Done',
                    onPressed: current == null && !clearable ? null : () => Navigator.pop(sheet, current ?? ''),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- widgets

class _Header extends StatelessWidget {
  const _Header({this.subtitle, this.progress, required this.total, this.onBack});
  final String? subtitle;
  final int? progress;
  final int total;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimens.space2),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (onBack != null)
                  Positioned(
                    left: AppDimens.space1,
                    child: IconButton(
                      onPressed: onBack,
                      icon: const Icon(Icons.chevron_left, color: AppColors.cream, size: 30),
                    ),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('ID VERIFICATION', style: AppTextStyles.heading().copyWith(letterSpacing: 0.4)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.7))),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (p != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, 0),
              child: Row(
                children: [
                  for (var i = 1; i <= total; i++) ...[
                    if (i > 1) const SizedBox(width: 6),
                    Expanded(
                      child: Container(height: 3, color: i <= p ? AppColors.lime : AppColors.cream.withOpacity(0.18)),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppDimens.pageMargin, AppDimens.space2, AppDimens.pageMargin, AppDimens.space4),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, this.onTap});
  final VerificationStep step;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget mark;
    final Color labelColor;
    switch (step.state) {
      case 'done':
        mark = _Ring(color: AppColors.lime, child: const Icon(Icons.check, size: 18, color: AppColors.lime));
        labelColor = AppColors.lime;
      case 'current':
        mark = _Ring(
          color: AppColors.lime,
          child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle)),
        );
        labelColor = AppColors.lime;
      case 'attention':
        mark = _Ring(color: _amber, child: Text('!', style: AppTextStyles.bodyBold(color: _amber)));
        labelColor = _amber;
      default:
        mark = _Ring(color: AppColors.cream.withOpacity(0.3));
        labelColor = AppColors.muted;
    }
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.08)))),
        child: Row(
          children: [
            mark,
            const SizedBox(width: AppDimens.space4),
            Expanded(child: Text(step.label, style: AppTextStyles.body().copyWith(fontSize: 17))),
            Text(step.statusLabel, style: AppTextStyles.secondary(color: labelColor)),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.color, this.child});
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 1.5)),
        child: child,
      );
}

class _Bullets extends StatelessWidget {
  const _Bullets({required this.title, required this.items});
  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title, divider: true),
        const SizedBox(height: AppDimens.space3),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDimens.space2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: AppTextStyles.secondary()),
                Expanded(child: Text(item, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8)).copyWith(height: 1.45))),
              ],
            ),
          ),
      ],
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(value.isEmpty ? '—' : value, style: AppTextStyles.body()),
        ],
      );
}

class _NoteBox extends StatelessWidget {
  const _NoteBox(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15))),
        child: Text(text, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8)).copyWith(height: 1.5)),
      );
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.error);
  final _UploadError error;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: _redFill, border: Border.all(color: AppColors.alert.withOpacity(0.55))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(error.title, style: AppTextStyles.bodyBold(color: AppColors.alert)),
            const SizedBox(height: 4),
            Text(error.body, style: AppTextStyles.secondary(color: AppColors.cream.withOpacity(0.8))),
          ],
        ),
      );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.maxLength,
    this.keyboard,
    this.capitalization = TextCapitalization.sentences,
    this.error,
    this.enabled = true,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final TextInputType? keyboard;
  final TextCapitalization capitalization;
  final String? error;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: TextField(
            controller: controller,
            enabled: enabled,
            maxLength: maxLength,
            keyboardType: keyboard,
            textCapitalization: capitalization,
            onChanged: onChanged,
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
          Text(error!, style: AppTextStyles.secondary(color: AppColors.alert)),
        ],
      ],
    );
  }
}

class _BoxTap extends StatelessWidget {
  const _BoxTap({this.text, required this.hint, this.onTap, this.error = false, this.trailing});
  final String? text;
  final String hint;
  final VoidCallback? onTap;
  final bool error;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            color: kFieldFill,
            border: Border.all(color: error ? AppColors.alert : AppColors.cream.withOpacity(0.15)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text ?? hint,
                  style: AppTextStyles.body(color: text == null ? AppColors.muted : AppColors.cream),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      );
}

class _PickerField extends StatelessWidget {
  const _PickerField({required this.label, this.value, required this.hint, this.onTap, this.error});
  final String label;
  final String? value;
  final String hint;
  final VoidCallback? onTap;
  final String? error;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.bodyBold(color: AppColors.muted)),
          const SizedBox(height: AppDimens.space2),
          _BoxTap(
            text: value,
            hint: hint,
            onTap: onTap,
            error: error != null,
            trailing: Icon(Icons.keyboard_arrow_down, color: AppColors.cream.withOpacity(onTap == null ? 0.3 : 0.8)),
          ),
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(error!, style: AppTextStyles.secondary(color: AppColors.alert)),
          ],
        ],
      );
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.cream.withOpacity(0.1)))),
          child: Row(
            children: [
              Expanded(child: Text(label, style: AppTextStyles.body(color: selected ? AppColors.lime : AppColors.cream))),
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? AppColors.lime : AppColors.cream.withOpacity(0.4), width: 1.5),
                ),
                child: selected
                    ? Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle))
                    : null,
              ),
            ],
          ),
        ),
      );
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Icon(icon, color: AppColors.lime),
              const SizedBox(width: AppDimens.space4),
              Text(label, style: AppTextStyles.body()),
            ],
          ),
        ),
      );
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value, this.warn = false, this.onEdit});
  final String label;
  final String value;
  final bool warn;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.cream.withOpacity(0.08)))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.toUpperCase(), style: AppTextStyles.label(color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Text(value, style: AppTextStyles.body(color: warn ? _amber : AppColors.cream)),
                ],
              ),
            ),
            if (onEdit != null)
              GestureDetector(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.only(left: AppDimens.space3),
                  child: Text('Edit', style: AppTextStyles.secondary(color: AppColors.lime)),
                ),
              ),
          ],
        ),
      );
}

/// Screens 111/112/115 — the upload area: empty, uploading, or added
/// with a preview (signed link, 10 minutes, never cached to disk).
class _UploadBox extends StatelessWidget {
  const _UploadBox({
    required this.file,
    required this.uploading,
    required this.progress,
    required this.canEdit,
    required this.addedLabel,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyHint,
    required this.buttonLabel,
    required this.onPick,
  });

  final VerificationFile file;
  final bool uploading;
  final double progress;
  final bool canEdit;
  final String addedLabel;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyHint;
  final String buttonLabel;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(color: kFieldFill, border: Border.all(color: AppColors.cream.withOpacity(0.15)));
    if (uploading) {
      return Container(
        height: 180,
        decoration: decoration,
        padding: const EdgeInsets.all(AppDimens.space5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Uploading… ${(progress * 100).round()}%', style: AppTextStyles.body()),
            const SizedBox(height: AppDimens.space3),
            LinearProgressIndicator(
              value: progress <= 0 ? null : progress,
              color: AppColors.lime,
              backgroundColor: AppColors.cream.withOpacity(0.12),
            ),
          ],
        ),
      );
    }
    if (file.uploaded) {
      final url = file.previewUrl;
      final Widget thumb = file.isPdf || url == null
          ? Icon(file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: AppColors.muted, size: 40)
          : Image.network(
              url,
              fit: BoxFit.cover,
              width: 120,
              height: 120,
              errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined, color: AppColors.muted, size: 40),
            );
      return Container(
        decoration: decoration,
        padding: const EdgeInsets.all(AppDimens.space4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 120,
              height: 120,
              alignment: Alignment.center,
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(border: Border.all(color: AppColors.cream.withOpacity(0.15))),
              child: thumb,
            ),
            const SizedBox(width: AppDimens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle_outline, color: AppColors.lime, size: 20),
                      const SizedBox(width: 6),
                      Flexible(child: Text(addedLabel, style: AppTextStyles.bodyBold())),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('Only you and our review team can open this file.', style: AppTextStyles.secondary()),
                  if (canEdit) ...[
                    const SizedBox(height: AppDimens.space3),
                    OutlinedButton(
                      onPressed: onPick,
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: AppColors.cream.withOpacity(0.3)),
                        shape: const RoundedRectangleBorder(),
                      ),
                      child: Text('Replace file', style: AppTextStyles.secondary(color: AppColors.cream)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      decoration: decoration,
      padding: const EdgeInsets.fromLTRB(AppDimens.space4, AppDimens.space5, AppDimens.space4, AppDimens.space5),
      child: Column(
        children: [
          Icon(emptyIcon, color: AppColors.lime, size: 40),
          const SizedBox(height: AppDimens.space3),
          Text(emptyTitle, style: AppTextStyles.bodyBold(), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(emptyHint, style: AppTextStyles.secondary(), textAlign: TextAlign.center),
          if (canEdit) ...[
            const SizedBox(height: AppDimens.space4),
            OutlinedButton(
              onPressed: onPick,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.lime),
                shape: const RoundedRectangleBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              ),
              child: Text(buttonLabel, style: AppTextStyles.bodyBold(color: AppColors.lime)),
            ),
          ],
        ],
      ),
    );
  }
}
