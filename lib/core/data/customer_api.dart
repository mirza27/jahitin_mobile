import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../services/api_service.dart';

class CustomerApi {
  CustomerApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl =>
      dotenv.env['API_URL'] ??
      (throw const ApiException('API_URL tidak ditemukan di .env'));

  /// Mencari data customer berdasarkan nomor telepon melalui API (/customer/phone-search).
  Future<Map<String, dynamic>?> searchCustomerByPhone(
    String phone, {
    String? token,
  }) async {
    final uri = Uri.parse('$_baseUrl/customer/phone-search');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final response = await _client
        .post(
          uri,
          headers: headers,
          body: jsonEncode({'phone': phone}),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final body = response.body.isNotEmpty ? jsonDecode(response.body) : {};
      if (body is Map<String, dynamic>) {
        return body;
      }
      return null;
    }

    if (response.statusCode == 404) {
      return null;
    }

    final body = response.body.isNotEmpty
        ? jsonDecode(response.body) as Map<String, dynamic>
        : <String, dynamic>{};
    final message =
        body['message'] as String? ??
        body['error'] as String? ??
        'Gagal mencari data pelanggan (${response.statusCode})';
    throw ApiException(message, statusCode: response.statusCode);
  }

  Future<Map<String, dynamic>> getUserCustomerContacts() async {
    return {};
  }

  Future<Map<String, dynamic>> syncUserCustomerContacts(
    List<Map<String, String>> contacts,
  ) async {
    return {};
  }
}

final customerApiProvider = Provider<CustomerApi>((ref) {
  return CustomerApi();
});

