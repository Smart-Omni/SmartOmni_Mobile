import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Cửa hàng khách dùng gần nhất trên máy, gắn với email của khách: chỉ gửi
/// lại khi đăng nhập đúng email đó (tài khoản Tenant Admin / Manager đăng
/// nhập trên cùng máy không bị gửi nhầm subdomain của khách).
class LastShop {
  const LastShop({required this.email, required this.subdomain});

  /// Email đã chuẩn hóa (bỏ khoảng trắng, chữ thường).
  final String email;
  final String subdomain;

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  /// Subdomain gửi kèm khi [email] đăng nhập; `null` nếu email khác.
  String? subdomainFor(String email) =>
      normalizeEmail(email) == this.email ? subdomain : null;
}

/// Key `last_shop_subdomain`: `{ email, subdomain }`.
abstract class LastShopStorage {
  Future<LastShop?> read();
  Future<void> write(LastShop shop);
  Future<void> clear();
}

class SecureLastShopStorage implements LastShopStorage {
  SecureLastShopStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'last_shop_subdomain';
  final FlutterSecureStorage _storage;

  @override
  Future<LastShop?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final email = json['email'];
      final subdomain = json['subdomain'];
      if (email is! String || subdomain is! String) return null;
      return LastShop(email: email, subdomain: subdomain);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(LastShop shop) => _storage.write(
    key: _key,
    value: jsonEncode({'email': shop.email, 'subdomain': shop.subdomain}),
  );

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Bản lưu trong bộ nhớ, dùng cho test.
class InMemoryLastShopStorage implements LastShopStorage {
  InMemoryLastShopStorage([this.value]);

  LastShop? value;

  @override
  Future<LastShop?> read() async => value;

  @override
  Future<void> write(LastShop shop) async => value = shop;

  @override
  Future<void> clear() async => value = null;
}

final lastShopStorageProvider = Provider<LastShopStorage>(
  (ref) => SecureLastShopStorage(),
);
