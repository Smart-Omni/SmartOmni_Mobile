import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/settlement.dart';

String? _text(Object? v) => switch (v?.toString().trim()) {
  final s? when s.isNotEmpty => s,
  _ => null,
};

/// BE trả giây epoch.
DateTime? _epoch(Object? v) => switch (Json.asInt(v)) {
  final s? when s > 0 => DateTime.fromMillisecondsSinceEpoch(s * 1000),
  _ => null,
};

SettlementPage settlementPageFromJson(Object? data) {
  final j = data is JsonMap ? data : const <String, dynamic>{};
  final t = j['totals'];
  return SettlementPage(
    rows: [
      if (j['settlements'] case final List<Object?> l)
        for (final r in l.whereType<JsonMap>())
          SettlementRow(
            statementId: _text(r['statementId']) ?? '—',
            statementTime: _epoch(r['statementTime']),
            amount: Json.asDouble(r['settlementAmount']),
            currency: _text(r['currency']) ?? 'VND',
            status: _text(r['status']),
            paidTime: _epoch(r['paidTime']),
          ),
    ],
    nextPageToken: _text(j['nextPageToken']),
    total: Json.asInt(j['total']),
    estimated: j['estimated'] == true,
    totals: t is JsonMap
        ? SettlementTotals(
            orderCount: Json.asInt(t['orderCount']) ?? 0,
            totalAmount: Json.asDouble(t['totalAmount']),
            subTotal: Json.asDouble(t['subTotal']),
            sellerDiscount: Json.asDouble(t['sellerDiscount']),
            platformDiscount: Json.asDouble(t['platformDiscount']),
            shippingFee: Json.asDouble(t['shippingFee']),
          )
        : null,
  );
}

TiktokEscrow tiktokEscrowFromJson(Object? data, String orderId) {
  final j = data is JsonMap ? data : const <String, dynamic>{};
  return TiktokEscrow(
    orderId: _text(j['orderId']) ?? orderId,
    escrowAmount: Json.asDouble(j['escrowAmount']),
    buyerTotalAmount: Json.asDouble(j['buyerTotalAmount']),
    orderOriginalPrice: Json.asDouble(j['orderOriginalPrice']),
    platformDiscount: Json.asDouble(j['platformDiscount']),
    sellerDiscount: Json.asDouble(j['sellerDiscount']),
    commissionFee: Json.asDouble(j['commissionFee']),
    serviceFee: Json.asDouble(j['serviceFee']),
    transactionFee: Json.asDouble(j['transactionFee']),
    shippingFee: Json.asDouble(j['shippingFee']),
    refundAmount: Json.asDouble(j['refundAmount']),
    currency: _text(j['currency']),
    paymentMethod: _text(j['paymentMethod']),
  );
}

class SettlementRemoteRepository implements SettlementRepository {
  SettlementRemoteRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<SettlementPage> page(SettlementRange range, {String? pageToken}) =>
      _guard(() async {
        final s = SettlementRules.epochSeconds(range);
        final res = await _dio.get<Object?>(
          ApiPaths.tiktokSettlements,
          queryParameters: {
            'fromDate': s.from,
            'toDate': s.to,
            'pageSize': SettlementRules.pageSize,
            'pageToken': ?pageToken,
          },
        );
        return unwrapResponse(res.data, settlementPageFromJson);
      });

  @override
  Future<TiktokEscrow> escrow(String orderId) => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.tiktokEscrow(orderId));
    return unwrapResponse(res.data, (d) => tiktokEscrowFromJson(d, orderId));
  });

  @override
  Future<SettlementSyncSummary> sync(SettlementRange range) => _guard(() async {
    final s = SettlementRules.epochSeconds(range);
    final res = await _dio.post<Object?>(
      ApiPaths.tiktokFinanceSync,
      queryParameters: {'fromDate': s.from, 'toDate': s.to},
    );
    return unwrapResponse(res.data, (d) {
      final j = d is JsonMap ? d : const <String, dynamic>{};
      return (
        settled: Json.asInt(j['settledSynced']) ?? 0,
        unsettled: Json.asInt(j['unsettledSynced']) ?? 0,
        failed: Json.asInt(j['failed']) ?? 0,
      );
    });
  });
}

/// Dữ liệu mẫu: ước tính từ đơn (như shop chưa cấp quyền Finance), 23 đơn
/// trong khoảng ngày, 20 đơn mỗi trang.
class SettlementMockRepository implements SettlementRepository {
  static const _count = 23;

  @override
  Future<SettlementPage> page(
    SettlementRange range, {
    String? pageToken,
  }) async {
    await MockDelay.short();
    final start = int.tryParse(pageToken ?? '') ?? 0;
    final end = (start + SettlementRules.pageSize).clamp(0, _count);
    final to = DateTime(range.to.year, range.to.month, range.to.day, 18);
    final days = range.to.difference(range.from).inDays + 1;
    return SettlementPage(
      estimated: true,
      total: _count,
      nextPageToken: end < _count ? '$end' : null,
      totals: const SettlementTotals(orderCount: _count, totalAmount: 7245000),
      rows: [
        for (var i = start; i < end; i++)
          SettlementRow(
            statementId: '5779${(83021 + i * 37).toString().padLeft(8, '0')}',
            statementTime: to.subtract(Duration(hours: 13 * i % (days * 24))),
            amount: 189000.0 + (i % 5) * 52000,
            status: 'COMPLETED',
          ),
      ],
    );
  }

  @override
  Future<TiktokEscrow> escrow(String orderId) async {
    await MockDelay.short();
    return TiktokEscrow(
      orderId: orderId,
      orderOriginalPrice: 320000,
      buyerTotalAmount: 289000,
      platformDiscount: 15000,
      sellerDiscount: 31000,
      shippingFee: 15000,
      currency: 'VND',
      paymentMethod: 'COD',
    );
  }

  @override
  Future<SettlementSyncSummary> sync(SettlementRange range) async {
    await MockDelay.short();
    return (settled: 18, unsettled: 5, failed: 0);
  }
}
