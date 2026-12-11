/// Covenant Sparks — mobile API v4.0. Shop (`GET /sparks`), orders
/// (`GET /spark-orders`), one order with delivery, timeline and receipt.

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

List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

/// ₦3,750 / $2.50 — no decimals when the amount is whole (v4.0 §2).
String formatSparkMoney(int minor, String currency) {
  String group(int n) {
    final d = n.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) b.write(',');
      b.write(d[i]);
    }
    return b.toString();
  }

  final whole = minor ~/ 100;
  final cents = minor % 100;
  final symbol = currency.toUpperCase() == 'USD' ? '\$' : (currency.toUpperCase() == 'NGN' ? '₦' : '${currency.toUpperCase()} ');
  return cents == 0 ? '$symbol${group(whole)}' : '$symbol${group(whole)}.${cents.toString().padLeft(2, '0')}';
}

class SparkCategory {
  const SparkCategory({required this.id, required this.label, this.blurb, this.emoji, this.count = 0});
  final String id;
  final String label;
  final String? blurb;
  final String? emoji;
  final int count;

  factory SparkCategory.fromMap(Map<String, dynamic> m) => SparkCategory(
        id: _str(m['id']) ?? '',
        label: _str(m['label']) ?? '',
        blurb: _str(m['blurb']),
        emoji: _str(m['emoji']),
        count: _int(m['count']) ?? 0,
      );
}

/// What the buy form asks for this product (§3).
class SparkForm {
  const SparkForm({
    this.showsDate = false,
    this.requiresDate = false,
    this.dateLabel,
    this.showsDelivery = false,
    this.requiresDelivery = false,
    this.deliveryLabel,
    this.deliveryHint,
    this.noteMax = 600,
    this.deliveryMax = 600,
  });

  final bool showsDate;
  final bool requiresDate;
  final String? dateLabel;
  final bool showsDelivery;
  final bool requiresDelivery;
  final String? deliveryLabel;
  final String? deliveryHint;
  final int noteMax;
  final int deliveryMax;

  factory SparkForm.fromMap(Map<String, dynamic> m) => SparkForm(
        showsDate: m['shows_date'] == true,
        requiresDate: m['requires_date'] == true,
        dateLabel: _str(m['date_label']),
        showsDelivery: m['shows_delivery_details'] == true,
        requiresDelivery: m['requires_delivery_details'] == true,
        deliveryLabel: _str(m['delivery_label']),
        deliveryHint: _str(m['delivery_hint']),
        noteMax: _int(m['note_max']) ?? 600,
        deliveryMax: _int(m['delivery_details_max']) ?? 600,
      );
}

class SparkProduct {
  const SparkProduct({
    required this.id,
    required this.type,
    required this.typeLabel,
    required this.title,
    this.emoji,
    this.description,
    this.imageUrl,
    this.vendorName,
    this.vendorPlace,
    this.prices = const {},
    this.fulfilmentType = 'digital',
    this.readyLabel,
    this.deliveryNote,
    this.form = const SparkForm(),
    this.shareUrl,
  });

  final String id;
  final String type;
  final String typeLabel;
  final String title;
  final String? emoji;
  final String? description;
  final String? imageUrl;
  final String? vendorName;
  final String? vendorPlace;

  /// currency → amount_minor. A currency missing here isn't priced.
  final Map<String, int> prices;

  /// digital, session, experience, physical.
  final String fulfilmentType;
  final String? readyLabel;
  final String? deliveryNote;
  final SparkForm form;
  final String? shareUrl;

  bool get isDigital => fulfilmentType == 'digital';
  List<String> get currencies => [for (final c in const ['NGN', 'USD']) if (prices.containsKey(c)) c];

  /// The price in [currency], or the first priced currency.
  String priceLabel(String currency) {
    final c = prices.containsKey(currency) ? currency : (currencies.isEmpty ? currency : currencies.first);
    final minor = prices[c];
    return minor == null ? '' : formatSparkMoney(minor, c);
  }

