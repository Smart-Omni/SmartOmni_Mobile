import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/dispute.dart';
import '../domain/returns_repository.dart';
import '../domain/shopee_return.dart';
import '../domain/warehouse_return.dart';
import 'return_json.dart';

/// Gọi integration-service. Mọi API bọc `ApiResponse`.
class ReturnsRemoteRepository implements ReturnsRepository {
  ReturnsRemoteRepository(this._dio);

  final Dio _dio;

  /// `returns/enriched` gọi thêm chi tiết từng yêu cầu ở BE nên trang nhỏ
  /// hơn web (50) cho nhanh trên điện thoại.
  static const pageSize = 20;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<ReturnPage> fetchPage({int page = 1, String? status}) =>
      _guard(() async {
        final res = await _dio.get<Object?>(
          ApiPaths.shopeeReturnsEnriched,
          queryParameters: {
            'pageNo': page,
            'pageSize': pageSize,
            if (status != null && status.isNotEmpty) 'status': status,
          },
        );
        return unwrapResponse(
          res.data,
          (d) => returnPageFromJson(d is JsonMap ? d : const {}),
        );
      });

  @override
  Future<ShopeeReturn> detail(String returnSn) => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.shopeeReturn(returnSn));
    return unwrapResponse(
      res.data,
      (d) => shopeeReturnFromJson(d is JsonMap ? d : const {}),
    );
  });

  /// POST [path]; trường [flag] của kết quả là `false` → ném
  /// `ReturnActionRejected` (web kiểm tra y như vậy).
  Future<void> _postChecked(String path, Object? body, String flag) =>
      _guard(() async {
        final res = await _dio.post<Object?>(path, data: body);
        final ok = unwrapResponse(
          res.data,
          (d) => d is JsonMap ? d[flag] != false : true,
        );
        if (!ok) throw const ReturnActionRejected();
      });

  @override
  Future<void> confirm(String returnSn) => _postChecked(
    '${ApiPaths.shopeeReturn(returnSn)}/confirm',
    null,
    'confirmed',
  );

  @override
  Future<void> offer(
    String returnSn, {
    required int amount,
    required String reason,
  }) => _postChecked('${ApiPaths.shopeeReturn(returnSn)}/offer', {
    'offerAmount': amount,
    'offerReason': reason,
  }, 'offered');

  /// Thao tác lên Shopee có thể lâu hơn mặc định (BE gọi sàn rồi mới trả).
  static const _slow = Duration(seconds: 60);

  @override
  Future<List<DisputeReason>> disputeReasons(String returnSn) =>
      _guard(() async {
        final res = await _dio.get<Object?>(
          '${ApiPaths.shopeeReturn(returnSn)}/dispute-reasons',
        );
        return unwrapResponse(res.data, disputeReasonsFromJson);
      });

  @override
  Future<ConvertedImage> convertImage(PickedProof image, {String? returnSn}) =>
      _guard(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(
            image.bytes,
            filename: image.name,
            contentType: DioMediaType.parse(image.mimeType),
          ),
          if (returnSn != null && returnSn.isNotEmpty) 'returnSn': returnSn,
        });
        final res = await _dio.post<Object?>(
          ApiPaths.shopeeReturnConvertImage,
          data: form,
          options: Options(sendTimeout: _slow, receiveTimeout: _slow),
        );
        final img = unwrapResponse(res.data, convertedImageFromJson);
        // Web: không có URL thì báo lỗi ("Tải ảnh lên không trả về đường dẫn").
        if (img == null) throw const ReturnActionRejected();
        return img;
      });

  @override
  Future<void> dispute(
    String returnSn, {
    required int reasonId,
    required String text,
    required String email,
    required List<String> proofImages,
  }) => _postChecked('${ApiPaths.shopeeReturn(returnSn)}/dispute', {
    'disputeReasonId': reasonId,
    'disputeTextReason': text,
    'email': email,
    'proofImages': proofImages,
  }, 'disputed');

  @override
  Future<void> uploadProof(
    String returnSn, {
    required String description,
    required List<ConvertedImage> photos,
  }) => _postChecked('${ApiPaths.shopeeReturn(returnSn)}/upload-proof', {
    'description': description,
    'photos': [for (final p in photos) p.toJson()],
  }, 'uploaded');

  @override
  Future<List<String>> proof(String returnSn) => _guard(() async {
    final res = await _dio.get<Object?>(
      '${ApiPaths.shopeeReturn(returnSn)}/proof',
    );
    return unwrapResponse(res.data, proofUrlsFromJson);
  });

  /// Cỡ trang khi đọc hết kiện hoàn của kho (như web).
  static const warehousePageSize = 100;

  /// Chặn vòng lặp nếu BE trả `totalPages` sai.
  static const _maxWarehousePages = 50;

  @override
  Future<List<WarehouseReturn>> warehouseReturns() => _guard(() async {
    final out = <WarehouseReturn>[];
    var page = 0;
    var total = 1;
    do {
      final res = await _dio.get<Object?>(
        ApiPaths.returns,
        queryParameters: {
          'page': page,
          'size': warehousePageSize,
          'sort': 'id,desc',
        },
      );
      final p = unwrapResponse(
        res.data,
        (d) => PageResult.fromJson(d, warehouseReturnFromJson),
      );
      out.addAll(p.items);
      total = p.totalPages;
      page++;
    } while (page < total && page < _maxWarehousePages);
    return [
      for (final r in out)
        if (r.platform == 'SHOPEE' && r.returnType == 'PHYSICAL_RETURN') r,
    ];
  });

  @override
  Future<WarehouseReturn> warehouseReturn(int id) => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.warehouseReturn(id));
    return unwrapResponse(
      res.data,
      (d) => warehouseReturnFromJson(d is JsonMap ? d : const {}),
    );
  });

  @override
  Future<WarehouseReturn> inspect(
    int id, {
    required InspectionResult result,
    String? videoUrl,
  }) => _guard(() async {
    final res = await _dio.post<Object?>(
      '${ApiPaths.warehouseReturn(id)}/inspection',
      data: {
        'result': result.code,
        if (videoUrl != null && videoUrl.isNotEmpty)
          'video_evidence_url': videoUrl,
      },
    );
    return unwrapResponse(
      res.data,
      (d) => warehouseReturnFromJson(d is JsonMap ? d : const {}),
    );
  });
}

