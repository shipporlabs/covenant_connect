/// A purchasable gift/service in the Sparks marketplace, from an assumed
/// `sparks` table — not in the original integration guide, which never
/// mentions a marketplace/vendor concept. Column names are a best guess;
/// verify against `src/integrations/supabase/types.ts` once that table
/// exists (it may not yet — see AskLearnRepository's caveat for the same
/// situation, handled the same way here).
class Spark {
  const Spark({
    required this.id,
    required this.title,
    required this.category,
    this.vendorName,
    this.priceNgn,
    this.description,
    this.deliveryLabel,
    this.readyInLabel,
    this.coverStoragePath,
  });

  final String id;
  final String title;
  final String category;
  final String? vendorName;
  final num? priceNgn;
  final String? description;
  final String? deliveryLabel;
  final String? readyInLabel;
  final String? coverStoragePath;

  String get priceLabel => priceNgn == null ? '' : '₦${_formatThousands(priceNgn!)}';

  static String _formatThousands(num value) {
    final s = value.toInt().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }

  factory Spark.fromMap(Map<String, dynamic> map) => Spark(
        id: map['id'].toString(),
        title: (map['title'] ?? 'Untitled').toString(),
        category: (map['category'] ?? 'Gifts').toString(),
        vendorName: map['vendor_name'] as String?,
        priceNgn: map['price_ngn'] as num?,
        description: map['description'] as String?,
        deliveryLabel: map['delivery_label'] as String?,
        readyInLabel: map['ready_in_label'] as String?,
        coverStoragePath: map['cover_path'] as String?,
      );
}

/// A placed Spark order, from an assumed `spark_orders` table (same
/// caveat). Used for the "Your orders" count on the marketplace screen
/// and the confirmation details on SparkSentScreen.
class SparkOrder {
  const SparkOrder({
    required this.id,
    required this.sparkTitle,
    this.amountNgn,
    this.status,
    this.expectedDateLabel,
    this.recipientName,
  });

  final String id;
  final String sparkTitle;
  final num? amountNgn;
  final String? status;
  final String? expectedDateLabel;
  final String? recipientName;

  factory SparkOrder.fromMap(Map<String, dynamic> map) => SparkOrder(
        id: map['id'].toString(),
        sparkTitle: (map['spark_title'] ?? '').toString(),
        amountNgn: map['amount_ngn'] as num?,
        status: map['status'] as String?,
        expectedDateLabel: map['expected_date_label'] as String?,
        recipientName: map['recipient_name'] as String?,
      );
}
