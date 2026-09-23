import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/spark.dart';
import 'profile_repository.dart';

/// Sparks marketplace (v2 guide "Sparks marketplace" section). Real
/// tables: `vendors`, `spark_services`, `spark_orders` — see the doc
/// comments in `spark.dart` for exactly how this differs from the
/// earlier guess at a single flat `sparks` table (which never existed).
/// `spark_order_deliveries` (files/notes delivered post-purchase) and
/// `spark_disputes` are confirmed real tables the app doesn't read yet.
class SparksRepository {
  SparksRepository({ProfileRepository? profileRepository}) : _profileRepository = profileRepository ?? ProfileRepository();

  final ProfileRepository _profileRepository;

  SupabaseClient get _client => Supabase.instance.client;

  /// Live, purchasable listings. "Live" is read here as `active = true`
  /// and `status = 'approved'`, matching the guide's access-rule label
  /// "Live services are publicly readable" — the exact filter isn't
  /// spelled out beyond that name, so this is a reasonable reading, not
  /// a confirmed query.
  Future<List<Spark>> fetchAll({String? category}) async {
    var query = _client.from('spark_services').select().eq('active', true).eq('status', 'approved');
    if (category != null && category != 'All') {
      query = query.eq('spark_type', category.toLowerCase());
    }
    final rows = await query.order('sort_order');
    final list = (rows as List).cast<Map<String, dynamic>>();
    final vendorNames = await _vendorNamesById(list.map((r) => r['vendor_id']?.toString()).whereType<String>().toSet());
    return list.map((row) => Spark.fromMap(row, vendorName: vendorNames[row['vendor_id']?.toString()])).toList();
  }

  Future<Spark> sparkDetails(String sparkId) async {
    final row = Map<String, dynamic>.from(await _client.from('spark_services').select().eq('id', sparkId).single());
    final vendorId = row['vendor_id']?.toString();
    final vendorNames = vendorId == null ? const <String, String>{} : await _vendorNamesById({vendorId});
    return Spark.fromMap(row, vendorName: vendorNames[vendorId]);
  }

  Future<Map<String, String>> _vendorNamesById(Set<String> vendorIds) async {
    if (vendorIds.isEmpty) return const {};
    try {
      final rows = await _client.from('vendors').select('id, business_name').inFilter('id', vendorIds.toList());
      return {for (final r in (rows as List).cast<Map<String, dynamic>>()) r['id'].toString(): (r['business_name'] ?? '').toString()};
    } catch (_) {
      return const {};
    }
  }

  /// Creates a `spark_orders` row directly — row-level security
  /// explicitly allows "Members create their own spark orders (insert)",
  /// unlike membership/Points checkout, which must go through the
  /// backend (§8/§9). This only creates the order as `status: 'pending'`
  /// with the confirmed columns; it does **not** collect payment. The
  /// guide documents Paystack as the live provider and describes the
  /// membership/Points payment flow in detail (§9), but doesn't spell out
  /// how a `spark_orders` charge is actually collected client-side (a
  /// hosted checkout link, a webhook flipping `status`, etc.) — treat
  /// checkout as "order placed, payment/confirmation flow to be
  /// confirmed with the Covenant Connect team" until that's clarified.
  Future<String> placeOrder({
    required String serviceId,
    required String vendorId,
    String? recipientProfileId,
    String? note,
    String? deliveryDetails,
    required int amountMinor,
    String currency = 'NGN',
    String sparkType = 'gift',
  }) async {
    final myProfileId = (await _profileRepository.myProfile()).id;
    final row = await _client
        .from('spark_orders')
        .insert({
          'buyer_profile_id': myProfileId,
          if (recipientProfileId != null) 'recipient_profile_id': recipientProfileId,
          'service_id': serviceId,
          'vendor_id': vendorId,
          'spark_type': sparkType,
          if ((note ?? '').isNotEmpty) 'note': note,
          if ((deliveryDetails ?? '').isNotEmpty) 'delivery_details': deliveryDetails,
          'currency': currency,
          'amount_minor': amountMinor,
        })
        .select()
        .single();
    return row['id'].toString();
  }

  Future<List<SparkOrder>> myOrders() async {
    final myProfileId = await _myProfileIdOrNull();
    if (myProfileId == null) return const [];
    try {
      final rows = await _client.from('spark_orders').select().eq('buyer_profile_id', myProfileId).order('created_at', ascending: false);
      final list = (rows as List).cast<Map<String, dynamic>>();
      final titles = await _serviceTitlesById(list.map((r) => r['service_id']?.toString()).whereType<String>().toSet());
      return list.map((row) => SparkOrder.fromMap(row, sparkTitle: titles[row['service_id']?.toString()])).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<SparkOrder?> orderDetails(String orderId) async {
    try {
      final row = Map<String, dynamic>.from(await _client.from('spark_orders').select().eq('id', orderId).single());
      final serviceId = row['service_id']?.toString();
      String? title;
      if (serviceId != null) {
        final titles = await _serviceTitlesById({serviceId});
        title = titles[serviceId];
      }
      return SparkOrder.fromMap(row, sparkTitle: title);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> _serviceTitlesById(Set<String> serviceIds) async {
    if (serviceIds.isEmpty) return const {};
    try {
      final rows = await _client.from('spark_services').select('id, title').inFilter('id', serviceIds.toList());
      return {for (final r in (rows as List).cast<Map<String, dynamic>>()) r['id'].toString(): (r['title'] ?? '').toString()};
    } catch (_) {
      return const {};
    }
  }

  Future<String?> _myProfileIdOrNull() async {
    if (_client.auth.currentUser == null) return null;
    try {
      return (await _profileRepository.myProfile()).id;
    } catch (_) {
      return null;
    }
  }
}
