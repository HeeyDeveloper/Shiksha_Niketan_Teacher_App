import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service to handle WhatsApp notifications as required by Rule 6.
/// Currently implemented as a diagnostic stub that logs to console
/// and could be extended to use a real API like Twilio or WhatsApp Business API.
class WhatsAppService {
  static final WhatsAppService _instance = WhatsAppService._internal();
  factory WhatsAppService() => _instance;
  WhatsAppService._internal();

  final _supabase = Supabase.instance.client;

  Future<void> sendNotification({
    required String userId,
    required String message,
    String scenario = 'GENERAL_ALERT',
    Map<String, dynamic>? metadata,
  }) async {
    try {
      // Rule 6: Invoke the Server-Side Edge Function (Business Logic Engine)
      final response = await _supabase.functions.invoke(
        'whatsapp-manager',
        body: {
          'scenario': scenario,
          'userId': userId,
          'message': message,
          'metadata': metadata,
        },
      );

      if (response.status != 200) {
        debugPrint('Edge Function Error: ${response.data}');
      } else {
        debugPrint('WhatsApp Edge Function Success: ${response.data}');
      }
    } catch (e) {
      debugPrint('Error triggering WhatsApp Edge Function: $e');
    }
  }

  /// Sends a broadcast to all admins via WhatsApp
  Future<void> broadcastToAdmins({required String message}) async {
    try {
       final admins = await _supabase.from('profiles').select('id').eq('role', 'admin');
       for (var admin in admins) {
         await sendNotification(
           userId: admin['id'], 
           message: message,
           scenario: 'ADMIN_BROADCAST',
         );
       }
    } catch (e) {
      debugPrint('Error broadcasting WhatsApp to admins: $e');
    }
  }
}
