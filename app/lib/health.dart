// Kiểm tra máy chủ: GET {apiBaseUrl}/health (việc 20 trong docs/api.md), đi qua ApiClient (kèm vé).
import 'api_client.dart';

enum ServerStatus { checking, ok, failed }

/// Gọi GET /health, trả về `data.status` (vd: "ok").
/// Lỗi mạng, quá giờ chờ, mã lỗi hay JSON sai đều ném [ApiException].
Future<String> fetchHealthStatus(ApiClient api) async {
  if (await api.get('/health') case {'status': final String status}) {
    return status;
  }
  throw const ApiException.network();
}
