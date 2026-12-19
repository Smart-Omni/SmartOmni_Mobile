import 'dart:math';

import 'package:dio/dio.dart';

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../l10n/l10n.dart';
import '../domain/loyalty_repository.dart';
import '../domain/loyalty_rules.dart';

/// Đọc JSON của `/api/v1/loyalty/*` (BE `develop` @ `ae83b09`, order-service,
/// `dto/loyalty`). Tên trường camelCase như DTO Java (order-service không
/// cấu hình snake_case); `Instant` là chuỗi ISO-8601, `BigDecimal` là số.
abstract final class LoyaltyJson {
  /// `LoyaltyProfileDto`: `{ customerId, tenantId, totalPoints, tier,
  /// nextTier, nextTierThreshold, pointsToNextTier, platforms[],
  /// emailVerified, memberCode, contactConsent }` (3 trường cuối từ BE V39;
  /// thiếu thì `false` / `null`).
  ///
  /// Có `tier` thì hiện đúng tên BE trả (kể cả tên mốc shop tự đặt); thiếu
  /// `tier` thì tính hạng theo `totalPoints`. `nextTier`/`pointsToNextTier`
  /// chỉ dùng khi có `tier`, để các số không lệch nhau.
  static LoyaltySummary summary(
    Object? profile, {
    List<PointEntry> history = const [],
  }) {
    final map = profile is JsonMap ? profile : const <String, dynamic>{};
    final points = Json.asInt(map['totalPoints']) ?? 0;
    final safePoints = points < 0 ? 0 : points;
    final tier = _name(map['tier']);
    final toNext = Json.asInt(map['pointsToNextTier']);
    return LoyaltySummary(
      totalPoints: safePoints,
      history: history,
      backendTierName: tier,
      backendNextTierName: tier == null ? null : _name(map['nextTier']),
      backendPointsToNext: tier == null || toNext == null || toNext < 0
          ? null
          : toNext,
      platforms: platforms(map['platforms']),
      emailVerified: map['emailVerified'] == true,
      memberCode: _name(map['memberCode']),
      contactConsent: map['contactConsent'] == true,
    );
  }

  /// `platforms[]`: `{ platform ("shopee" / "tiktok_shop"), connectionId,
  /// shopName, currentTier, nextTier, nextTierThreshold, pointsToNextTier,
  /// milestones[] }`. Sàn lạ thì bỏ.
  static List<PlatformProgress> platforms(Object? data) => [
    for (final e in (data is List ? data : const []))
      if (e is JsonMap && _platform(e['platform']) != null) progress(e),
  ];

  static Platform? _platform(Object? value) =>
      switch (value?.toString().trim().toLowerCase().replaceAll('-', '_')) {
        'shopee' => Platform.shopee,
        'tiktok_shop' || 'tiktok' => Platform.tiktokShop,
        _ => null,
      };

  static PlatformProgress progress(JsonMap json) {
    final milestones = [
      for (final m
          in (json['milestones'] is List
              ? json['milestones'] as List
              : const []))
        if (m is JsonMap && Json.asInt(m['campaignId']) != null) milestone(m),
    ]..sort((a, b) => a.requiredPoints.compareTo(b.requiredPoints));
    final toNext = Json.asInt(json['pointsToNextTier']) ?? 0;
    return PlatformProgress(
      platform: _platform(json['platform'])!,
      connectionId: Json.asInt(json['connectionId']),
      shopName: _name(json['shopName']),
      currentTier: _name(json['currentTier']),
      nextTier: _name(json['nextTier']),
      nextTierThreshold: Json.asInt(json['nextTierThreshold']),
      pointsToNextTier: toNext < 0 ? 0 : toNext,
      milestones: milestones,
    );
  }

