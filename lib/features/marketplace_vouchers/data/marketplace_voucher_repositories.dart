import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/marketplace_voucher.dart';

String? _text(Object? v) => switch (v?.toString().trim()) {
  final s? when s.isNotEmpty => s,
  _ => null,
};

ShopeeVoucher shopeeVoucherFromJson(JsonMap j) => ShopeeVoucher(
  id: Json.asInt(j['voucherId']) ?? 0,
  code: _text(j['voucherCode']) ?? '',
  name: _text(j['voucherName']) ?? '',
  status: VoucherStatus.fromCode(_text(j['status'])),
  statusCode: _text(j['status']),
  percentOff: Json.asInt(j['rewardType']) == 2,
  percentage: Json.asInt(j['percentage']),
  maxPrice: Json.asDouble(j['maxPrice']),
  discountAmount: Json.asDouble(j['discountAmount']),
  minBasketPrice: Json.asDouble(j['minBasketPrice']),
  usageQuantity: Json.asInt(j['usageQuantity']),
  currentUsage: Json.asInt(j['currentUsage']) ?? 0,
  startTime: Json.asDate(j['startTime']),
  endTime: Json.asDate(j['endTime']),
  privateVoucher: j['privateVoucher'] == true,
  loyalty: j['smartomniLoyalty'] == true,
);

TiktokVoucher tiktokVoucherFromJson(JsonMap j) => TiktokVoucher(
  key: _text(j['id']) ?? _text(j['tiktokVoucherId']) ?? '',
  title: _text(j['title']) ?? '',
  status: VoucherStatus.fromCode(_text(j['status'])),
  statusCode: _text(j['status']),
  code: _text(j['voucherCode']),
  percentOff: _text(j['discountType'])?.toUpperCase() == 'PERCENT_OFF',
  discountValue: Json.asDouble(j['discountValue']),
  maxDiscountAmount: Json.asDouble(j['maxDiscountAmount']),
  minOrderAmount: Json.asDouble(j['minOrderAmount']),
  usageLimit: Json.asInt(j['usageLimit']),
  redeemedCount: Json.asInt(j['redeemedCount']) ?? 0,
  startTime: Json.asDate(j['startTime']),
  endTime: Json.asDate(j['endTime']),
);

List<T> _list<T>(Object? data, T Function(JsonMap) f) => [
  if (data case final List<Object?> l)
    for (final j in l.whereType<JsonMap>()) f(j),
];

Future<T> _guard<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}

class ShopeeVoucherRemoteRepository implements ShopeeVoucherRepository {
  ShopeeVoucherRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<ShopeeVoucher>> list(ShopeeVoucherFilter filter) =>
      _guard(() async {
        final res = await _dio.get<Object?>(
          ApiPaths.shopeeVouchers,
          queryParameters: {'status': filter.code},
        );
        return unwrapResponse(res.data, (d) => _list(d, shopeeVoucherFromJson));
      });

  @override
  Future<ShopeeVoucher> detail(int id) => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.shopeeVoucher(id));
    return unwrapResponse(
      res.data,
      (d) => shopeeVoucherFromJson(d! as JsonMap),
    );
  });

  @override
  Future<ShopeeVoucher> create(ShopeeVoucherDraft draft) => _guard(() async {
    final res = await _dio.post<Object?>(
      ApiPaths.shopeeVouchers,
      data: draft.toJson(),
    );
    return unwrapResponse(
      res.data,
      (d) => shopeeVoucherFromJson(d! as JsonMap),
    );
  });

  @override
  Future<ShopeeVoucher> end(int id) => _guard(() async {
    final res = await _dio.post<Object?>(ApiPaths.shopeeVoucherEnd(id));
    return unwrapResponse(
      res.data,
      (d) => shopeeVoucherFromJson(d! as JsonMap),
    );
  });
}

class TiktokVoucherRemoteRepository implements TiktokVoucherRepository {
  TiktokVoucherRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<TiktokVoucher>> list() => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.tiktokVouchers);
    return unwrapResponse(res.data, (d) => _list(d, tiktokVoucherFromJson));
  });

  @override
  Future<List<TiktokVoucher>> sync() => _guard(() async {
    final res = await _dio.post<Object?>(ApiPaths.tiktokVouchersSync);
    return unwrapResponse(res.data, (d) => _list(d, tiktokVoucherFromJson));
  });
}

