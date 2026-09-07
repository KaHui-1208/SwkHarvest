import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Android Emulator
  // static const String baseUrl = 'http://10.0.2.2:5000/api';
  static const String baseUrl = 'http://localhost:5000/api'; // Localhost for testing on web


  static Future<Map<String, dynamic>> testConnection() async {
    final response = await http.get(
      Uri.parse('$baseUrl/test'),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw Exception(
        'API request failed: ${response.statusCode}',
      );
    }
  }
}