  /// `{ campaignId, name, requiredPoints, discountPercent, reached,
  /// availableQuantity, reward{ requestId, status, code, failureReason } }`.
  static LoyaltyMilestone milestone(JsonMap json) {
    final reward = json['reward'];
    final code = reward is JsonMap ? _name(reward['code']) : null;
    return LoyaltyMilestone(
      campaignId: Json.asInt(json['campaignId'])!,
      name: _name(json['name']) ?? appL10n.milestoneFallback,
      requiredPoints: Json.asInt(json['requiredPoints']) ?? 0,
      discountPercent: Json.asDouble(json['discountPercent']) ?? 0,
      reached: json['reached'] == true,
      availableQuantity: Json.asInt(json['availableQuantity']) ?? 0,
      reward: reward is JsonMap
          ? MilestoneReward(
              requestId: Json.asInt(reward['requestId']),
              status: VoucherIssueStatus.fromBackend(reward['status']),
              code: code,
              failureReason: _name(reward['failureReason']),
            )
          : null,
    );
  }

  /// `LoyaltyRewardRequestDto`: `{ id, tenantId, campaignId, campaignName,
  /// discountPercent, customerId, requestKey, status, code,
  /// externalVoucherId, failureReason, requestedAt, issuedAt, updatedAt }`.
  static ReceivedVoucher voucher(JsonMap json) => ReceivedVoucher(
    id: Json.asInt(json['id']),
    campaignId: Json.asInt(json['campaignId']),
    campaignName: _name(json['campaignName']),
    discountPercent: Json.asDouble(json['discountPercent']),
    status: VoucherIssueStatus.fromBackend(json['status']),
    code: _name(json['code']),
    failureReason: _name(json['failureReason']),
    issuedAt: Json.asDate(json['issuedAt']),
  );

  /// Danh sách `LoyaltyRewardRequestDto`; phần tử không phải object thì bỏ.
  static List<ReceivedVoucher> vouchers(Object? data) => [
    for (final e in (data is List ? data : const []))
      if (e is JsonMap) voucher(e),
  ];

  /// Mã lỗi của `POST /loyalty/me/reward-requests` (`LoyaltyRewardService`).
  static const rewardErrorKinds = {
    'CAMPAIGN_QUOTA_EXHAUSTED': RewardFailureKind.soldOut,
    'REWARD_ALREADY_REQUESTED': RewardFailureKind.alreadyRequested,
    'REWARD_RESERVATION_CONFLICT': RewardFailureKind.alreadyRequested,
    'INSUFFICIENT_LOYALTY_POINTS': RewardFailureKind.notEnoughPoints,
    'CAMPAIGN_INACTIVE': RewardFailureKind.inactive,
    'CAMPAIGN_NOT_FOUND': RewardFailureKind.inactive,
    'CONNECTION_NOT_CONNECTED': RewardFailureKind.disconnected,
  };

  static String? _name(Object? value) {
    final s = value is String ? value.trim() : null;
    return s == null || s.isEmpty ? null : s;
  }

  /// `LoyaltyClaimDto`: `{ id, orderId, customerId, eligibleAmountVnd,
  /// pointsAwarded, claimedAt }`. BE trả mới trước cũ.
  ///
  /// Chưa có mã đơn trên sàn và sàn (lỗi L3): hiện `Đơn #<orderId>`, không
  /// có nhãn sàn. Thiếu `pointsAwarded` thì tính từ `eligibleAmountVnd`.
  static PointEntry claim(JsonMap json) {
    final orderId = Json.asInt(json['orderId']);
    final amount = Json.asDouble(json['eligibleAmountVnd']);
    final points =
        Json.asInt(json['pointsAwarded']) ??
        (amount == null ? 0 : LoyaltyRules.pointsForAmount(amount));
    return PointEntry(
      orderCode: orderId == null
          ? appL10n.orderUnknownCode
          : appL10n.orderInternalId(orderId),
      points: points < 0 ? 0 : points,
      claimedAt: Json.asDate(json['claimedAt']),
      amountPaid: amount,
    );
  }

