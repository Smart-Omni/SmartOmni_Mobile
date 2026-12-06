import '../../../core/models/platform.dart';
import '../../../core/network/api_response.dart';
import '../../../l10n/l10n.dart';

/// Một chỗ mua trên sàn (`PublicStorefrontProductDto.Offer`, BE `ae83b09`).
class StorefrontOffer {
  const StorefrontOffer({
    required this.platform,
    this.price,
    this.currency = 'VND',
    required this.available,
    this.url,
  });

  final Platform platform;

  /// `null` khi BE không trả (hiện "—", không coi là 0).
  final double? price;
  final String currency;

  /// Còn hàng (BE chỉ trả đúng/sai, không có số lượng).
  final bool available;

  /// Link sản phẩm trên sàn (chỉ http/https); `null` = BE không dựng được.
  final String? url;

  /// Bấm "Mua trên …" được: còn hàng và có link.
  bool get canBuy => available && url != null;

  /// `null` khi sàn lạ (bỏ offer đó).
  static StorefrontOffer? tryFromJson(JsonMap json) {
    final platform = switch (json['platform']
        ?.toString()
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')) {
      'shopee' => Platform.shopee,
      'tiktok_shop' || 'tiktok' => Platform.tiktokShop,
      _ => null,
    };
    if (platform == null) return null;
    final url = json['url']?.toString().trim();
    final uri = url == null ? null : Uri.tryParse(url);
    final currency = json['currency']?.toString().trim();
    return StorefrontOffer(
      platform: platform,
      price: Json.asDouble(json['price']),
      currency: currency == null || currency.isEmpty ? 'VND' : currency,
      available: json['available'] == true,
      // Chỉ mở link http/https (BE cũng lọc, app kiểm tra lại).
      url: uri != null && (uri.scheme == 'https' || uri.scheme == 'http')
          ? url
          : null,
    );
  }
}

/// Một biến thể (SKU) và các sàn đang bán nó.
class StorefrontVariant {
  const StorefrontVariant({
    required this.id,
    required this.name,
    this.offers = const [],
  });

  final int id;

  /// BE ghi "Standard" khi SKU không có tên biến thể.
  final String name;
  final List<StorefrontOffer> offers;

  StorefrontOffer? offerOn(Platform p) =>
      offers.where((o) => o.platform == p).firstOrNull;

  bool get inStock => offers.any((o) => o.available);

  /// Giá thấp nhất của biến thể trên các sàn.
  double? get minPrice => _min([for (final o in offers) ?o.price]);

  factory StorefrontVariant.fromJson(JsonMap json) => StorefrontVariant(
    id: Json.asInt(json['id']) ?? 0,
    name: _text(json['variantName']) ?? 'Standard',
    offers: [
      for (final e
          in (json['offers'] is List ? json['offers'] as List : const []))
        if (e is JsonMap) ?StorefrontOffer.tryFromJson(e),
    ],
  );
}

/// Sản phẩm công khai của cửa hàng (`PublicStorefrontProductDto`): chỉ có
/// tên, mô tả, ảnh, biến thể và offer; không có giá gốc, mã SKU, số tồn.
class StorefrontProduct {
  const StorefrontProduct({
    required this.id,
    required this.name,
    this.description,
    this.imageUrl,
    this.variants = const [],
  });

  final int id;
  final String name;
  final String? description;

  /// `null` khi shop chưa có ảnh (hiện ô placeholder).
  final String? imageUrl;
  final List<StorefrontVariant> variants;

  List<StorefrontOffer> get _offers => [for (final v in variants) ...v.offers];

  /// Còn hàng khi ít nhất một offer còn hàng. Hết hàng vẫn hiện (BE vẫn trả).
  bool get inStock => _offers.any((o) => o.available);

  double? get minPrice => _min([for (final o in _offers) ?o.price]);
  double? get maxPrice => _max([for (final o in _offers) ?o.price]);

  /// Các sàn có bán (theo thứ tự [Platform.values]).
  List<Platform> get platforms => [
    for (final p in Platform.values)
      if (_offers.any((o) => o.platform == p)) p,
  ];

  /// Biến thể mặc định ở C-11: biến thể đầu tiên còn hàng, không có thì
  /// biến thể đầu.
  StorefrontVariant? get defaultVariant =>
      variants.where((v) => v.inStock).firstOrNull ?? variants.firstOrNull;

  factory StorefrontProduct.fromJson(JsonMap json) => StorefrontProduct(
    id: Json.asInt(json['id']) ?? 0,
    name: _text(json['name']) ?? appL10n.productFallbackName,
    description: _text(json['description']),
    imageUrl: _httpUrl(json['imageUrl']),
    variants: [
      for (final e
          in (json['variants'] is List ? json['variants'] as List : const []))
        if (e is JsonMap) StorefrontVariant.fromJson(e),
    ],
  );
}

String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

String? _httpUrl(Object? v) {
  final s = _text(v);
  final uri = s == null ? null : Uri.tryParse(s);
  return uri != null && (uri.scheme == 'https' || uri.scheme == 'http')
      ? s
      : null;
}

double? _min(List<double> v) =>
    v.isEmpty ? null : v.reduce((a, b) => a < b ? a : b);

double? _max(List<double> v) =>
    v.isEmpty ? null : v.reduce((a, b) => a > b ? a : b);

/// C-10 / C-11 của khách: catalog công khai của **một** cửa hàng theo
/// subdomain (BE `PublicStorefrontController`, không cần đăng nhập).
abstract class StorefrontRepository {
  /// `GET /api/v1/products/public/by-subdomain/{subdomain}?page&size`: trang
  /// sản phẩm đang bán (đã có ít nhất một offer), mới trước cũ.
  Future<PageResult<StorefrontProduct>> listProducts(
    String subdomain, {
    int page = 0,
    int size = storefrontPageSize,
  });

  /// `GET …/{subdomain}/{productId}`. Không có (sản phẩm ẩn / của cửa hàng
  /// khác / hết offer) thì ném `ApiException` loại `notFound`.
  Future<StorefrontProduct> getProduct(String subdomain, int productId);
}

/// BE mặc định 20, tối đa 50.
const storefrontPageSize = 20;