/// Dữ liệu mẫu Shopee: trạng thái tính theo đồng hồ như BE.
class ShopeeVoucherMockRepository implements ShopeeVoucherRepository {
  ShopeeVoucherMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final now = _clock();
    _items.addAll([
      ShopeeVoucher(
        id: 9001,
        code: 'VIP15',
        name: 'Ưu đãi cuối tuần VIP 15%',
        status: VoucherStatus.ongoing,
        percentOff: true,
        percentage: 15,
        maxPrice: 50000,
        minBasketPrice: 200000,
        usageQuantity: 100,
        currentUsage: 37,
        startTime: now.subtract(const Duration(days: 3)),
        endTime: now.add(const Duration(days: 11)),
      ),
      ShopeeVoucher(
        id: 9002,
        code: 'TET20',
        name: 'Giảm 20.000đ đón Tết',
        status: VoucherStatus.upcoming,
        discountAmount: 20000,
        minBasketPrice: 150000,
        usageQuantity: 200,
        startTime: now.add(const Duration(days: 20)),
        endTime: now.add(const Duration(days: 40)),
      ),
      ShopeeVoucher(
        id: 9003,
        code: 'SOVIP',
        name: 'Hạng Vàng – tri ân khách thân thiết',
        status: VoucherStatus.ongoing,
        percentOff: true,
        percentage: 10,
        usageQuantity: 1,
        startTime: now.subtract(const Duration(days: 1)),
        endTime: now.add(const Duration(days: 29)),
        privateVoucher: true,
        loyalty: true,
      ),
      ShopeeVoucher(
        id: 9004,
        code: 'BF11',
        name: 'Black Friday 11%',
        status: VoucherStatus.expired,
        percentOff: true,
        percentage: 11,
        usageQuantity: 80,
        currentUsage: 80,
        startTime: now.subtract(const Duration(days: 20)),
        endTime: now.subtract(const Duration(days: 9)),
      ),
    ]);
  }

  final DateTime Function() _clock;
  final _items = <ShopeeVoucher>[];

  List<ShopeeVoucher> get items => List.unmodifiable(_items);

  @override
  Future<List<ShopeeVoucher>> list(ShopeeVoucherFilter filter) async {
    await MockDelay.short();
    return [
      for (final v in _items.reversed)
        if (filter == ShopeeVoucherFilter.all || v.status.name == filter.code)
          v,
    ];
  }

  @override
  Future<ShopeeVoucher> detail(int id) async {
    await MockDelay.short();
    return _items.firstWhere((v) => v.id == id);
  }

  @override
  Future<ShopeeVoucher> create(ShopeeVoucherDraft d) async {
    await MockDelay.short();
    final code = d.code.trim().toUpperCase();
    if (_items.any(
      (v) => v.code == code && v.status != VoucherStatus.expired,
    )) {
      throw const ApiException(
        type: ApiErrorType.validation,
        statusCode: 400,
        code: 'INVALID_SHOPEE_VOUCHER',
        message: 'Mã voucher đã được dùng cho một voucher khác.',
      );
    }
    final now = _clock();
    final v = ShopeeVoucher(
      id: _items.fold(9000, (m, v) => v.id > m ? v.id : m) + 1,
      code: code,
      name: d.name.trim(),
      status: d.startTime.isAfter(now)
          ? VoucherStatus.upcoming
          : VoucherStatus.ongoing,
      percentOff: d.percentOff,
      percentage: d.percentage,
      maxPrice: d.maxPrice,
      discountAmount: d.discountAmount,
      minBasketPrice: d.minBasketPrice,
      usageQuantity: d.usageQuantity,
      startTime: d.startTime,
      endTime: d.endTime,
      privateVoucher: !d.isPublic,
    );
    _items.add(v);
    return v;
  }

  @override
  Future<ShopeeVoucher> end(int id) async {
    await MockDelay.short();
    final i = _items.indexWhere((v) => v.id == id);
    final o = _items[i];
    return _items[i] = ShopeeVoucher(
      id: o.id,
      code: o.code,
      name: o.name,
      status: VoucherStatus.expired,
      percentOff: o.percentOff,
      percentage: o.percentage,
      maxPrice: o.maxPrice,
      discountAmount: o.discountAmount,
      minBasketPrice: o.minBasketPrice,
      usageQuantity: o.usageQuantity,
      currentUsage: o.currentUsage,
      startTime: o.startTime,
      endTime: _clock(),
      privateVoucher: o.privateVoucher,
      loyalty: o.loyalty,
    );
  }
}

/// Dữ liệu mẫu TikTok: lần đồng bộ đầu thêm một voucher mới từ sàn.
class TiktokVoucherMockRepository implements TiktokVoucherRepository {
  TiktokVoucherMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final now = _clock();
    _items.addAll([
      TiktokVoucher(
        key: '501',
        title: 'Giảm 10% đơn từ 300K',
        code: 'TTS10',
        status: VoucherStatus.ongoing,
        percentOff: true,
        discountValue: 10,
        maxDiscountAmount: 40000,
        minOrderAmount: 300000,
        usageLimit: 150,
        redeemedCount: 64,
        startTime: now.subtract(const Duration(days: 5)),
        endTime: now.add(const Duration(days: 9)),
      ),
      TiktokVoucher(
        key: '502',
        title: 'Freeship 15K',
        code: 'SHIP15',
        status: VoucherStatus.expired,
        discountValue: 15000,
        usageLimit: 100,
        redeemedCount: 100,
        startTime: now.subtract(const Duration(days: 30)),
        endTime: now.subtract(const Duration(days: 2)),
      ),
    ]);
  }

  final DateTime Function() _clock;
  final _items = <TiktokVoucher>[];
  var _synced = false;

  @override
  Future<List<TiktokVoucher>> list() async {
    await MockDelay.short();
    return List.unmodifiable(_items);
  }

  @override
  Future<List<TiktokVoucher>> sync() async {
    await MockDelay.short();
    if (!_synced) {
      _synced = true;
      final now = _clock();
      _items.insert(
        0,
        TiktokVoucher(
          key: '503',
          title: 'Live tối thứ Sáu giảm 25K',
          code: 'LIVE25',
          status: VoucherStatus.upcoming,
          discountValue: 25000,
          minOrderAmount: 250000,
          usageLimit: 50,
          startTime: now.add(const Duration(days: 2)),
          endTime: now.add(const Duration(days: 3)),
        ),
      );
    }
    return List.unmodifiable(_items);
  }
}
