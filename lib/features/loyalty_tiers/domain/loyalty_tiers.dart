import '../../../core/models/platform.dart';
import '../../../core/network/api_response.dart';

/// Một mốc hạng của một sàn (`LoyaltyTierSetupDto.Tier`, BE `ae83b09`). Mỗi
/// mốc là một campaign của kết nối đó; khách đạt mốc bấm nhận voucher, không
/// trừ điểm.
class TierConfig {
  const TierConfig({
    this.campaignId,
    required this.name,
    required this.requiredPoints,
    required this.discountPercent,
    this.tiktokBatchTitle,
    this.quantity,
    this.availableQuantity,
    this.endsAt,
  });

  /// `null` = mốc mới (BE tạo campaign khi lưu).
  final int? campaignId;
  final String name;
  final int requiredPoints;
  final double discountPercent;

  /// TikTok: tiêu đề **đúng** của lô mã trên Seller Center mà mốc phát mã.
  final String? tiktokBatchTitle;
  final int? quantity;
  final int? availableQuantity;
  final DateTime? endsAt;

  factory TierConfig.fromJson(JsonMap json) => TierConfig(
    campaignId: Json.asInt(json['campaignId']),
    name: Json.asString(json['name'])?.trim() ?? '',
    requiredPoints: Json.asInt(json['requiredPoints']) ?? 0,
    discountPercent: Json.asDouble(json['discountPercent']) ?? 0,
    tiktokBatchTitle: _blankToNull(json['tiktokBatchTitle']),
    quantity: Json.asInt(json['quantity']),
    availableQuantity: Json.asInt(json['availableQuantity']),
    endsAt: DateTime.tryParse(json['endsAt']?.toString() ?? ''),
  );

  /// Body một mốc của `PUT /loyalty/tiers`: BE chỉ đọc 5 trường này
  /// (số lượng, hạn do BE đặt; TikTok lấy theo lô mã).
  JsonMap toJson(Platform platform) => {
    'campaignId': ?campaignId,
    'name': name,
    'requiredPoints': requiredPoints,
    // Luôn là số nguyên (đã kiểm tra), gửi int để BE không thấy "10.0".
    'discountPercent': discountPercent.round(),
    if (platform == Platform.tiktokShop) 'tiktokBatchTitle': tiktokBatchTitle,
  };
}

