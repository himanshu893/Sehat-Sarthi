import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

class GraphService {
  static const String _key = 'graph_data';

  static Future<Map<String, List<Map<String, dynamic>>>> _loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final String? jsonStr = prefs.getString(_key);
    if (jsonStr == null) return {};
    final Map<String, dynamic> decoded = json.decode(jsonStr) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, List<Map<String, dynamic>>.from((v as List).map((e) => Map<String, dynamic>.from(e)))));
  }

  static Future<void> _saveAll(Map<String, List<Map<String, dynamic>>> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, json.encode(data));
  }

  static Future<void> addSample(String type, {double? value}) async {
    final data = await _loadAll();
    final list = data[type] ?? <Map<String, dynamic>>[];
    final double finalValue = value ?? _randomForType(type);
    final String date = DateTime.now().toIso8601String();
    list.add({'date': date, 'value': finalValue});
    data[type] = list;
    await _saveAll(data);
  }

  static Future<List<Map<String, dynamic>>> getSeries(String type) async {
    final data = await _loadAll();
    return data[type] ?? <Map<String, dynamic>>[];
  }

  static double _randomForType(String type) {
    final rng = Random();
    if (type == 'Hemoglobin') {
      return 11.0 + rng.nextDouble() * (16.0 - 11.0);
    }
    if (type == 'Blood Sugar') {
      return 80.0 + rng.nextDouble() * (120.0 - 80.0);
    }
    return 0.0 + rng.nextDouble() * 100.0;
  }
}