  /// Danh sách `LoyaltyClaimDto`; phần tử không phải object thì bỏ.
  static List<PointEntry> claims(Object? data) => [
    for (final e in (data is List ? data : const []))
      if (e is JsonMap) claim(e),
  ];

  /// Mã lỗi của `POST /loyalty/claims` (BE `084b908`) → loại lỗi C-30.
  static const claimErrorKinds = {
    'ORDER_NOT_FOUND': ClaimEligibility.notFound,
    'ORDER_NOT_COMPLETED': ClaimEligibility.notCompleted,
    'ORDER_NOT_ELIGIBLE_YET': ClaimEligibility.tooEarly,
    'ORDER_ALREADY_CLAIMED': ClaimEligibility.alreadyClaimed,
    'PLATFORM_REQUIRED': ClaimEligibility.platformRequired,
    'ORDER_SYNCING': ClaimEligibility.syncing,
    'TOO_MANY_CLAIM_ATTEMPTS': ClaimEligibility.tooManyAttempts,
  };

  /// Lỗi claim của BE → [ClaimFailure]; `null` nếu không phải mã đã biết.
  ///
  /// `ORDER_NOT_ELIGIBLE_YET`: BE ghi ngày trong message
  /// ("... (eligible from 2026-12-09)", lịch Việt Nam); đọc thêm các trường
  /// ngày trong body nếu BE trả sau này.
  static ClaimFailure? claimFailure(ApiException e, {Object? body}) {
    final kind = claimErrorKinds[e.code];
    if (kind == null) return null;
    return ClaimFailure(
      kind,
      eligibleFrom: kind == ClaimEligibility.tooEarly
          ? _eligibleDate(body) ?? _dateIn(e.message)
          : null,
    );
  }

  static final _isoDate = RegExp(r'(\d{4})-(\d{2})-(\d{2})');

  static DateTime? _dateIn(String? text) {
    final m = text == null ? null : _isoDate.firstMatch(text);
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  static DateTime? _eligibleDate(Object? body) {
    for (final map in [
      if (body is JsonMap) body,
      if (body is JsonMap && body['data'] is JsonMap) body['data'] as JsonMap,
    ]) {
      for (final key in const [
        'eligibleFrom',
        'eligibleForPointsAt',
        'eligible_for_points_at',
      ]) {
        final v = map[key];
        if (v is String) {
          final d = _dateIn(v);
          if (d != null) return d;
        }
      }
    }
    return null;
  }
}

/// C-20 gọi `/api/v1/loyalty/me`, `/me/claims`, `/me/vouchers`,
/// `POST /me/reward-requests`
/// (chỉ role CUSTOMER). BE lấy tenant từ JWT: tham số `tenantId` của
/// interface bị bỏ qua, không gửi header `X-Tenant-Id`. Token mang cửa hàng
/// đang dùng (đổi bằng switch-shop); token chưa có cửa hàng thì BE trả 403,
/// nên provider không gọi các API này khi chưa có cửa hàng đang xem.
///
/// C-30 claim đơn gọi `POST /loyalty/claims` với mã đơn trên sàn
/// (`platformOrderId` + `platform`, BE `084b908`; L2 đã sửa). BE tự kiểm tra
/// 15 ngày, app không kiểm tra trước.
class LoyaltyRemoteRepository implements LoyaltyRepository {
  LoyaltyRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<LoyaltySummary> getSummary(int tenantId) async {
    // Gọi song song; lỗi request nào trước thì ném lỗi đó.
    final [profile, history] = await Future.wait<Object?>([
      _get(ApiPaths.loyaltyMe, (d) => d),
      _get(ApiPaths.loyaltyMyClaims, LoyaltyJson.claims),
    ], eagerError: true);
    return LoyaltyJson.summary(profile, history: history! as List<PointEntry>);
  }

