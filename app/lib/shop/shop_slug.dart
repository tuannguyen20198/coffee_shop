/// Quán của trang đang mở: địa chỉ `/shop/<slug>`. Không phải dạng đó thì null (quán mặc định).
String? shopSlugFromUri(Uri uri) {
  final parts = uri.pathSegments;
  if (parts.length < 2 || parts[0] != 'shop') return null;
  return RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(parts[1])
      ? parts[1]
      : null;
}
