import '../data/profile_options.dart';

/// `chat_media` — what is left of the member's photo and voice-note
/// allowance (mobile API v3.8 §5). Returned by `GET /messages`,
/// `POST /chat-upload` and a successful `POST /messages` with an
/// attachment. Never hard-code the plan table: read this.
class ChatMedia {
  ChatMedia({
    required this.tier,
    required this.unlimited,
    this.usedToday,
    this.dailyLimit,
    this.leftToday,
    this.usedMonth,
    this.monthlyLimit,
    this.leftMonth,
    this.usedBytes,
    this.storageBytes,
    required this.canSend,
    this.blockedReason,
    this.blockedMessage,
    this.maxFileBytes = 10 * 1024 * 1024,
    this.maxVoiceSeconds = 60,
  });

  final String tier;
  final bool unlimited;
  final int? usedToday;
  final int? dailyLimit;
  final int? leftToday;
  final int? usedMonth;
  final int? monthlyLimit;
  final int? leftMonth;
  final int? usedBytes;
  final int? storageBytes;
  final bool canSend;

  /// `daily`, `monthly` or `storage`.
  final String? blockedReason;
  final String? blockedMessage;
  final int maxFileBytes;
  final int maxVoiceSeconds;

  String get planName => tierDisplayName(tier);
  bool get isPlatinum => tier.toLowerCase() == 'platinum';

  /// "3 of 3 left today" beside the buttons; null when unlimited.
  String? get counterLabel {
    if (unlimited || dailyLimit == null) return null;
    final left = leftToday ?? ((dailyLimit ?? 0) - (usedToday ?? 0)).clamp(0, 1 << 30);
    if (!canSend) {
      return switch (blockedReason) {
        'monthly' => '0 left this month',
        'storage' => 'Chat storage full',
        _ => '0 of $dailyLimit left today · resets at midnight',
      };
    }
    return '$left of $dailyLimit left today';
  }

  /// "Uses 1 of your 2 left today" on the photo preview.
  String? get usesLabel {
    if (unlimited || leftToday == null) return null;
    return 'Uses 1 of your $leftToday left today';
  }

  double? get storageFraction {
    if (unlimited || usedBytes == null || storageBytes == null || storageBytes == 0) return null;
    return (usedBytes! / storageBytes!).clamp(0.0, 1.0);
  }

  String? get storageLabel {
    if (storageFraction == null) return null;
    return 'Chat storage · ${formatBytes(usedBytes!)} of ${formatBytes(storageBytes!)} used';
  }

  /// Headline for screen 28.
  String get limitTitle => switch (blockedReason) {
        'monthly' => "You've used this month's photos and voice notes",
        'storage' => 'Your chat storage is full',
        _ => "You've used today's ${dailyLimit ?? ''} photos and voice notes".replaceAll('  ', ' '),
      };

  String get limitBody {
    if ((blockedMessage ?? '').isNotEmpty && blockedReason != 'daily') return blockedMessage!;
    return switch (blockedReason) {
      'monthly' => 'Your $planName plan includes ${monthlyLimit ?? ''} a month. You can still send messages and emoji — '
          'photos and voice notes open again on the 1st.',
      'storage' => 'Your $planName plan stores ${storageBytes == null ? 'a limited amount' : formatBytes(storageBytes!)} of chat photos and voice notes. '
          'You can still send messages and emoji.',
      _ => 'Your $planName plan includes ${dailyLimit ?? ''} a day. You can still send messages and emoji — '
          'photos and voice notes open again at midnight.',
    };
  }

  /// A copy after one more photo or voice note was sent, for when the
  /// server's reply carries no fresh `chat_media`.
  ChatMedia afterOneSent(int bytes) {
    if (unlimited) return this;
    final lt = leftToday == null ? null : (leftToday! - 1).clamp(0, 1 << 30);
    final lm = leftMonth == null ? null : (leftMonth! - 1).clamp(0, 1 << 30);
    return ChatMedia(
      tier: tier,
      unlimited: unlimited,
      usedToday: usedToday == null ? null : usedToday! + 1,
      dailyLimit: dailyLimit,
      leftToday: lt,
      usedMonth: usedMonth == null ? null : usedMonth! + 1,
      monthlyLimit: monthlyLimit,
      leftMonth: lm,
      usedBytes: usedBytes == null ? null : usedBytes! + bytes,
      storageBytes: storageBytes,
      canSend: lt != 0 && lm != 0,
      blockedReason: lt == 0 ? 'daily' : (lm == 0 ? 'monthly' : null),
      blockedMessage: null,
      maxFileBytes: maxFileBytes,
      maxVoiceSeconds: maxVoiceSeconds,
    );
  }

  static ChatMedia? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    int? i(String k) {
      final v = map[k];
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v);
      return null;
    }

    return ChatMedia(
      tier: (map['tier'] ?? 'free').toString(),
      unlimited: map['unlimited'] == true,
      usedToday: i('used_today'),
      dailyLimit: i('daily_limit'),
      leftToday: i('left_today'),
      usedMonth: i('used_month'),
      monthlyLimit: i('monthly_limit'),
      leftMonth: i('left_month'),
      usedBytes: i('used_bytes'),
      storageBytes: i('storage_bytes'),
      canSend: map['can_send'] != false,
      blockedReason: map['blocked_reason']?.toString(),
      blockedMessage: map['blocked_message']?.toString(),
      maxFileBytes: i('max_file_bytes') ?? 10 * 1024 * 1024,
      maxVoiceSeconds: i('max_voice_seconds') ?? 60,
    );
  }
}

String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024) return '${_trim(bytes / (1024 * 1024 * 1024))} GB';
  if (bytes >= 1024 * 1024) return '${_trim(bytes / (1024 * 1024))} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

String _trim(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}
