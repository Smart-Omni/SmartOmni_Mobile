import '../models/platform.dart';

/// Dữ liệu mẫu dùng chung cho các repository mock.
///
/// Khi backend bổ sung API, chỉ cần viết repository remote tương ứng;
/// màn hình không phải sửa.
class MockData {
  const MockData._();

  static final DateTime _now = DateTime.now();

  static DateTime daysAgo(int days, {int hours = 0}) =>
      _now.subtract(Duration(days: days, hours: hours));

  // ---------------------------------------------------------------- Sản phẩm
  /// (productId, tên, mô tả, [ (skuId, skuCode, biến thể, giá) ], urlShopee, urlTiktok)
  static const products =
      <
        (
          int,
          String,
          String,
          List<(int, String, String, double)>,
          String?,
          String?,
        )
      >[
        (
          1,
          'Áo thun cotton basic',
          'Áo thun 100% cotton, form regular, nhiều màu.',
          [
            (101, 'AT-BASIC-TRANG-M', 'Trắng / M', 159000),
            (102, 'AT-BASIC-TRANG-L', 'Trắng / L', 159000),
            (103, 'AT-BASIC-DEN-M', 'Đen / M', 169000),
          ],
          'https://shopee.vn',
          'https://www.tiktok.com/shop',
        ),
        (
          2,
          'Quần jean slim fit',
          'Jean co giãn nhẹ, wash xanh nhạt.',
          [
            (201, 'QJ-SLIM-29', 'Size 29', 389000),
            (202, 'QJ-SLIM-30', 'Size 30', 389000),
            (203, 'QJ-SLIM-31', 'Size 31', 399000),
          ],
          'https://shopee.vn',
          null,
        ),
        (
          3,
          'Túi tote canvas',
          'Túi vải canvas dày, có ngăn trong.',
          [(301, 'TT-CANVAS-BE', 'Màu be', 129000)],
          null,
          'https://www.tiktok.com/shop',
        ),
        (
          4,
          'Mũ lưỡi trai thêu logo',
          'Mũ kaki, khóa kim loại điều chỉnh.',
          [
            (401, 'ML-THEU-DEN', 'Đen', 99000),
            (402, 'ML-THEU-KEM', 'Kem', 99000),
          ],
          'https://shopee.vn',
          'https://www.tiktok.com/shop',
        ),
        (
          5,
          'Khăn bandana họa tiết',
          'Khăn cotton vuông 55 cm, ngừng bán theo mùa.',
          [(501, 'KB-HOATIET-DO', 'Đỏ', 59000)],
          'https://shopee.vn',
          null,
        ),
      ];

  /// Sản phẩm đang ẩn (status HIDDEN).
  static const hiddenProductIds = {5};

  /// Catalog hợp nhất (M-30/M-31): productId -> (danh mục, ảnh asset).
  /// Mũ (4) không có ảnh để thấy ô giữ chỗ.
  static const productCatalogInfo = <int, (String, String?)>{
    1: ('Áo', 'assets/mock/products/ao-thun.png'),
    2: ('Quần', 'assets/mock/products/quan-jean.png'),
    3: ('Túi', 'assets/mock/products/tui-tote.png'),
    4: ('Phụ kiện', null),
    5: ('Phụ kiện', null),
  };

  /// Giá vốn đã nhập của một số SKU (skuId -> giá vốn).
  static const skuCostPrices = <int, double>{
    101: 82000,
    102: 82000,
    201: 210000,
    301: 64000,
  };

  /// SKU chưa liên kết TikTok Shop dù sản phẩm có bán trên đó.
  static const tiktokUnlinkedSkuIds = {103};

  /// skuId -> (tồn thực tế, đang giữ chỗ)
  static final inventory = <int, (int, int)>{
    101: (42, 3),
    102: (4, 1),
    103: (0, 0),
    201: (18, 2),
    202: (25, 0),
    203: (3, 0),
    301: (60, 5),
    401: (12, 0),
    402: (2, 0),
    501: (7, 0),
  };

  // ------------------------------------------------- Đơn để khách claim điểm
  /// Đơn trên sàn mà khách có thể nhập mã để claim.
  /// (mã đơn, sàn, tiền hàng thực trả - không gồm ship/thuế, thời điểm hoàn tất)
  /// Ngày hoàn tất tính lùi từ [now] (đồng hồ của repository, để test cố định).
  static List<(String, Platform, double, DateTime?)> claimableOrdersAt(
    DateTime now,
  ) {
    DateTime ago(int days) => now.subtract(Duration(days: days));
    return [
      ('240920SHOP01', Platform.shopee, 520000, ago(20)),
      ('5779000099998888', Platform.tiktokShop, 1250000, ago(30)),
      ('241008SHOP02', Platform.shopee, 300000, ago(5)), // chưa đủ 15 ngày
      ('241012SHOP03', Platform.shopee, 450000, null), // chưa hoàn tất
    ];
  }
}
