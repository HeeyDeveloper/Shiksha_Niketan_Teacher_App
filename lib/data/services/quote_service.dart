import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class QuoteService {
  static const String _quoteKey = 'cached_quote';
  static const String _dateKey = 'quote_date';
  
  static const List<String> _localQuotes = [
    "A Good Day for Learning!",
    "Education is the most powerful weapon which you can use to change the world.",
    "The beautiful thing about learning is that no one can take it away from you.",
    "Knowledge is power. Information is liberating.",
    "The roots of education are bitter, but the fruit is sweet.",
    "Children are not things to be molded, but are people to be unfolded.",
    "Teaching is the one profession that creates all other professions.",
    "An investment in knowledge pays the best interest.",
  ];
  
  final _storage = const FlutterSecureStorage();

  Future<String> getDailyQuote() async {
    // On web, we often face CORS issues with ZenQuotes free tier.
    // We prioritize the local pool for instant, reliable loading on web.
    if (kIsWeb) {
      return '${_getRandomLocalQuote()} - Shiksha Niketan';
    }

    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    
    try {
      // Check cache first
      final cachedDate = await _storage.read(key: _dateKey);
      final cachedQuote = await _storage.read(key: _quoteKey);

      if (cachedDate == today && cachedQuote != null) {
        return cachedQuote; 
      }

      // Fetch from API
      final response = await http.get(Uri.parse('https://zenquotes.io/api/today')).timeout(const Duration(seconds: 3));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        if (data.isNotEmpty) {
          final quote = data[0]['q'] as String;
          // Override author with "Shiksha Niketan" as requested
          final fullQuote = '$quote - Shiksha Niketan';
          
          // Cache it
          await _storage.write(key: _quoteKey, value: fullQuote);
          await _storage.write(key: _dateKey, value: today);
          
          return fullQuote;
        }
      }
    } catch (e) {
      // Fail gracefully to local pool
    }

    return '${_getRandomLocalQuote()} - Shiksha Niketan';
  }

  String _getRandomLocalQuote() {
    final hour = DateTime.now().hour;
    // Use hour as seed to keep it consistent for the same hour but change during the day
    return _localQuotes[hour % _localQuotes.length];
  }
}
