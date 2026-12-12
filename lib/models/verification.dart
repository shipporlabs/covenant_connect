/// ID verification — mobile API v4.4. Everything comes from
/// `GET /verification`; the screen is built from `phase`, never `status`.

int? _int(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

DateTime? _date(Object? v) => _str(v) == null ? null : DateTime.tryParse(v.toString());

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<String> _strings(Object? v) => v is List ? v.map((e) => e.toString()).toList() : const [];

class VerificationStep {
  const VerificationStep({
    required this.key,
    required this.number,
    required this.label,
    required this.state,
    required this.statusLabel,
    this.missing = const [],
  });

  /// document / selfie / address / kin / review.
  final String key;
  final int number;
  final String label;

  /// done / current / todo / attention.
  final String state;
  final String statusLabel;
  final List<String> missing;
}

class MissingField {
  const MissingField({required this.step, required this.field, required this.label});
  final String step;
  final String field;
  final String label;

  static List<MissingField> listFrom(Object? raw) => raw is List
      ? raw
          .whereType<Map>()
          .map((m) => MissingField(
                step: _str(m['step']) ?? '',
                field: _str(m['field']) ?? '',
                label: _str(m['label']) ?? _str(m['field']) ?? '',
              ))
          .toList()
      : const [];
}

class VerificationFile {
  const VerificationFile({this.uploaded = false, this.previewUrl, this.isPdf = false});
  final bool uploaded;

  /// Signed, 10 minutes. Never stored.
  final String? previewUrl;
  final bool isPdf;

  static VerificationFile fromMap(Object? raw) {
    final m = _map(raw);
    return VerificationFile(uploaded: m['uploaded'] == true, previewUrl: _str(m['preview_url']), isPdf: m['is_pdf'] == true);
  }
}

class Verification {
  const Verification({
    required this.status,
    required this.phase,
    this.statusLabel,
    this.headline,
    this.message,
    this.isVerified = false,
    this.canEdit = true,
    this.canSubmit = false,
    this.actionKey,
    this.actionLabel,
    this.currentStep = 1,
    this.totalSteps = 5,
    this.steps = const [],
    this.missing = const [],
    this.values = const {},
    this.document = const VerificationFile(),
    this.selfie = const VerificationFile(),
    this.requestNote,
    this.reviewNote,
    this.submittedAt,
    this.decidedAt,
  });

  final String status;

  /// not_started / in_progress / requested / in_review / more_info /
  /// rejected / approved.
  final String phase;
  final String? statusLabel;
  final String? headline;
  final String? message;
  final bool isVerified;
  final bool canEdit;
  final bool canSubmit;
  final String? actionKey;
  final String? actionLabel;
  final int currentStep;
  final int totalSteps;
  final List<VerificationStep> steps;
  final List<MissingField> missing;

  /// Saved details (document_type, document_number, address_line, …).
  final Map<String, dynamic> values;
  final VerificationFile document;
  final VerificationFile selfie;
  final String? requestNote;
  final String? reviewNote;
  final DateTime? submittedAt;
  final DateTime? decidedAt;

  String? value(String key) => _str(values[key]);

  bool get approved => phase == 'approved';

  factory Verification.fromMap(Map<String, dynamic> m) {
    final action = m['action'];
    final files = _map(m['files']);
    return Verification(
      status: _str(m['status']) ?? 'none',
      phase: _str(m['phase']) ?? 'not_started',
      statusLabel: _str(m['status_label']),
      headline: _str(m['headline']),
      message: _str(m['message']),
      isVerified: m['is_verified'] == true,
      canEdit: m['can_edit'] != false,
      canSubmit: m['can_submit'] == true,
      actionKey: action is Map ? _str(action['key']) : null,
      actionLabel: action is Map ? _str(action['label']) : null,
      currentStep: _int(m['current_step']) ?? 1,
      totalSteps: _int(m['total_steps']) ?? 5,
      steps: (m['steps'] is List ? m['steps'] as List : const [])
          .whereType<Map>()
          .map((s) => VerificationStep(
                key: _str(s['key']) ?? '',
                number: _int(s['number']) ?? 0,
                label: _str(s['label']) ?? '',
                state: _str(s['state']) ?? 'todo',
                statusLabel: _str(s['status_label']) ?? '',
                missing: _strings(s['missing']),
              ))
          .toList(),
      missing: MissingField.listFrom(m['missing']),
      values: _map(m['values']),
      document: VerificationFile.fromMap(files['document']),
      selfie: VerificationFile.fromMap(files['selfie']),
      requestNote: _str(m['request_note']),
      reviewNote: _str(m['review_note']),
      submittedAt: _date(m['submitted_at']),
      decidedAt: _date(m['decided_at']),
    );
  }
}

class VerificationOptions {
  const VerificationOptions({
    this.documentTypes = const ['NIN slip', 'National ID card', "Driver's licence", 'International passport', "Voter's card"],
    this.relationships = const ['Parent', 'Sibling', 'Spouse', 'Child', 'Relative', 'Friend', 'Pastor', 'Other'],
    this.yearsAtAddress = const ['Less than a year', '1–2 years', '3–5 years', 'More than 5 years'],
    this.maxBytes = 10485760,
    this.documentExtensions = const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'pdf'],
    this.selfieExtensions = const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'],
  });

  final List<String> documentTypes;
  final List<String> relationships;
  final List<String> yearsAtAddress;
  final int maxBytes;
  final List<String> documentExtensions;
  final List<String> selfieExtensions;

  factory VerificationOptions.fromMap(Map<String, dynamic> m) {
    const d = VerificationOptions();
    final upload = _map(m['upload']);
    final ext = _map(upload['extensions']);
    List<String> or(List<String> v, List<String> fallback) => v.isEmpty ? fallback : v;
    return VerificationOptions(
      documentTypes: or(_strings(m['document_types']), d.documentTypes),
      relationships: or(_strings(m['relationships']), d.relationships),
      yearsAtAddress: or(_strings(m['years_at_address']), d.yearsAtAddress),
      maxBytes: _int(upload['max_bytes']) ?? d.maxBytes,
      documentExtensions: or(_strings(ext['document']), d.documentExtensions),
      selfieExtensions: or(_strings(ext['selfie']), d.selfieExtensions),
    );
  }
}