/// Yêu cầu mẫu đủ các giai đoạn. Thao tác đổi trạng thái trong bộ nhớ.
class ReturnsMockRepository implements ReturnsRepository {
  ReturnsMockRepository({DateTime Function()? clock})
    : _now = clock ?? DateTime.now {
    _returns = _seed(_now());
  }

  final DateTime Function() _now;
  late List<ShopeeReturn> _returns;

  /// Cỡ trang nhỏ để thấy "Tải thêm".
  static const pageSize = 8;

  List<ShopeeReturn> get returns => List.unmodifiable(_returns);

  ShopeeReturn find(String returnSn) =>
      _returns.firstWhere((r) => r.returnSn == returnSn);

  void replace(ShopeeReturn next) => _returns = [
    for (final r in _returns) r.returnSn == next.returnSn ? next : r,
  ];

  @override
  Future<ReturnPage> fetchPage({int page = 1, String? status}) async {
    await MockDelay.short();
    final all = [
      for (final r in _returns)
        if (status == null || status.isEmpty || r.rawStatus == status) r,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final start = ((page < 1 ? 1 : page) - 1) * pageSize;
    final end = (start + pageSize).clamp(0, all.length);
    return ReturnPage(
      returns: all.sublist(start.clamp(0, all.length), end),
      more: end < all.length,
      total: all.length,
    );
  }

  @override
  Future<ShopeeReturn> detail(String returnSn) async {
    await MockDelay.short();
    return find(returnSn);
  }

  @override
  Future<void> confirm(String returnSn) async {
    await MockDelay.short();
    replace(find(returnSn).copyWith(rawStatus: 'ACCEPTED', updatedAt: _now()));
  }

  @override
  Future<void> offer(
    String returnSn, {
    required int amount,
    required String reason,
  }) async {
    await MockDelay.short();
    replace(
      find(returnSn).copyWith(
        negotiationStatus: 'PENDING_BUYER_RESPOND',
        offerAmount: amount.toDouble(),
        offerReason: reason,
        updatedAt: _now(),
      ),
    );
  }

  /// Ảnh đã "đưa lên" (mock) theo mã yêu cầu, cho `proof`.
  final _uploaded = <String, List<String>>{};
  int _imageSeq = 0;

  @override
  Future<List<DisputeReason>> disputeReasons(String returnSn) async {
    await MockDelay.short();
    return defaultDisputeReasons;
  }

  @override
  Future<ConvertedImage> convertImage(
    PickedProof image, {
    String? returnSn,
  }) async {
    await MockDelay.short();
    final n = ++_imageSeq;
    return ConvertedImage(
      url: 'https://cf.shopee.vn/file/mock-seller-$n',
      thumbnail: 'https://cf.shopee.vn/file/mock-seller-${n}_tn',
    );
  }

  @override
  Future<void> dispute(
    String returnSn, {
    required int reasonId,
    required String text,
    required String email,
    required List<String> proofImages,
  }) async {
    await MockDelay.short();
    replace(
      find(returnSn).copyWith(
        rawStatus: 'SELLER_DISPUTE',
        sellerProofImages: proofImages,
        updatedAt: _now(),
      ),
    );
  }

  @override
  Future<void> uploadProof(
    String returnSn, {
    required String description,
    required List<ConvertedImage> photos,
  }) async {
    await MockDelay.short();
    _uploaded[returnSn] = [for (final p in photos) p.url];
  }

  @override
  Future<List<String>> proof(String returnSn) async {
    await MockDelay.short();
    return _uploaded[returnSn] ?? const [];
  }

  late List<WarehouseReturn> _warehouse = _seedWarehouse();

  List<WarehouseReturn> get warehouse => List.unmodifiable(_warehouse);

  @override
  Future<List<WarehouseReturn>> warehouseReturns() async {
    await MockDelay.short();
    return [..._warehouse]..sort((a, b) => b.id.compareTo(a.id));
  }

  @override
  Future<WarehouseReturn> warehouseReturn(int id) async {
    await MockDelay.short();
    return _warehouse.firstWhere((r) => r.id == id);
  }

  @override
  Future<WarehouseReturn> inspect(
    int id, {
    required InspectionResult result,
    String? videoUrl,
  }) async {
    await MockDelay.short();
    final cur = _warehouse.firstWhere((r) => r.id == id);
    final matched = result == InspectionResult.matched;
    final next = cur.copyWith(
      inspectionResult: result.code,
      restocked: matched && !cur.isTiktok,
      videoEvidenceUrl: videoUrl,
      items: matched
          ? [
              for (final i in cur.items)
                WarehouseReturnItem(
                  id: i.id,
                  skuId: i.skuId,
                  externalItemId: i.externalItemId,
                  itemName: i.itemName,
                  quantityReturned: i.quantityReturned,
                  quantityInspected: i.quantityReturned,
                ),
            ]
          : null,
    );
    _warehouse = [for (final r in _warehouse) r.id == id ? next : r];
    return next;
  }

  /// Kiện hoàn về kho: 1 chờ kiểm khớp được SKU, 1 đang về (chờ kiểm), 1 đã
  /// kiểm, 1 chờ kiểm không có yêu cầu trên danh sách và thiếu SKU.
  static List<WarehouseReturn> _seedWarehouse() => const [
    WarehouseReturn(
      id: 501,
      externalReturnId: '2612010000127',
      platformOrderId: '2611000127SPE',
      platform: 'SHOPEE',
      returnType: 'PHYSICAL_RETURN',
      status: 'REQUESTED',
      inspectionResult: 'PENDING',
      items: [
        WarehouseReturnItem(
          id: 1,
          skuId: 11,
          itemName: 'Serum Vitamin C 30ml',
          quantityReturned: 1,
        ),
      ],
    ),
    WarehouseReturn(
      id: 502,
      externalReturnId: '2612030000126',
      platformOrderId: '2611000126SPE',
      platform: 'SHOPEE',
      returnType: 'PHYSICAL_RETURN',
      status: 'REQUESTED',
      inspectionResult: 'PENDING',
      items: [
        WarehouseReturnItem(
          id: 2,
          skuId: 12,
          itemName: 'Kem chống nắng SPF50',
          quantityReturned: 2,
        ),
        WarehouseReturnItem(
          id: 3,
          skuId: 13,
          itemName: 'Toner hoa hồng',
          quantityReturned: 1,
        ),
      ],
    ),
    WarehouseReturn(
      id: 503,
      externalReturnId: '2611200000131',
      platformOrderId: '2611000131SPE',
      platform: 'SHOPEE',
      returnType: 'PHYSICAL_RETURN',
      status: 'APPROVED',
      inspectionResult: 'MATCHED',
      restocked: true,
      items: [
        WarehouseReturnItem(
          id: 4,
          skuId: 13,
          itemName: 'Toner hoa hồng',
          quantityReturned: 1,
          quantityInspected: 1,
        ),
      ],
    ),
    WarehouseReturn(
      id: 504,
      externalReturnId: '2611100000999',
      platformOrderId: '2611000999SPE',
      platform: 'SHOPEE',
      returnType: 'PHYSICAL_RETURN',
      status: 'REQUESTED',
      inspectionResult: 'PENDING',
      items: [
        WarehouseReturnItem(
          id: 5,
          externalItemId: '880011',
          itemName: 'Mặt nạ đất sét',
          quantityReturned: 1,
        ),
      ],
    ),
  ];

  static List<ShopeeReturn> _seed(DateTime now) {
    const serum = ShopeeReturnItem(
      name: 'Serum Vitamin C 30ml',
      sku: 'SRM-VC-30',
      variant: '30ml',
      price: 289000,
      refundAmount: 289000,
    );
    const cream = ShopeeReturnItem(
      name: 'Kem chống nắng SPF50',
      sku: 'KCN-50',
      variant: '50ml',
      quantity: 2,
      price: 159000,
      refundAmount: 318000,
    );
    const toner = ShopeeReturnItem(
      name: 'Toner hoa hồng',
      sku: 'TNR-HH-150',
      price: 129000,
      refundAmount: 129000,
    );

    ShopeeReturn r(
      String sn,
      String status, {
      required Duration age,
      required List<ShopeeReturnItem> items,
      bool logistics = true,
      String reason = 'DAMAGED',
      String text = 'Sản phẩm bị móp hộp khi nhận',
      Duration? dueIn,
      Duration? disputeIn,
      Duration? expectedIn,
      Duration? deliveredAgo,
      String? tracking,
      String? compensation,
      String buyer = 'nguyenvanan',
      String? ruling,
    }) => ShopeeReturn(
      returnSn: sn,
      orderSn: '2611${sn.substring(sn.length - 6)}SPE',
      rawStatus: status,
      createdAt: now.subtract(age),
      updatedAt: now.subtract(age ~/ 2),
      needsLogistics: logistics,
      buyerUsername: buyer,
      reason: reason,
      textReason: text,
      refundAmount: items.fold(0, (s, i) => s + i.refundAmount),
      reverseShippingFee: logistics ? 22000 : 0,
      trackingNumber: tracking,
      compensationStatus: compensation,
      dueDate: dueIn == null ? null : now.add(dueIn),
      disputeDueDate: disputeIn == null ? null : now.add(disputeIn),
      expectedReturnDate: expectedIn == null ? null : now.add(expectedIn),
      reverseDeliveredAt: deliveredAgo == null
          ? null
          : now.subtract(deliveredAgo),
      buyerProofImages: const [
        'https://cf.shopee.vn/file/mock-proof-1',
        'https://cf.shopee.vn/file/mock-proof-2',
      ],
      rulingNotes: ruling,
      items: items,
    );

    return [
      r(
        '2612050000123',
        'REQUESTED',
        age: const Duration(hours: 30),
        dueIn: const Duration(hours: 18),
        items: const [serum],
      ),
      r(
        '2612040000124',
        'REQUESTED',
        age: const Duration(days: 2),
        dueIn: const Duration(hours: -3),
        reason: 'WRONG_ITEM',
        text: 'Giao sai màu',
        items: const [cream],
        buyer: 'lethicuc',
      ),
      r(
        '2612060000125',
        'REQUESTED',
        age: const Duration(hours: 4),
        dueIn: const Duration(hours: 92),
        reason: 'CHANGE_OF_MIND',
        text: 'Không muốn mua nữa',
        items: const [toner],
        buyer: 'phamminhduc',
      ),
      r(
        '2612030000126',
        'PROCESSING',
        age: const Duration(days: 3),
        expectedIn: const Duration(days: 2),
        tracking: 'SPXVN0987654321',
        items: const [cream, toner],
      ),
      r(
        '2612010000127',
        'PROCESSING',
        age: const Duration(days: 5),
        deliveredAgo: const Duration(hours: 10),
        disputeIn: const Duration(hours: 38),
        tracking: 'SPXVN0987654322',
        items: const [serum],
        buyer: 'vothanhha',
      ),
      r(
        '2612020000128',
        'ACCEPTED',
        age: const Duration(days: 4),
        logistics: false,
        disputeIn: const Duration(hours: 60),
        reason: 'NOT_RECEIPT',
        text: 'Không nhận được hàng',
        items: const [toner],
        buyer: 'dothutrang',
      ),
      r(
        '2611280000129',
        'SELLER_DISPUTE',
        age: const Duration(days: 8),
        compensation: 'COMPENSATION_REQUESTED',
        tracking: 'SPXVN0987654323',
        items: const [cream],
      ),
      r(
        '2611270000130',
        'JUDGING',
        age: const Duration(days: 9),
        tracking: 'SPXVN0987654324',
        items: const [serum],
        buyer: 'lethicuc',
      ),
      r(
        '2611200000131',
        'ACCEPTED',
        age: const Duration(days: 16),
        tracking: 'SPXVN0987654325',
        items: const [toner],
        ruling: 'Shopee đã hoàn tiền cho người mua.',
      ),
      r(
        '2611150000132',
        'CLOSED',
        age: const Duration(days: 21),
        items: const [cream],
        buyer: 'phamminhduc',
      ),
    ];
  }
}
