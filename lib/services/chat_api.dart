import 'dart:io';
import 'package:http/http.dart' as http;
import 'dart:convert';

class ChatApi {
  static String get baseUrl {
    if (Platform.isAndroid) return 'http://10.0.2.2:5000';
    return 'http://localhost:5000';
  }

  static Future<String> send(String message) async {
    try {
      final resp = await http.post(
        Uri.parse('$baseUrl/reply'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'message': message}),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        final reply = data['reply'];
        if (reply is String) return reply;
      }
      return 'Service unavailable';
    } catch (_) {
      return 'Service unavailable';
    }
  }
}