/// Wording shared with the website — used as is.
class VerificationCopy {
  const VerificationCopy({this.reviewTime, this.retention, this.documentHint, this.selfieHint, this.kinNote, this.consent});
  final String? reviewTime;
  final String? retention;
  final String? documentHint;
  final String? selfieHint;
  final String? kinNote;
  final String? consent;

  factory VerificationCopy.fromMap(Map<String, dynamic> m) => VerificationCopy(
        reviewTime: _str(m['review_time']),
        retention: _str(m['retention']),
        documentHint: _str(m['document_hint']),
        selfieHint: _str(m['selfie_hint']),
        kinNote: _str(m['kin_note']),
        consent: _str(m['consent']),
      );
}

/// The whole `GET /verification` (and every successful save/submit).
class VerificationScreenData {
  const VerificationScreenData({
    required this.verification,
    this.options = const VerificationOptions(),
    this.copy = const VerificationCopy(),
    this.supportUrl,
  });

  final Verification verification;
  final VerificationOptions options;
  final VerificationCopy copy;
  final String? supportUrl;

  factory VerificationScreenData.fromMap(Map<String, dynamic> m) => VerificationScreenData(
        verification: Verification.fromMap(_map(m['verification'])),
        options: VerificationOptions.fromMap(_map(m['options'])),
        copy: VerificationCopy.fromMap(_map(m['copy'])),
        supportUrl: _str(m['support_url']),
      );

  /// A save/submit answer may carry only `verification`; keep the rest.
  VerificationScreenData merge(Map<String, dynamic> m) => VerificationScreenData(
        verification: m['verification'] is Map ? Verification.fromMap(_map(m['verification'])) : verification,
        options: m['options'] is Map && (m['options'] as Map).isNotEmpty ? VerificationOptions.fromMap(_map(m['options'])) : options,
        copy: m['copy'] is Map && (m['copy'] as Map).isNotEmpty ? VerificationCopy.fromMap(_map(m['copy'])) : copy,
        supportUrl: _str(m['support_url']) ?? supportUrl,
      );
}

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "14 December 2026" in West Africa Time.
String verificationDate(DateTime d) {
  final w = d.toUtc().add(const Duration(hours: 1));
  return '${w.day} ${_months[w.month - 1]} ${w.year}';
}
