/// Quán của trang đang mở: địa chỉ `/shop/<slug>`. Không phải dạng đó thì null (quán mặc định).
String? shopSlugFromUri(Uri uri) {
  final parts = uri.pathSegments;
  if (parts.length < 2 || parts[0] != 'shop') return null;
  return RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(parts[1])
      ? parts[1]
      : null;
}

/// Mã bàn trong địa chỉ quét từ QR: `/shop/<slug>?ban=<mã>`.
String? tableTokenFromUri(Uri uri) {
  final token = uri.queryParameters['ban'];
  return token != null && RegExp(r'^[a-z0-9]{8,64}$').hasMatch(token)
      ? token
      : null;
}
