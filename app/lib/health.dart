// Kiểm tra máy chủ: GET {apiBaseUrl}/health (việc 20 trong docs/api.md).
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

enum ServerStatus { checking, ok, failed }

/// Gọi GET {apiBaseUrl}/health, trả về `data.status` (vd: "ok").
/// Lỗi mạng, quá [apiTimeout], mã khác 200 hay JSON sai đều ném lỗi.
Future<String> fetchHealthStatus(http.Client client) async {
  final response = await client
      .get(Uri.parse('$apiBaseUrl/health'))
      .timeout(apiTimeout);
  if (response.statusCode != 200) {
    throw http.ClientException('Máy chủ trả mã ${response.statusCode}');
  }
  if (jsonDecode(response.body) case {
    'data': {'status': final String status},
  }) {
    return status;
  }
  throw const FormatException('Thiếu data.status trong phản hồi');
}