  factory SparkProduct.fromMap(Map<String, dynamic> m) {
    final prices = <String, int>{};
    final priceMap = _map(m['price']);
    for (final entry in priceMap.entries) {
      final v = entry.value;
      if (v is Map) {
        final minor = _int(v['amount_minor']);
        if (minor != null) prices[entry.key.toUpperCase()] = minor;
      }
    }
    final vendor = _map(m['vendor']);
    final place = [_str(vendor['city']), _str(vendor['country'])].whereType<String>().join(', ');
    return SparkProduct(
      id: _str(m['id']) ?? '',
      type: _str(m['type']) ?? '',
      typeLabel: _str(m['type_label']) ?? '',
      title: _str(m['title']) ?? 'Spark',
      emoji: _str(m['emoji']),
      description: _str(m['description']),
      imageUrl: _str(m['image_url']),
      vendorName: _str(vendor['name']),
      vendorPlace: place.isEmpty ? null : place,
      prices: prices,
      fulfilmentType: _str(m['fulfilment_type']) ?? 'digital',
      readyLabel: _str(m['ready_label']),
      deliveryNote: _str(m['delivery_note']),
      form: SparkForm.fromMap(_map(m['form'])),
      shareUrl: _str(m['share_url']),
    );
  }
}

class SparkRecipient {
  const SparkRecipient({required this.id, required this.name, this.photoUrl});
  final String id;
  final String name;
  final String? photoUrl;

  factory SparkRecipient.fromMap(Map<String, dynamic> m) =>
      SparkRecipient(id: _str(m['id']) ?? '', name: _str(m['full_name']) ?? 'Member', photoUrl: _str(m['photo_url']));
}

class SparkShop {
  const SparkShop({this.categories = const [], this.total = 0, this.products = const [], this.recipients = const []});
  final List<SparkCategory> categories;
  final int total;
  final List<SparkProduct> products;
  final List<SparkRecipient> recipients;

  factory SparkShop.fromMap(Map<String, dynamic> m) => SparkShop(
        categories: _list(m['categories']).map(SparkCategory.fromMap).toList(),
        total: _int(m['total']) ?? 0,
        products: _list(m['products']).map(SparkProduct.fromMap).toList(),
        recipients: _list(m['recipients']).map(SparkRecipient.fromMap).toList(),
      );
}

class SparkStep {
  const SparkStep({required this.label, required this.done, required this.current});
  final String label;
  final bool done;
  final bool current;
}

class SparkOrder {
  const SparkOrder({
    required this.id,
    required this.role,
    required this.status,
    required this.statusLabel,
    required this.productTitle,
    this.productId,
    this.productEmoji,
    this.productImageUrl,
    this.typeLabel,
    this.fulfilmentType,
    this.vendorName,
    this.forSelf = false,
    this.sentTo,
    this.sentBy,
    this.note,
    this.scheduledFor,
    this.createdAt,
    this.fulfilledAt,
    this.steps = const [],
    this.ended = false,
    this.awaitingPayment = false,
    this.needsReview = false,
    this.canCancel = false,
    this.canReport = false,
    this.canOpenDelivery = false,
    this.reference,
    this.currency,
    this.amountMinor,
    this.deliveryDetails,
    this.cancelReason,
    this.rescheduleDate,
    this.rescheduleNote,
    this.refundStatus = 'none',
    this.refundMinor = 0,
    this.refundedAt,
    this.staffNote,
  });

  final String id;

  /// buyer or recipient.
  final String role;
  final String status;
  final String statusLabel;
  final String productTitle;
  final String? productId;
  final String? productEmoji;
  final String? productImageUrl;
  final String? typeLabel;
  final String? fulfilmentType;
  final String? vendorName;
  final bool forSelf;
  final String? sentTo;
  final String? sentBy;
  final String? note;
  final String? scheduledFor;
  final DateTime? createdAt;
  final DateTime? fulfilledAt;
  final List<SparkStep> steps;
  final bool ended;
  final bool awaitingPayment;
  final bool needsReview;
  final bool canCancel;
  final bool canReport;
  final bool canOpenDelivery;
  final String? reference;
  final String? currency;
  final int? amountMinor;
  final String? deliveryDetails;
  final String? cancelReason;
  final String? rescheduleDate;
  final String? rescheduleNote;
  final String refundStatus;
  final int refundMinor;
  final DateTime? refundedAt;
  final String? staffNote;