String? _blankToNull(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

/// Mốc của một shop đang kết nối (`LoyaltyTierSetupDto`).
class TierSetup {
  const TierSetup({
    required this.connectionId,
    required this.platform,
    this.shopName,
    this.provisioningMode,
    this.tiers = const [],
    this.suggested = const [],
  });

  final int connectionId;
  final Platform platform;
  final String? shopName;

  /// `api` (Shopee: SmartOmni tạo voucher) hoặc `import` (TikTok: phát mã
  /// của lô đã tạo sẵn trên Seller Center).
  final String? provisioningMode;
  final List<TierConfig> tiers;
  final List<TierConfig> suggested;

  /// `null` khi BE trả sàn lạ (bỏ khỏi danh sách).
  static TierSetup? tryFromJson(JsonMap json) {
    final platform = platformFromBackend(json['platform']);
    final id = Json.asInt(json['connectionId']);
    if (platform == null || id == null) return null;
    List<TierConfig> list(Object? v) => [
      for (final e in (v is List ? v : const []))
        if (e is JsonMap) TierConfig.fromJson(e),
    ]..sort((a, b) => a.requiredPoints.compareTo(b.requiredPoints));
    return TierSetup(
      connectionId: id,
      platform: platform,
      shopName: _blankToNull(json['shopName']),
      provisioningMode: _blankToNull(json['provisioningMode']),
      tiers: list(json['tiers']),
      suggested: list(json['suggested']),
    );
  }
}

/// `shopee` / `tiktok_shop` (chữ thường, như cột `platform` của BE).
Platform? platformFromBackend(Object? value) =>
    switch (value?.toString().trim().toLowerCase().replaceAll('-', '_')) {
      'shopee' => Platform.shopee,
      'tiktok_shop' || 'tiktok' => Platform.tiktokShop,
      _ => null,
    };

/// Lô mã TikTok trên Seller Center (`TiktokVoucherBatchDto`): các mã đang
/// chạy cùng tiêu đề và mức giảm.
class TiktokBatch {
  const TiktokBatch({
    required this.title,
    this.discountType,
    this.discountValue,
    this.freeCodes = 0,
    this.endTime,
  });

  final String title;

  /// `PERCENT_OFF` hoặc giảm tiền cố định.
  final String? discountType;
  final double? discountValue;

  /// Số mã chưa phát.
  final int freeCodes;
  final DateTime? endTime;

  bool get isPercent => discountType?.toUpperCase() == 'PERCENT_OFF';

  static TiktokBatch? tryFromJson(JsonMap json) {
    final title = _blankToNull(json['title']);
    if (title == null) return null;
    return TiktokBatch(
      title: title,
      discountType: _blankToNull(json['discountType']),
      discountValue: Json.asDouble(json['discountValue']),
      freeCodes: Json.asInt(json['freeCodes']) ?? 0,
      endTime: DateTime.tryParse(json['endTime']?.toString() ?? ''),
    );
  }
}

/// Gợi ý của BE (`LoyaltyTierService.SUGGESTED`); dùng khi BE không trả
/// `suggested`.
const suggestedTiers = [
  TierConfig(name: 'Gold', requiredPoints: 500, discountPercent: 10),
  TierConfig(name: 'Platinum', requiredPoints: 1000, discountPercent: 20),
  TierConfig(name: 'Diamond', requiredPoints: 1500, discountPercent: 30),
];

/// BE: 1–10 mốc mỗi sàn, tên 1–60 ký tự.
const maxTiers = 10;
const maxTierNameLength = 60;

/// Một dòng đang sửa ở T-30 (giữ nguyên chữ người dùng gõ).
class TierDraft {
  const TierDraft({
    this.campaignId,
    this.name = '',
    this.points = '',
    this.percent = '',
    this.batchTitle,
  });

  factory TierDraft.of(TierConfig t) => TierDraft(
    campaignId: t.campaignId,
    name: t.name,
    points: '${t.requiredPoints}',
    percent: _percentText(t.discountPercent),
    batchTitle: t.tiktokBatchTitle,
  );

  final int? campaignId;
  final String name;
  final String points;
  final String percent;
  final String? batchTitle;

  /// "1.000" hoặc "1 000" vẫn là 1000.
  int? get pointsValue =>
      int.tryParse(points.replaceAll(RegExp(r'[\s.,]'), ''));

  /// "12,5" hay "12.5" đều đọc được (để báo "phải là số nguyên").
  double? get percentValue =>
      double.tryParse(percent.trim().replaceAll('%', '').replaceAll(',', '.'));
}

String _percentText(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : '$v'.replaceAll('.', ',');

enum TierIssueKind {
  name,
  nameDuplicate,
  points,
  pointsDuplicate,
  percent,
  percentWhole,
  batch,
  batchDuplicate,
  batchPercent,
  batchEmpty,
}

class TierIssue {
  const TierIssue(this.kind, {this.batchPercent});

  final TierIssueKind kind;

  /// [TierIssueKind.batchPercent]: % của lô mã.
  final double? batchPercent;
}

class TierValidation {
  const TierValidation({
    this.countInvalid = false,
    this.rows = const {},
    this.tiers = const [],
  });

  /// Không nằm trong 1–[maxTiers] mốc.
  final bool countInvalid;

  /// Lỗi theo chỉ số dòng.
  final Map<int, List<TierIssue>> rows;

  /// Mốc hợp lệ, sắp theo điểm tăng dần (rỗng khi còn lỗi).
  final List<TierConfig> tiers;

  bool get ok => !countInvalid && rows.isEmpty;

  TierIssue? issue(int row, Set<TierIssueKind> kinds) =>
      rows[row]?.where((i) => kinds.contains(i.kind)).firstOrNull;
}

/// Kiểm tra trước khi `PUT /loyalty/tiers`, đúng quy tắc
/// `LoyaltyTierService.validate` / `linkBatch` (BE `ae83b09`):
/// - 1–10 mốc; tên 1–60 ký tự, không trùng (không phân biệt hoa thường);
/// - điểm > 0, không trùng;
/// - % trong (0, 100] và là số nguyên (BE `2fdc516`: cả Shopee lẫn TikTok);
/// - TikTok: mỗi mốc một lô mã, không dùng chung; có [batches] thì lô phải
///   giảm theo % đúng bằng % của mốc, mốc mới cần lô còn mã.
TierValidation validateTiers(
  List<TierDraft> drafts,
  Platform platform, {
  List<TiktokBatch>? batches,
}) {
  final rows = <int, List<TierIssue>>{};
  void add(int i, TierIssue issue) => (rows[i] ??= []).add(issue);
  final names = <String>{};
  final points = <int>{};
  final titles = <String>{};
  final tiktok = platform == Platform.tiktokShop;

  for (final (i, d) in drafts.indexed) {
    final name = d.name.trim();
    if (name.isEmpty || name.length > maxTierNameLength) {
      add(i, const TierIssue(TierIssueKind.name));
    } else if (!names.add(name.toLowerCase())) {
      add(i, const TierIssue(TierIssueKind.nameDuplicate));
    }

    final p = d.pointsValue;
    if (p == null || p <= 0) {
      add(i, const TierIssue(TierIssueKind.points));
    } else if (!points.add(p)) {
      add(i, const TierIssue(TierIssueKind.pointsDuplicate));
    }

    final pct = d.percentValue;
    final pctOk = pct != null && pct > 0 && pct <= 100;
    if (!pctOk) {
      add(i, const TierIssue(TierIssueKind.percent));
    } else if (pct != pct.roundToDouble()) {
      add(i, const TierIssue(TierIssueKind.percentWhole));
    }

    if (tiktok) {
      final title = d.batchTitle?.trim() ?? '';
      if (title.isEmpty) {
        add(i, const TierIssue(TierIssueKind.batch));
      } else if (!titles.add(title.toLowerCase())) {
        add(i, const TierIssue(TierIssueKind.batchDuplicate));
      } else if (batches != null) {
        final titled = batches
            .where((b) => b.title.trim().toLowerCase() == title.toLowerCase())
            .toList();
        final matching = [
          for (final b in titled)
            if (pctOk && b.isPercent && b.discountValue == pct) b,
        ];
        if (titled.isEmpty) {
          add(i, const TierIssue(TierIssueKind.batch));
        } else if (pctOk && matching.isEmpty) {
          add(
            i,
            TierIssue(
              TierIssueKind.batchPercent,
              batchPercent: titled.first.discountValue,
            ),
          );
        } else if (d.campaignId == null &&
            matching.isNotEmpty &&
            matching.fold<int>(0, (s, b) => s + b.freeCodes) < 1) {
          add(i, const TierIssue(TierIssueKind.batchEmpty));
        }
      }
    }
  }

  final countInvalid = drafts.isEmpty || drafts.length > maxTiers;
  if (countInvalid || rows.isNotEmpty) {
    return TierValidation(countInvalid: countInvalid, rows: rows);
  }
  return TierValidation(
    tiers: [
      for (final d in drafts)
        TierConfig(
          campaignId: d.campaignId,
          name: d.name.trim(),
          requiredPoints: d.pointsValue!,
          discountPercent: d.percentValue!,
          tiktokBatchTitle: tiktok ? d.batchTitle!.trim() : null,
        ),
    ]..sort((a, b) => a.requiredPoints.compareTo(b.requiredPoints)),
  );
}

/// "Dùng gợi ý": Gold 500 / 10%, Platinum 1000 / 20%, Diamond 1500 / 30% (hoặc
/// `suggested` của BE). Mốc đang có cùng tên thì giữ `campaignId` (BE sửa
/// campaign thay vì tạo mới). TikTok: tự chọn lô mã cùng tên và cùng %; ưu
/// tiên lô còn mã.
List<TierDraft> applySuggestion(
  TierSetup setup, {
  List<TiktokBatch> batches = const [],
}) {
  final source = setup.suggested.isNotEmpty ? setup.suggested : suggestedTiers;
  final existing = {
    for (final t in setup.tiers) t.name.trim().toLowerCase(): t.campaignId,
  };
  String? batchFor(TierConfig t) {
    final candidates =
        batches
            .where(
              (b) =>
                  b.isPercent &&
                  b.discountValue == t.discountPercent &&
                  b.title.trim().toLowerCase() == t.name.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => b.freeCodes.compareTo(a.freeCodes));
    return candidates.firstOrNull?.title;
  }

  return [
    for (final t in source)
      TierDraft(
        campaignId: existing[t.name.trim().toLowerCase()],
        name: t.name,
        points: '${t.requiredPoints}',
        percent: _percentText(t.discountPercent),
        batchTitle: setup.platform == Platform.tiktokShop ? batchFor(t) : null,
      ),
  ];
}

/// BE từ chối lưu mốc.
enum TierSaveFailureKind {
  /// `INVALID_TIERS` về lô mã TikTok (không có lô, sai %, hết mã).
  batch,

  /// `CONNECTION_NOT_CONNECTED`
  notConnected,

  /// `INVALID_TIERS` khác.
  invalid,
}

class TierSaveFailure implements Exception {
  const TierSaveFailure(this.kind, {this.message});

  final TierSaveFailureKind kind;

  /// Câu gốc của BE (tiếng Anh), chỉ để ghi log / hỗ trợ.
  final String? message;

  @override
  String toString() => 'TierSaveFailure(${kind.name}: $message)';
}

abstract class LoyaltyTierRepository {
  /// `GET /api/v1/loyalty/tiers`: một phần tử cho mỗi shop Shopee / TikTok
  /// đang kết nối.
  Future<List<TierSetup>> getSetups();

  /// `PUT /api/v1/loyalty/tiers` `{ connectionId, tiers[] }`: thay toàn bộ
  /// mốc của shop; mốc bỏ khỏi danh sách bị đóng (không xóa).
  Future<TierSetup> save(TierSetup setup, List<TierConfig> tiers);

  /// `GET /api/v1/tiktok/vouchers/batches`: lô mã TikTok để gắn vào mốc.
  Future<List<TiktokBatch>> tiktokBatches();
}
