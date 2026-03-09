import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';

class QuoteService {
  static const String _quoteKey = 'cached_quote';
  static const String _dateKey = 'quote_date';
  static const String _fallback = "A Good Day for Learning!";
  
  final _storage = const FlutterSecureStorage();

  Future<String> getDailyQuote() async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    
    try {
      // Check cache first
      final cachedDate = await _storage.read(key: _dateKey);
      final cachedQuote = await _storage.read(key: _quoteKey);

      if (cachedDate == today && cachedQuote != null) {
        // Commented out temporarily to force a fresh fetch
        // return cachedQuote; 
      }

      // Fetch from API
      final response = await http.get(Uri.parse('https://zenquotes.io/api/today'));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        if (data.isNotEmpty) {
          final quote = data[0]['q'] as String;
          final fullQuote = '$quote - Shiksha Niketan';
          
          // Cache it
          await _storage.write(key: _quoteKey, value: fullQuote);
          await _storage.write(key: _dateKey, value: today);
          
          return fullQuote;
        }
      }
    } catch (e) {
      // Silently fail and use fallback
    }

    return _fallback;
  }
}