  bool get isBuyer => role == 'buyer';

  /// "→ Tolu Adeyemi" / "Just for me" / "from Daniel Okoro".
  String get subtitle {
    if (!isBuyer) return 'from ${sentBy ?? 'a connection'}';
    if (forSelf || sentTo == null) return 'Just for me';
    return '→ $sentTo';
  }

  String? get priceLabel => amountMinor == null || currency == null ? null : formatSparkMoney(amountMinor!, currency!);

  /// §8.3 refund line, or null.
  String? get refundLine {
    final amount = refundMinor > 0 ? refundMinor : (amountMinor ?? 0);
    final money = currency == null ? '' : formatSparkMoney(amount, currency!);
    switch (refundStatus) {
      case 'pending':
        return 'Refund of $money on its way';
      case 'refunded':
        final at = refundedAt;
        return at == null ? 'Refunded $money' : 'Refunded $money on ${sparkDay(at, withYear: false)}';
      case 'failed':
        return "We couldn't complete your refund. Our team is on it.";
      default:
        return null;
    }
  }

  static String? _name(Object? v) {
    if (v is Map) return _str(v['full_name']) ?? _str(v['name']);
    return _str(v);
  }

  factory SparkOrder.fromMap(Map<String, dynamic> m) {
    final product = _map(m['product']);
    final progress = _map(m['progress']);
    final actions = _map(m['actions']);
    final refund = _map(m['refund']);
    final cancel = m['cancel'];
    final reschedule = _map(m['reschedule']);
    return SparkOrder(
      id: _str(m['id']) ?? '',
      role: _str(m['role']) ?? 'buyer',
      status: _str(m['status']) ?? 'pending',
      statusLabel: _str(m['status_label']) ?? '',
      productTitle: _str(product['title']) ?? 'Spark',
      productId: _str(product['id']),
      productEmoji: _str(product['emoji']),
      productImageUrl: _str(product['image_url']),
      typeLabel: _str(product['type_label']),
      fulfilmentType: _str(product['fulfilment_type']),
      vendorName: _str(m['vendor_name']),
      forSelf: m['for_self'] == true,
      sentTo: _name(m['sent_to']),
      sentBy: _name(m['sent_by']),
      note: _str(m['note']),
      scheduledFor: _str(m['scheduled_for']),
      createdAt: _date(m['created_at']),
      fulfilledAt: _date(m['fulfilled_at']),
      steps: _list(progress['steps'])
          .map((s) => SparkStep(label: _str(s['label']) ?? '', done: s['done'] == true, current: s['current'] == true))
          .toList(),
      ended: progress['ended'] == true,
      awaitingPayment: progress['awaiting_payment'] == true,
      needsReview: progress['needs_review'] == true,
      canCancel: actions['can_cancel'] == true,
      canReport: actions['can_report'] == true,
      canOpenDelivery: actions['can_open_delivery'] == true,
      reference: _str(m['reference']),
      currency: _str(m['currency']),
      amountMinor: _int(m['amount_minor']),
      deliveryDetails: _str(m['delivery_details']),
      cancelReason: cancel is Map ? _str(cancel['reason']) : null,
      rescheduleDate: _str(reschedule['proposed_date']),
      rescheduleNote: _str(reschedule['note']),
      refundStatus: _str(refund['status']) ?? 'none',
      refundMinor: _int(refund['amount_minor']) ?? 0,
      refundedAt: _date(refund['refunded_at']),
      staffNote: _str(m['staff_note']),
    );
  }
}

class SparkTimelineEntry {
  const SparkTimelineEntry({required this.label, this.note, this.at});
  final String label;
  final String? note;
  final DateTime? at;
}

