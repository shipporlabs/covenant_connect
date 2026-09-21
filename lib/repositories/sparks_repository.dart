import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/spark.dart';

/// Backs the Sparks marketplace screens against assumed `sparks` and
/// `spark_orders` tables — see Spark's doc comment for why these aren't
/// treated as confirmed. Checkout itself goes through PublicApiClient in
/// SendSparkScreen, not this repository, mirroring the membership
/// checkout pattern.
class SparksRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<Spark>> fetchAll({String? category}) async {
    var query = _client.from('sparks').select();
    if (category != null && category != 'All') {
      query = query.eq('category', category);
    }
    final rows = await query.order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>().map(Spark.fromMap).toList();
  }

  Future<Spark> sparkDetails(String sparkId) async {
    final row = await _client.from('sparks').select().eq('id', sparkId).single();
    return Spark.fromMap(Map<String, dynamic>.from(row));
  }

  Future<List<SparkOrder>> myOrders() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rows = await _client
          .from('spark_orders')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      return (rows as List).cast<Map<String, dynamic>>().map(SparkOrder.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<SparkOrder?> orderDetails(String orderId) async {
    try {
      final row = await _client.from('spark_orders').select().eq('id', orderId).single();
      return SparkOrder.fromMap(Map<String, dynamic>.from(row));
    } catch (_) {
      return null;
    }
  }
}
