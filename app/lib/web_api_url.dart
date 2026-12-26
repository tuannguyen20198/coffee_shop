// Địa chỉ API cho hai app của quán cơm (quầy và khách đặt món).
import 'package:flutter/foundation.dart' show kIsWeb;

import 'config.dart';

/// Bản web do chính server phục vụ: không khai API_BASE_URL thì gọi cùng địa chỉ.
String webAwareApiUrl() => kIsWeb && !const bool.hasEnvironment('API_BASE_URL')
    ? '${Uri.base.origin}/api/v1'
    : apiBaseUrl;
