import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../domain/support.dart';

/// tenant-service `/api/v1/support-tickets` (TENANT_ADMIN, MANAGER). BE tự
/// lọc theo tenant của token, sắp mới tạo trước.
class SupportRemoteRepository implements SupportRepository {
  SupportRemoteRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<PageResult<SupportTicket>> list({
    TicketStatus? status,
    int page = 0,
    int size = 20,
  }) => _guard(() async {
    final res = await _dio.get<Object?>(
      ApiPaths.supportTickets,
      queryParameters: {
        'page': page,
        'size': size,
        if (status != null && status != TicketStatus.unknown)
          'status': status.backend,
      },
    );
    return unwrapResponse(
      res.data,
      (data) => PageResult.fromJson(data, SupportTicket.fromJson),
    );
  });

  @override
  Future<SupportTicket> create(NewTicket ticket) => _guard(() async {
    final res = await _dio.post<Object?>(
      ApiPaths.supportTickets,
      data: ticket.toJson(),
    );
    return unwrapResponse(
      res.data,
      (data) =>
          SupportTicket.fromJson(data as Map<String, dynamic>? ?? const {}),
    );
  });
}
