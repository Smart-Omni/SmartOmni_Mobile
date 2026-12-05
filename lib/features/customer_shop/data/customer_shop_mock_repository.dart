import '../../../core/auth/session.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/mock_delay.dart';
import '../../auth/data/auth_mock_repository.dart';
import '../../loyalty/domain/loyalty_rules.dart';
import '../domain/customer_shop.dart';
import '../../../l10n/l10n.dart';

/// Mock: khách demo đã tham gia 2 cửa hàng; còn 1 mã ("bepxinh") để thử
/// tham gia thêm. Tài khoản đăng ký mới ([joinedCodes]) chỉ có cửa hàng đã
/// chọn khi đăng ký, 0 điểm.
class CustomerShopMockRepository implements CustomerShopRepository {
  CustomerShopMockRepository({List<String>? joinedCodes})
    : _joined = [
        for (final s in all)
          if (joinedCodes == null
              ? _demoPoints.containsKey(s.code)
              : joinedCodes.contains(s.code))
            _shop(s, joinedCodes == null ? _demoPoints[s.code]! : 0),
      ];

  final List<CustomerShop> _joined;

  /// Cửa hàng khách demo đã tham gia -> điểm.
  static const _demoPoints = {'shopdemo': 620, 'hoamoc': 120};

  static CustomerShop _shop(ShopPreview p, int points) => CustomerShop(
    tenantId: p.tenantId!,
    code: p.code,
    name: p.name,
    logoUrl: p.logoUrl,
    points: points,
    // Mock không có mốc riêng của cửa hàng: tính hạng theo điểm.
    tierName: LoyaltyRules.tierFor(points).label,
  );

  /// Mọi cửa hàng có trên hệ thống (xem trước được bằng mã).
  static const all = [
    ShopPreview(tenantId: 1, code: 'shopdemo', name: 'Shop Demo'),
    ShopPreview(tenantId: 2, code: 'hoamoc', name: 'Hoa Mộc Cosmetics'),
    ShopPreview(tenantId: 3, code: 'bepxinh', name: 'Bếp Xinh'),
  ];

  @override
  Future<List<CustomerShop>> listMyShops() async {
    await MockDelay.short();
    return List.unmodifiable(_joined);
  }

  @override
  Future<ShopPreview> previewShop(String code) async {
    await MockDelay.short();
    final c = normalizeShopCode(code);
    return all.firstWhere(
      (s) => s.code == c,
      orElse: () => throw ApiException(
        type: ApiErrorType.notFound,
        message: appL10n.registerErrShopNotFound,
        statusCode: 404,
        code: 'STORE_NOT_FOUND',
      ),
    );
  }

  @override
  Future<Session> switchShop(String code, {required Session current}) async {
    final preview = await previewShop(code);
    // Giống BE: chưa là thành viên thì tạo membership (0 điểm).
    if (!hasJoined(_joined, preview.code)) _joined.add(_shop(preview, 0));
    return mockSession(
      userId: current.userId,
      role: 'CUSTOMER',
      tenantId: preview.tenantId,
      subdomain: preview.code,
      email: current.email ?? '',
      now: DateTime.now(),
    );
  }
}
