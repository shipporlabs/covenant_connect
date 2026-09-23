/// Sparks marketplace models (v2 guide "Sparks marketplace" section).
/// Real tables: `vendors`, `spark_services`, `spark_orders`, plus
/// `spark_order_deliveries` and `spark_disputes`, neither of which this
/// app reads yet. This replaces an earlier guess at a single flat
/// `sparks` table that never existed — a purchasable listing is a
/// `spark_services` row belonging to a `vendors` row, and a purchase is
/// a `spark_orders` row linking a buyer profile, an optional recipient
/// profile, the service and the vendor.
library;

String formatThousands(num value) {
  final s = value.toInt().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
    buffer.write(s[i]);
  }
  return buffer.toString();
}

/// A marketplace vendor, from the real `vendors` table. Real columns:
/// `id`, `user_id`, `business_name`, `category`, `contact_email`,
/// `phone`, `website`, `city`, `country`, `bio`, `logo_url`, `status`
/// (`pending`/`approved`/...), `commission_bps`.
class Vendor {
  const Vendor({
    required this.id,
    required this.businessName,
    this.category,
    this.city,
    this.country,
    this.bio,
    this.logoUrl,
    this.status,
  });

  final String id;
  final String businessName;
  final String? category;
  final String? city;
  final String? country;
  final String? bio;
  final String? logoUrl;
  final String? status;

  factory Vendor.fromMap(Map<String, dynamic> map) => Vendor(
        id: map['id'].toString(),
        businessName: (map['business_name'] ?? 'Vendor').toString(),
        category: map['category'] as String?,
        city: map['city'] as String?,
        country: map['country'] as String?,
        bio: map['bio'] as String?,
        logoUrl: map['logo_url'] as String?,
        status: map['status'] as String?,
      );
}

/// A purchasable listing, from the real `spark_services` table. Real
/// columns: `id`, `vendor_id`, `spark_type` (free text, default
/// `'gift'` — no fixed enum, so the category pills on the marketplace
/// screen are a best-effort guess at common values, not a confirmed
/// list), `title`, `description`, `image_url`, `price_ngn`, `price_usd`
/// (plain currency amounts per the guide's example row — NOT minor
/// units, unlike `spark_orders.amount_minor`), `delivery_note`,
/// `lead_time_days`, `active`, `status` (`draft`/`pending`/`approved`/
/// ...), `fulfilment_type` (`digital`/`physical`/`session`/
/// `experience`), `digital_asset_url` (only meaningful after purchase —
/// this app doesn't read it directly; real delivery happens via
/// `spark_order_deliveries`, not read here yet). `vendorName` is
/// resolved separately from `vendors.business_name` since this table
/// only stores `vendor_id`.
class Spark {
  const Spark({
    required this.id,
    required this.vendorId,
    required this.title,
    required this.category,
    this.vendorName,
    this.priceNgn,
    this.priceUsd,
    this.description,
    this.deliveryNote,
    this.leadTimeDays,
    this.fulfilmentType,
    this.imageUrl,
  });

  final String id;
  final String vendorId;
  final String title;

  /// `spark_type` — free text (e.g. `gift`, `counselling`), not a fixed
  /// enum in the real schema.
  final String category;
  final String? vendorName;
  final num? priceNgn;
  final num? priceUsd;
  final String? description;
  final String? deliveryNote;
  final int? leadTimeDays;
  final String? fulfilmentType;
  final String? imageUrl;

  String get priceLabel => priceNgn == null ? '' : '₦${formatThousands(priceNgn!)}';

  String get readyInLabel {
    final days = leadTimeDays;
    if (days == null) return 'Ready soon';
    if (days == 0) return 'Delivered instantly';
    return '$days day${days == 1 ? '' : 's'}';
  }

  String get deliveryLabel {
    switch (fulfilmentType) {
      case 'digital':
        return 'Digital delivery';
      case 'physical':
        return 'Shipped to you';
      case 'session':
        return 'Live session';
      case 'experience':
        return 'In-person experience';
      default:
        return (deliveryNote ?? '').isNotEmpty ? deliveryNote! : 'Digital / in-app';
    }
  }

  factory Spark.fromMap(Map<String, dynamic> map, {String? vendorName}) => Spark(
        id: map['id'].toString(),
        vendorId: map['vendor_id'].toString(),
        title: (map['title'] ?? 'Untitled').toString(),
        category: (map['spark_type'] ?? 'gift').toString(),
        vendorName: vendorName,
        priceNgn: map['price_ngn'] as num?,
        priceUsd: map['price_usd'] as num?,
        description: map['description'] as String?,
        deliveryNote: map['delivery_note'] as String?,
        leadTimeDays: map['lead_time_days'] as int?,
        fulfilmentType: map['fulfilment_type'] as String?,
        imageUrl: map['image_url'] as String?,
      );
}

/// A placed order, from the real `spark_orders` table. Real columns:
/// `id`, `buyer_profile_id`, `recipient_profile_id` (optional),
/// `service_id`, `vendor_id`, `spark_type`, `note`, `scheduled_for`,
/// `delivery_details`, `provider` (default `'paystack'`), `currency`
/// (default `'NGN'`), `amount_minor` (minor units — divide by 100 to
/// display, unlike `spark_services.price_ngn`), `commission_minor`,
/// `status` (default `'pending'`), `provider_reference`,
/// `fulfilled_at`, `cancel_reason`, `refund_status`,
/// `refund_amount_minor`. Row-level security explicitly allows a member
/// to insert their own `spark_orders` row (unlike membership/Points
/// checkout, which must go through the backend) — see
/// SparksRepository.placeOrder's doc comment for what that does and
/// doesn't cover. This replaces an earlier guess at a flat `user_id` +
/// `amount_ngn` shape with no vendor/service linkage at all.
class SparkOrder {
  const SparkOrder({
    required this.id,
    this.sparkTitle,
    this.amountMinor,
    this.currency,
    this.status,
    this.scheduledFor,
    this.recipientName,
  });

  final String id;
  final String? sparkTitle;
  final int? amountMinor;
  final String? currency;
  final String? status;
  final String? scheduledFor;
  final String? recipientName;

  num? get amountMajor => amountMinor == null ? null : amountMinor! / 100;

  String get amountLabel {
    final major = amountMajor;
    if (major == null) return '—';
    final symbol = currency == 'USD' ? r'$' : '₦';
    return '$symbol${formatThousands(major)}';
  }

  factory SparkOrder.fromMap(Map<String, dynamic> map, {String? sparkTitle, String? recipientName}) => SparkOrder(
        id: map['id'].toString(),
        sparkTitle: sparkTitle,
        amountMinor: map['amount_minor'] as int?,
        currency: map['currency'] as String?,
        status: map['status'] as String?,
        scheduledFor: map['scheduled_for'] as String?,
        recipientName: recipientName,
      );
}
