import '../../../core/mock/mock_data.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/mock_delay.dart';
import '../../../l10n/l10n.dart';
import '../../auth/data/auth_mock_repository.dart';
import '../domain/loyalty_repository.dart';
import '../domain/loyalty_rules.dart';

/// Mock theo cửa hàng, khớp số điểm với C-00: Shop Demo (1) 620 điểm, mốc
/// cho cả hai sàn; Hoa Mộc (2) 120 điểm, chỉ Shopee có mốc; cửa hàng khác
/// chưa có gì. Shop Demo có thêm một mã của mốc đã đóng. Đơn claim được
/// (`MockData.claimableOrdersAt`) thuộc Shop Demo.
class LoyaltyMockRepository implements LoyaltyRepository {
  /// [demoData] = false cho tài khoản đăng ký mới: chưa có điểm, chưa có mốc.
  ///
  /// [emailVerified] = false: khách chưa xác minh email, claim và nhận
  /// voucher bị chặn như BE (`EMAIL_NOT_VERIFIED`) tới khi nhập đúng
  /// [MockAccounts.otp].
  LoyaltyMockRepository({
    DateTime Function()? clock,
    bool demoData = true,
    bool emailVerified = true,
  }) : _clock = clock ?? DateTime.now,
       _emailVerified = emailVerified {
    if (!demoData) return;
    final now = _clock();
    _history.addAll({
      1: [
        PointEntry(
          orderCode: '240815SHOP09',
          platform: Platform.tiktokShop,
          points: 100,
          claimedAt: now.subtract(const Duration(days: 45)),
        ),
        PointEntry(
          orderCode: '240905SHOP11',
          platform: Platform.shopee,
          points: 520,
          claimedAt: now.subtract(const Duration(days: 10)),
        ),
      ],
      2: [
        PointEntry(
          orderCode: '240930HM0007',
          platform: Platform.shopee,
          points: 120,
          claimedAt: now.subtract(const Duration(days: 18)),
        ),
      ],
    });
    _milestones[1] = {
      Platform.shopee: [
        _m(101, 'Gold', 500, 10, 12),
        _m(102, 'Platinum', 1000, 20, 8),
        _m(103, 'Diamond', 1500, 30, 5),
      ],
      // Mốc Gold của TikTok đã hết voucher (để xem "Đã hết voucher").
      Platform.tiktokShop: [
        _m(201, 'Gold', 500, 10, 0),
        _m(202, 'Platinum', 1000, 20, 10),
      ],
    };
    // Mã của một mốc shop đã đóng: vẫn xem lại được ở "Voucher đã nhận".
    _closedVouchers[1] = [
      ReceivedVoucher(
        id: 1,
        campaignId: 90,
        campaignName: 'Tri ân 11/11',
        discountPercent: 15,
        status: VoucherIssueStatus.issued,
        code: 'SOTRIAN15',
        issuedAt: now.subtract(const Duration(days: 18)),
      ),
    ];
    // Hoa Mộc chỉ đặt mốc cho Shopee.
    _milestones[2] = {
      Platform.shopee: [_m(301, 'Gold', 500, 10, 20)],
    };
  }

  static ({int id, String name, int points, double pct, int left}) _m(
    int id,
    String name,
    int points,
    double pct,
    int left,
  ) => (id: id, name: name, points: points, pct: pct, left: left);

  final DateTime Function() _clock;
  bool _emailVerified;
  bool _codeSent = false;

  /// Đồng ý cho cửa hàng xem email/SĐT, theo cửa hàng.
  final Map<int, bool> _consent = {};

  /// Lịch sử cộng điểm theo cửa hàng, cũ trước mới sau.
  final Map<int, List<PointEntry>> _history = {};

  /// Mốc theo sàn của từng cửa hàng.
  final Map<
    int,
    Map<
      Platform,
      List<({int id, String name, int points, double pct, int left})>
    >
  >
  _milestones = {};

  /// Yêu cầu nhận voucher theo campaign: lần đọc [getSummary] đầu tiên sau
  /// khi bấm vẫn `pending`, lần sau thành `issued` (giống BE phát bất đồng
  /// bộ).
  final Map<int, MilestoneReward> _rewards = {};
  final Set<int> _seenPending = {};

  /// Voucher của mốc đã đóng (không còn trong [_milestones]).
  final Map<int, List<ReceivedVoucher>> _closedVouchers = {};

  @override
  Future<List<ReceivedVoucher>> getVouchers(int tenantId) async {
    await MockDelay.short();
    final milestones = (_milestones[tenantId] ?? const {}).values.expand(
      (l) => l,
    );
    return [
      for (final m in milestones)
        if (_rewards[m.id] case final r?)
          ReceivedVoucher(
            id: r.requestId,
            campaignId: m.id,
            campaignName: m.name,
            discountPercent: m.pct,
            status: r.status,
            code: r.code,
            failureReason: r.failureReason,
          ),
      ...?_closedVouchers[tenantId],
    ];
  }

  /// Khóa claim sau [_maxFailures] lần sai liên tiếp, trong [_lockFor].
  /// shortcut: ngưỡng thật do backend quyết định (REQUIREMENTS CUS-5).
  static const _maxFailures = 5;
  static const _lockFor = Duration(minutes: 30);
  final Map<int, int> _failures = {};
  final Map<int, DateTime> _lockedUntil = {};

