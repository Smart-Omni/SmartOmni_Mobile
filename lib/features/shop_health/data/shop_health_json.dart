import '../../../core/network/api_response.dart';
import '../domain/shop_health.dart';

String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

JsonMap? _map(Object? v) => v is JsonMap ? v : null;

DateTime? _epoch(Object? v) => switch (Json.asInt(v)) {
  final s? when s > 0 => DateTime.fromMillisecondsSinceEpoch(s * 1000),
  _ => null,
};

RateMetric? _rate(Object? v) => switch (_map(v)) {
  final j? => RateMetric(
    current: Json.asDouble(j['currentPeriod']),
    last: Json.asDouble(j['lastPeriod']),
    target: Json.asDouble(j['targetValue']),
    comparator: _text(j['targetComparator']),
    affectedCount: Json.asInt(j['affectedCount']),
  ),
  null => null,
};

/// `ShopHealthInsightsResponse` (camelCase, giờ của sự kiện là giây epoch).
ShopHealth shopHealthFromJson(Object? data) {
  final j = _map(data) ?? const <String, dynamic>{};
  final s = _map(j['shopee']);
  final t = _map(j['tiktok']);
  return ShopHealth(
    updatedAt: Json.asDate(j['updatedAt']),
    totalDueSoon: Json.asInt(j['totalDueSoon']) ?? 0,
    shopee: s == null
        ? null
        : ShopeeHealth(
            state: _text(s['state']),
            unavailableReason: _text(s['unavailableReason']),
            connected: s['connected'] == true,
            quarterLabel: _text(s['quarterLabel']),
            weekLabel: _text(s['weekLabel']),
            penaltyPoints: Json.asInt(s['penaltyPoints']),
            penaltyEvents: [
              if (s['penaltyEvents'] case final List<Object?> list)
                for (final e in list.whereType<JsonMap>())
                  PenaltyEvent(
                    referenceId: Json.asInt(e['referenceId']) ?? 0,
                    label: _text(e['label']) ?? '—',
                    points: Json.asInt(e['points']) ?? 0,
                    issuedAt: _epoch(e['issueTimeEpochSec']),
                  ),
            ],
            ongoingPunishments: switch (s['ongoingPunishments']) {
              final List<Object?> l => l.length,
              _ => 0,
            },
            lsr: _rate(s['lsr']),
            nfr: _rate(s['nfr']),
            dueSoon: Json.asInt(s['dueSoon']) ?? 0,
            lateOrdersCount: Json.asInt(s['lateOrdersCount']) ?? 0,
          ),
    tiktok: t == null
        ? null
        : TiktokHealth(
            state: _text(t['state']),
            unavailableReason: _text(t['unavailableReason']),
            connected: t['connected'] == true,
            windowLabel: _text(t['windowLabel']),
            checkedOrders: Json.asInt(t['checkedOrders']) ?? 0,
            estimatedLdr: Json.asDouble(t['estimatedLdr']),
            lateDispatchCount: Json.asInt(t['lateDispatchCount']) ?? 0,
            sfcrState: _text(t['sfcrState']),
            estimatedSfcr: Json.asDouble(t['estimatedSfcr']),
            sfcrOrders: Json.asInt(t['sfcrOrders']) ?? 0,
            collectionDelayState: _text(t['collectionDelayState']),
            collectionDelayRate: Json.asDouble(t['collectionDelayRate']),
            lateCollectionCount: Json.asInt(t['lateCollectionCount']) ?? 0,
            dueSoon: Json.asInt(t['dueSoon']) ?? 0,
          ),
  );
}
