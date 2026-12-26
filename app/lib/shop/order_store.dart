// Khách không đăng nhập: nhớ mã đơn và số điện thoại ngay trên máy để xem lại.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef SavedOrder = ({String code, String phone});

abstract class OrderStore {
  Future<List<SavedOrder>> read();
  Future<void> add(SavedOrder order);
}

class MemoryOrderStore implements OrderStore {
  final List<SavedOrder> orders = [];
  @override
  Future<List<SavedOrder>> read() async => orders;
  @override
  Future<void> add(SavedOrder order) async => orders.insert(0, order);
}

class DeviceOrderStore implements OrderStore {
  DeviceOrderStore({String? shop})
    // Quán đầu tiên giữ khóa cũ để khách không mất đơn đã nhớ.
    : _key = shop == null || shop == 'tam-tam-bong'
          ? 'tambong.orders'
          : 'tambong.orders.$shop';
  final String _key;
  final _storage = const FlutterSecureStorage();

  @override
  Future<List<SavedOrder>> read() async {
    try {
      final list = jsonDecode(await _storage.read(key: _key) ?? '[]') as List;
      return [for (final o in list) (code: o['code'], phone: o['phone'])];
    } catch (_) {
      return []; // bộ nhớ trình duyệt bị chặn hoặc hỏng: vẫn tra đơn bằng tay được
    }
  }

  @override
  Future<void> add(SavedOrder order) async {
    final all = [order, ...await read()].take(20);
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode([
          for (final o in all) {'code': o.code, 'phone': o.phone},
        ]),
      );
    } catch (_) {
      // Không lưu được thì khách vẫn thấy mã đơn trên màn hình.
    }
  }
}