  @override
  Future<LoyaltySummary> getSummary(int tenantId) async {
    await MockDelay.short();
    final history = _history[tenantId] ?? const <PointEntry>[];
    final points = _total(tenantId);
    return LoyaltySummary(
      totalPoints: points,
      history: List.unmodifiable(history.reversed),
      emailVerified: _emailVerified,
      memberCode: 'SO${tenantId.toString().padLeft(4, '0')}0042',
      contactConsent: _consent[tenantId] ?? false,
      platforms: [
        for (final MapEntry(key: platform, value: list)
            in (_milestones[tenantId] ?? const {}).entries)
          _progress(platform, list, points),
      ],
    );
  }

  PlatformProgress _progress(
    Platform platform,
    List<({int id, String name, int points, double pct, int left})> list,
    int points,
  ) {
    final milestones = [
      for (final m in list)
        LoyaltyMilestone(
          campaignId: m.id,
          name: m.name,
          requiredPoints: m.points,
          discountPercent: m.pct,
          reached: points >= m.points,
          availableQuantity: m.left,
          reward: _rewardFor(m.id),
        ),
    ];
    final reached = milestones.where((m) => m.reached).lastOrNull;
    final next = milestones.where((m) => !m.reached).firstOrNull;
    return PlatformProgress(
      platform: platform,
      shopName: 'Shop Demo',
      currentTier: reached?.name,
      nextTier: next?.name,
      nextTierThreshold: next?.requiredPoints,
      pointsToNextTier: next == null ? 0 : next.requiredPoints - points,
      milestones: milestones,
    );
  }

  MilestoneReward? _rewardFor(int campaignId) {
    final r = _rewards[campaignId];
    if (r == null || r.status != VoucherIssueStatus.pending) return r;
    if (_seenPending.add(campaignId)) return r;
    return _rewards[campaignId] = MilestoneReward(
      requestId: r.requestId,
      status: VoucherIssueStatus.issued,
      code: 'SO${campaignId}X7',
    );
  }

  @override
  Future<void> requestReward({
    required int tenantId,
    required int campaignId,
  }) async {
    await MockDelay.short();
    if (!_emailVerified) throw const EmailNotVerifiedFailure();
    final m = (_milestones[tenantId] ?? const {}).values
        .expand((l) => l)
        .where((m) => m.id == campaignId)
        .firstOrNull;
    if (m == null) throw const RewardFailure(RewardFailureKind.inactive);
    if (m.left <= 0) throw const RewardFailure(RewardFailureKind.soldOut);
    if (_total(tenantId) < m.points) {
      throw const RewardFailure(RewardFailureKind.notEnoughPoints);
    }
    final status = _rewards[campaignId]?.status;
    if (status == VoucherIssueStatus.pending ||
        status == VoucherIssueStatus.issued) {
      throw const RewardFailure(RewardFailureKind.alreadyRequested);
    }
    _seenPending.remove(campaignId);
    _rewards[campaignId] = MilestoneReward(
      requestId: campaignId * 10,
      status: VoucherIssueStatus.pending,
    );
  }

  int _total(int tenantId) => (_history[tenantId] ?? const <PointEntry>[])
      .fold<int>(0, (s, e) => s + e.points);

  @override
  Future<ClaimResult> claimOrder({
    required int tenantId,
    required Platform platform,
    required String orderCode,
  }) async {
    await MockDelay.short();
    if (!_emailVerified) throw const EmailNotVerifiedFailure();
    final now = _clock();
    final lockedUntil = _lockedUntil[tenantId];
    if (lockedUntil != null && now.isBefore(lockedUntil)) {
      throw ClaimFailure(
        ClaimEligibility.tooManyAttempts,
        retryAfter: lockedUntil.difference(now),
      );
    }

    final code = orderCode.trim().toUpperCase();
    final match = tenantId != 1
        ? null
        : MockData.claimableOrdersAt(now)
              .where((o) => o.$1.toUpperCase() == code && o.$2 == platform)
              .firstOrNull;
    final claimed = (_history[tenantId] ?? const <PointEntry>[])
        .where((e) => e.orderCode == code)
        .firstOrNull;

    final eligibility = match == null
        ? ClaimEligibility.notFound
        : LoyaltyRules.checkEligibility(
            completedAt: match.$4,
            alreadyClaimed: claimed != null,
            now: now,
          );

    if (eligibility != ClaimEligibility.eligible) {
      final failures = (_failures[tenantId] ?? 0) + 1;
      _failures[tenantId] = failures;
      // Đủ số lần sai: khóa và đếm lại từ đầu sau khi hết khóa.
      if (failures >= _maxFailures) {
        _lockedUntil[tenantId] = now.add(_lockFor);
        _failures.remove(tenantId);
      }
      throw ClaimFailure(
        eligibility,
        completedAt: match?.$4,
        claimedAt: claimed?.claimedAt,
      );
    }

    _failures.remove(tenantId);
    final before = _total(tenantId);
    final points = LoyaltyRules.pointsForAmount(match!.$3);
    (_history[tenantId] ??= []).add(
      PointEntry(
        orderCode: code,
        platform: platform,
        points: points,
        claimedAt: now,
      ),
    );
    return ClaimResult(
      orderCode: code,
      platform: platform,
      amountPaid: match.$3,
      points: points,
      pointsBefore: before,
      claimedAt: now,
    );
  }

  @override
  Future<void> sendEmailCode() async {
    await MockDelay.short();
    _codeSent = true;
  }

  @override
  Future<void> confirmEmail(String code) async {
    await MockDelay.short();
    if (!_codeSent || code.trim() != MockAccounts.otp) {
      throw ApiException(
        type: ApiErrorType.validation,
        message: appL10n.emailVerifyWrongCode,
        statusCode: 400,
      );
    }
    _emailVerified = true;
  }

  @override
  Future<void> setContactConsent({
    required int tenantId,
    required bool granted,
  }) async {
    await MockDelay.short();
    _consent[tenantId] = granted;
  }
}