  @override
  Future<List<ReceivedVoucher>> getVouchers(int tenantId) =>
      _get(ApiPaths.loyaltyMyVouchers, LoyaltyJson.vouchers);

  /// `idempotencyKey` là bắt buộc ở BE: mỗi lần bấm một khóa mới (bấm lại
  /// sau khi lỗi là yêu cầu mới).
  @override
  Future<void> requestReward({
    required int tenantId,
    required int campaignId,
  }) async {
    try {
      await _dio.post<Object?>(
        ApiPaths.loyaltyRewardRequests,
        data: {'campaignId': campaignId, 'idempotencyKey': newIdempotencyKey()},
      );
    } on DioException catch (e) {
      final api = ApiException.fromDio(e);
      if (api.code == EmailNotVerifiedFailure.code) {
        throw const EmailNotVerifiedFailure();
      }
      final kind = LoyaltyJson.rewardErrorKinds[api.code];
      if (kind != null) throw RewardFailure(kind);
      throw api;
    }
  }

  @override
  Future<ClaimResult> claimOrder({
    required int tenantId,
    required Platform platform,
    required String orderCode,
  }) async {
    final code = orderCode.trim();
    final JsonMap dto;
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.loyaltyClaims,
        // BE nhận `shopee` / `tiktok_shop` không phân biệt hoa thường.
        data: {'platformOrderId': code, 'platform': platform.backendValue},
      );
      dto = unwrapResponse<JsonMap>(
        res.data,
        (d) => d is JsonMap ? d : const <String, dynamic>{},
      );
    } on DioException catch (e) {
      final api = ApiException.fromDio(e);
      if (api.code == EmailNotVerifiedFailure.code) {
        throw const EmailNotVerifiedFailure();
      }
      final failure = LoyaltyJson.claimFailure(api, body: e.response?.data);
      if (failure != null) throw failure;
      // Mã lỗi khác (vd. đơn có hoàn trả): câu tiếng Việt chung, giữ mã lỗi.
      if (api.code != null) {
        throw ApiException(
          type: api.type,
          message: appL10n.claimErrGeneric,
          statusCode: api.statusCode,
          code: api.code,
        );
      }
      throw api;
    }

    final amount = Json.asDouble(dto['eligibleAmountVnd']);
    final points =
        Json.asInt(dto['pointsAwarded']) ??
        (amount == null ? 0 : LoyaltyRules.pointsForAmount(amount));
    // Tổng điểm sau claim để hiện "điểm cũ → mới"; lỗi thì chỉ hiện +điểm.
    int? before;
    try {
      final summary = await _get(ApiPaths.loyaltyMe, LoyaltyJson.summary);
      before = summary.totalPoints - points;
      if (before < 0) before = 0;
    } on ApiException {
      before = null;
    }
    return ClaimResult(
      orderCode: code,
      platform: platform,
      amountPaid: amount,
      points: points < 0 ? 0 : points,
      pointsBefore: before,
      claimedAt: Json.asDate(dto['claimedAt']) ?? DateTime.now(),
    );
  }

  @override
  Future<void> sendEmailCode() => _post(ApiPaths.emailVerification);

  @override
  Future<void> confirmEmail(String code) =>
      _post(ApiPaths.emailVerificationConfirm, data: {'code': code.trim()});

  @override
  Future<void> setContactConsent({
    required int tenantId,
    required bool granted,
  }) async {
    try {
      await _dio.put<Object?>(
        ApiPaths.loyaltyConsent,
        data: {'granted': granted},
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> _post(String path, {Object? data}) async {
    try {
      await _dio.post<Object?>(path, data: data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> _get<T>(String path, T Function(Object? data) parse) async {
    try {
      final res = await _dio.get<Object?>(path);
      return unwrapResponse<T>(res.data, parse);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

/// UUID v4 ngẫu nhiên (BE đọc `idempotencyKey` dạng UUID).
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
