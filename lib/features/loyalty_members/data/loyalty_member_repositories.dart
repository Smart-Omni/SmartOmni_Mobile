import 'package:dio/dio.dart';

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../../core/utils/text_fold.dart';
import '../../voucher_requests/data/voucher_request_repositories.dart';
import '../../voucher_requests/domain/voucher_request.dart';
import '../domain/loyalty_member.dart';

String? _text(Object? v) => switch (v?.toString().trim()) {
  final s? when s.isNotEmpty => s,
  _ => null,
};

bool _bool(Object? v) => v == true || v?.toString().toLowerCase() == 'true';

List<JsonMap> _maps(Object? v) => [
  if (v case final List<Object?> l) ...l.whereType<JsonMap>(),
];

LoyaltyMember loyaltyMemberFromJson(JsonMap j) => LoyaltyMember(
  customerId: Json.asInt(j['customerId']) ?? 0,
  memberCode: _text(j['memberCode']),
  fullName: _text(j['fullName']),
  email: _text(j['email']),
  phone: _text(j['phone']),
  emailVerified: _bool(j['emailVerified']),
  contactConsent: _bool(j['contactConsent']),
  joinedAt: Json.asDate(j['joinedAt']),
  totalPoints: Json.asInt(j['totalPoints']) ?? 0,
  tierName: _text(j['tier']),
  claimedOrders: Json.asInt(j['claimedOrders']) ?? 0,
  totalSpent: Json.asDouble(j['totalSpent']) ?? 0,
  lastClaimedAt: Json.asDate(j['lastClaimedAt']),
);

LoyaltyMemberPage loyaltyMemberPageFromJson(JsonMap j) {
  final s = j['summary'] is JsonMap ? j['summary'] as JsonMap : const {};
  final items = [for (final m in _maps(j['content'])) loyaltyMemberFromJson(m)];
  return LoyaltyMemberPage(
    items: items,
    page: Json.asInt(j['page']) ?? 0,
    size: Json.asInt(j['size']) ?? items.length,
    totalElements: Json.asInt(j['totalElements']) ?? items.length,
    totalPages: Json.asInt(j['totalPages']) ?? 1,
    summary: LoyaltyMemberSummary(
      members: Json.asInt(s['members']) ?? 0,
      earned: Json.asInt(s['earned']) ?? 0,
      consented: Json.asInt(s['consented']) ?? 0,
    ),
  );
}

LoyaltyMemberDetail? loyaltyMemberDetailFromJson(JsonMap j) {
  if (j['customer'] case final JsonMap c) {
    return LoyaltyMemberDetail(
      customer: loyaltyMemberFromJson(c),
      orders: [
        for (final o in _maps(j['orders']))
          ClaimedOrder(
            orderId: Json.asInt(o['orderId']),
            platform: rewardPlatform(_text(o['platform'])),
            platformCode: _text(o['platform']),
            platformOrderId: _text(o['platformOrderId']),
            amount: Json.asDouble(o['amount']),
            points: Json.asInt(o['points']) ?? 0,
            claimedAt: Json.asDate(o['claimedAt']),
          ),
      ],
      spendByPlatform: [
        for (final p in _maps(j['spendByPlatform']))
          PlatformSpend(
            platform: rewardPlatform(_text(p['platform'])),
            platformCode: _text(p['platform']),
            orders: Json.asInt(p['orders']) ?? 0,
            amount: Json.asDouble(p['amount']) ?? 0,
          ),
      ],
      vouchers: [
        for (final v in _maps(j['vouchers'])) voucherRequestFromJson(v),
      ],
    );
  }
  return null;
}

