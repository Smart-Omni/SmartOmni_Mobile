/// Subdomain hợp lệ của cửa hàng trong link QR.
final _subdomain = RegExp(r'^[a-z0-9-]{3,30}$');

/// Subdomain của hệ thống, không phải cửa hàng.
const reservedSubdomains = {
  'admin',
  'api',
  'auth',
  'app',
  'www',
  'static',
  'mail',
};

/// Domain gốc của link cửa hàng khi `apiBaseUrl` không phải tên miền (bản dev
/// trỏ `10.0.2.2`, `localhost`).
const defaultShopLinkDomain = 'smartomni.ap.vn';

/// Domain gốc để đọc link QR: host của [apiBaseUrl]; host là IP hoặc
/// `localhost` thì dùng [defaultShopLinkDomain].
String shopLinkDomainFor(String apiBaseUrl) {
  final host = Uri.tryParse(apiBaseUrl)?.host.toLowerCase() ?? '';
  final isIp = RegExp(r'^[\d.]+$').hasMatch(host) || host.contains(':');
  if (host.isEmpty || isIp || !host.contains('.')) {
    return defaultShopLinkDomain;
  }
  return host;
}

/// Đọc subdomain cửa hàng từ link QR, `null` nếu không phải link cửa hàng
/// SmartOmni.
///
/// Nhận `https://<sub>.<baseDomain>/auth/register/customer` (thẻ QR trong
/// gói hàng) và `https://<sub>.<baseDomain>/...` (QR trang cửa hàng ở Cài đặt
/// cửa hàng trên web). Chỉ `http`/`https`; subdomain một cấp, khớp
/// `^[a-z0-9-]{3,30}$`, không thuộc [reservedSubdomains].
String? parseShopLink(String raw, {required String baseDomain}) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }
  final host = uri.host.toLowerCase();
  final base = baseDomain.trim().toLowerCase();
  if (base.isEmpty || !host.endsWith('.$base')) return null;
  final sub = host.substring(0, host.length - base.length - 1);
  if (!_subdomain.hasMatch(sub) || reservedSubdomains.contains(sub)) {
    return null;
  }
  return sub;
}