class SparkDeliveryItem {
  const SparkDeliveryItem({required this.id, required this.label, this.note, this.opens});
  final String id;
  final String label;
  final String? note;

  /// file, link or null (a note with no button).
  final String? opens;
}

class SparkDispute {
  const SparkDispute({required this.reason, this.detail, this.status = 'open', this.resolution, this.resolutionNote});
  final String reason;
  final String? detail;
  final String status;
  final String? resolution;
  final String? resolutionNote;

  String get summary {
    if (status != 'resolved') return 'Problem reported: $reason. Our team is looking into it.';
    final outcome = switch (resolution) {
      'refund' => 'resolved with a refund',
      'replacement' => 'resolved with a replacement',
      'declined' => 'reviewed and closed',
      _ => 'resolved',
    };
    return 'Your report ($reason) was $outcome.';
  }
}

class SparkReceipt {
  const SparkReceipt({this.invoiceNumber, this.pdfUrl, this.currency, this.amountMinor, this.issuedAt});
  final String? invoiceNumber;
  final String? pdfUrl;
  final String? currency;
  final int? amountMinor;
  final DateTime? issuedAt;
}

class SparkOrderDetail {
  const SparkOrderDetail({
    required this.order,
    this.timeline = const [],
    this.deliveryState = 'locked',
    this.deliveryItems = const [],
    this.dispute,
    this.receipt,
    this.reportReasons = const [],
  });

  final SparkOrder order;
  final List<SparkTimelineEntry> timeline;

  /// locked / preparing / ready.
  final String deliveryState;
  final List<SparkDeliveryItem> deliveryItems;
  final SparkDispute? dispute;
  final SparkReceipt? receipt;
  final List<String> reportReasons;

  factory SparkOrderDetail.fromMap(Map<String, dynamic> m) {
    final delivery = _map(m['delivery']);
    final dispute = m['dispute'];
    final receipt = m['receipt'];
    return SparkOrderDetail(
      order: SparkOrder.fromMap(_map(m['order'])),
      timeline: _list(m['timeline'])
          .map((t) => SparkTimelineEntry(label: _str(t['label']) ?? '', note: _str(t['note']), at: _date(t['created_at'])))
          .toList(),
      deliveryState: _str(delivery['state']) ?? 'locked',
      deliveryItems: _list(delivery['items'])
          .map((i) => SparkDeliveryItem(id: _str(i['id']) ?? '', label: _str(i['label']) ?? '', note: _str(i['note']), opens: _str(i['opens'])))
          .toList(),
      dispute: dispute is Map
          ? SparkDispute(
              reason: _str(dispute['reason']) ?? '',
              detail: _str(dispute['detail']),
              status: _str(dispute['status']) ?? 'open',
              resolution: _str(dispute['resolution']),
              resolutionNote: _str(dispute['resolution_note']),
            )
          : null,
      receipt: receipt is Map
          ? SparkReceipt(
              invoiceNumber: _str(receipt['invoice_number']),
              pdfUrl: _str(receipt['pdf_url']),
              currency: _str(receipt['currency']),
              amountMinor: _int(receipt['amount_minor']),
              issuedAt: _date(receipt['issued_at']),
            )
          : null,
      reportReasons: (m['report_reasons'] is List ? (m['report_reasons'] as List) : const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Times in West Africa Time (UTC+1).
DateTime _wat(DateTime d) => d.toUtc().add(const Duration(hours: 1));

String sparkDay(DateTime d, {bool withYear = true}) {
  final w = _wat(d);
  return withYear ? '${w.day} ${_months[w.month - 1]} ${w.year}' : '${w.day} ${_months[w.month - 1]}';
}

String sparkTime(DateTime d) {
  final w = _wat(d);
  return '${sparkDay(d)}, ${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
}

/// "2026-12-20" → "20 Dec 2026".
String sparkDateOnly(String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// Today in West Africa Time, for the date picker's first day.
DateTime watToday() {
  final w = _wat(DateTime.now());
  return DateTime(w.year, w.month, w.day);
}