class LoyaltyMemberRemoteRepository implements LoyaltyMemberRepository {
  LoyaltyMemberRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<LoyaltyMemberPage> list({
    String query = '',
    bool earned = true,
    int page = 0,
    int size = 20,
  }) async {
    try {
      final res = await _dio.get<Object?>(
        ApiPaths.loyaltyCustomers,
        queryParameters: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          'earned': earned,
          'page': page,
          'size': size,
        },
      );
      return unwrapResponse(
        res.data,
        (d) => d is JsonMap
            ? loyaltyMemberPageFromJson(d)
            : const LoyaltyMemberPage(items: []),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<LoyaltyMemberDetail> detail(int customerId) async {
    try {
      final res = await _dio.get<Object?>(ApiPaths.loyaltyCustomer(customerId));
      final detail = unwrapResponse(
        res.data,
        (d) => d is JsonMap ? loyaltyMemberDetailFromJson(d) : null,
      );
      if (detail == null) {
        throw const ApiException(
          type: ApiErrorType.unknown,
          message: 'Không đọc được thông tin khách hàng.',
        );
      }
      return detail;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

/// Dữ liệu mẫu: liên hệ của khách chưa đồng ý đã che sẵn như BE.
class LoyaltyMemberMockRepository implements LoyaltyMemberRepository {
  LoyaltyMemberMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  List<LoyaltyMember> _all() {
    final now = _clock();
    DateTime ago(int d) => now.subtract(Duration(days: d));
    LoyaltyMember m(
      int id,
      String name,
      String email,
      String? phone, {
      required bool consent,
      bool verified = true,
      int points = 0,
      String tier = 'Standard',
      int orders = 0,
      double spent = 0,
      int? last,
    }) => LoyaltyMember(
      customerId: id,
      memberCode: 'SO${(100000 + id * 37).toString()}',
      fullName: name,
      email: email,
      phone: phone,
      emailVerified: verified,
      contactConsent: consent,
      joinedAt: ago(30 + id % 90),
      totalPoints: points,
      tierName: tier,
      claimedOrders: orders,
      totalSpent: spent,
      lastClaimedAt: last == null ? null : ago(last),
    );
    return [
      m(
        1024,
        'Nguyễn Thu Hà',
        'thuha@gmail.com',
        '0901234567',
        consent: true,
        points: 1620,
        tier: 'Diamond',
        orders: 14,
        spent: 1620000,
        last: 1,
      ),
      m(
        1031,
        'Trần Minh Khoa',
        'k***@gmail.com',
        '09******89',
        consent: false,
        points: 1080,
        tier: 'Platinum',
        orders: 9,
        spent: 1080000,
        last: 2,
      ),
      m(
        987,
        'Lê Hoàng Yến',
        'yenle@yahoo.com',
        null,
        consent: true,
        points: 540,
        tier: 'Gold',
        orders: 5,
        spent: 540000,
        last: 6,
      ),
      m(
        512,
        'Phạm Quốc Bảo',
        'b***@outlook.com',
        '03******12',
        consent: false,
        verified: false,
        points: 120,
        orders: 1,
        spent: 120000,
        last: 20,
      ),
      m(
        2001,
        'Đỗ Mai Anh',
        'm***@gmail.com',
        null,
        consent: false,
        verified: false,
      ),
    ];
  }

  @override
  Future<LoyaltyMemberPage> list({
    String query = '',
    bool earned = true,
    int page = 0,
    int size = 20,
  }) async {
    await MockDelay.short();
    final all = _all();
    final q = foldVietnamese(query.trim());
    final hits = [
      for (final m in all)
        if ((!earned || m.claimedOrders > 0) &&
            (q.isEmpty ||
                foldVietnamese(
                  '${m.fullName} ${m.memberCode} '
                  '${m.contactConsent ? '${m.email} ${m.phone ?? ''}' : ''}',
                ).contains(q)))
          m,
    ];
    final start = page * size;
    return LoyaltyMemberPage(
      items: hits.skip(start).take(size).toList(),
      page: page,
      size: size,
      totalElements: hits.length,
      totalPages: (hits.length + size - 1) ~/ size,
      summary: LoyaltyMemberSummary(
        members: all.length,
        earned: all.where((m) => m.claimedOrders > 0).length,
        consented: all.where((m) => m.contactConsent).length,
      ),
    );
  }

  @override
  Future<LoyaltyMemberDetail> detail(int customerId) async {
    await MockDelay.short();
    final c = _all().firstWhere(
      (m) => m.customerId == customerId,
      orElse: () => throw const ApiException(
        type: ApiErrorType.notFound,
        message: 'Không tìm thấy khách hàng.',
      ),
    );
    final now = _clock();
    final shopee = (c.totalSpent * 0.6).roundToDouble();
    return LoyaltyMemberDetail(
      customer: c,
      spendByPlatform: c.claimedOrders == 0
          ? const []
          : [
              PlatformSpend(
                platform: Platform.shopee,
                platformCode: 'shopee',
                orders: (c.claimedOrders * 0.6).ceil(),
                amount: shopee,
              ),
              PlatformSpend(
                platform: Platform.tiktokShop,
                platformCode: 'tiktok_shop',
                orders: c.claimedOrders - (c.claimedOrders * 0.6).ceil(),
                amount: c.totalSpent - shopee,
              ),
            ],
      orders: [
        for (var i = 0; i < c.claimedOrders.clamp(0, 3); i++)
          ClaimedOrder(
            orderId: c.customerId * 10 + i,
            platform: i.isEven ? Platform.shopee : Platform.tiktokShop,
            platformCode: i.isEven ? 'shopee' : 'tiktok_shop',
            platformOrderId: i.isEven
                ? '2412${c.customerId}0$i'
                : '57800${c.customerId}$i',
            amount: 120000.0 + i * 30000,
            points: 120 + i * 30,
            claimedAt: now.subtract(Duration(days: 1 + i * 4)),
          ),
      ],
      vouchers: [
        if (c.totalPoints >= 500)
          VoucherRequest(
            id: c.customerId,
            campaignName: 'Hạng Vàng – giảm 10%',
            status: RewardStatus.issued,
            statusCode: 'ISSUED',
            platform: Platform.shopee,
            customerId: c.customerId,
            discountPercent: 10,
            code: 'SOVIP${c.customerId}',
            requestedAt: now.subtract(const Duration(days: 3)),
            issuedAt: now.subtract(const Duration(days: 3)),
          ),
      ],
    );
  }
}
