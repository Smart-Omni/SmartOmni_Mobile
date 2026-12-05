import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/network/api_response.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/support/data/support_mock_repository.dart';
import 'package:smartomni_mobile/features/support/data/support_remote_repository.dart';
import 'package:smartomni_mobile/features/support/domain/support.dart';
import 'package:smartomni_mobile/features/support/presentation/support_providers.dart';
import 'package:smartomni_mobile/features/support/presentation/support_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';
import 'catalog_test.dart' show pageJson;

final _now = DateTime(2026, 10, 22, 9);

/// `SupportTicketResponse` như BE trả (Instant dạng ISO UTC).
Map<String, Object?> ticketJson(
  int id, {
  String status = 'OPEN',
  String priority = 'MEDIUM',
  bool overdue = false,
  String? resolutionNote,
}) => {
  'id': id,
  'tenantId': 3,
  'tenantName': 'Shop Demo',
  'createdBy': 12,
  'assignedTo': null,
  'subject': ' Ticket $id ',
  'description': 'Mô tả $id',
  'status': status,
  'priority': priority,
  'isSecurityRelated': id.isEven,
  'securityAuditLogId': null,
  'resolutionNote': resolutionNote,
  'slaDueAt': '2026-10-23T02:00:00Z',
  'overdue': overdue,
  'createdAt': '2026-10-21T02:00:00.123456Z',
  'updatedAt': '2026-10-21T03:00:00Z',
  'resolvedAt': null,
};

/// Ghi lại lời gọi; [failList]: lần `list()` đầu lỗi; [failCreate]: luôn lỗi.
class _Repo extends SupportMockRepository {
  _Repo({this.failList = false, this.failCreate}) : super(clock: () => _now);

  final bool failList;
  final Object? failCreate;
  final listCalls = <TicketStatus?>[];
  NewTicket? created;

  @override
  Future<PageResult<SupportTicket>> list({
    TicketStatus? status,
    int page = 0,
    int size = 20,
  }) {
    listCalls.add(status);
    if (failList && listCalls.length == 1) throw Exception('mất mạng');
    return super.list(status: status, page: page, size: size);
  }

  @override
  Future<SupportTicket> create(NewTicket input) {
    if (failCreate case final e?) throw e;
    created = input;
    return super.create(input);
  }
}

Future<void> _openSupport(
  WidgetTester tester, {
  SupportRepository? repo,
  String email = 'admin@demo.vn',
}) async {
  await loginAs(
    tester,
    email,
    tallView: true,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      if (repo != null) supportRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const Key('menu_support')));
  expect(find.byType(SupportScreen), findsOneWidget);
}

Future<void> _fillTicket(WidgetTester tester, String title, String desc) async {
  await tester.enterText(find.byKey(const Key('ticket_title')), title);
  await tester.enterText(find.byKey(const Key('ticket_description')), desc);
}

Future<void> _submit(WidgetTester tester) async {
  await tapVisible(tester, find.byKey(const Key('ticket_submit')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => MockDelay.enabled = false);

  group('quy tắc T-50', () {
    test('kiểm tra tiêu đề và mô tả', () {
      expect(validateTicketTitle('  '), 'Tiêu đề không được để trống');
      expect(validateTicketTitle('a' * 121), 'Tiêu đề tối đa 120 ký tự');
      expect(validateTicketTitle('a' * 120), isNull);
      expect(validateTicketDescription(null), 'Mô tả không được để trống');
      expect(validateTicketDescription('a' * 2001), isNotNull);
      expect(validateTicketDescription('Lỗi đồng bộ'), isNull);
    });

    test('parse SupportTicketResponse: trạng thái, ưu tiên, giờ địa '
        'phương; giá trị lạ không làm hỏng', () {
      final t = SupportTicket.fromJson(
        ticketJson(
          8,
          status: 'IN_PROGRESS',
          priority: 'CRITICAL',
          overdue: true,
          resolutionNote: '  ',
        ),
      );
      expect(t.id, 8);
      expect(t.code, '#8');
      expect(t.subject, 'Ticket 8');
      expect(t.status, TicketStatus.inProgress);
      expect(t.priority, TicketPriority.critical);
      expect(t.securityRelated, isTrue);
      expect(t.overdue, isTrue);
      expect(t.resolutionNote, isNull);
      expect(
        t.createdAt.isAtSameMomentAs(
          DateTime.utc(2026, 10, 21, 2, 0, 0, 123, 456),
        ),
        isTrue,
      );
      expect(t.createdAt.isUtc, isFalse);
      expect(
        t.slaDueAt!.isAtSameMomentAs(DateTime.utc(2026, 10, 23, 2)),
        isTrue,
      );

      final odd = SupportTicket.fromJson({
        'id': '9',
        'status': 'closed',
        'priority': null,
        'overdue': null,
      });
      expect(odd.id, 9);
      expect(odd.status, TicketStatus.unknown);
      expect(odd.priority, TicketPriority.medium);
      expect(odd.overdue, isFalse);
      expect(odd.slaDueAt, isNull);
    });
  });

  group('SupportRemoteRepository', () {
    test('list gửi page/size/status, tất cả thì không gửi status', () async {
      final backend = FakeBackend(
        (o) async =>
            (200, pageJson([ticketJson(1), ticketJson(2)], totalPages: 2)),
      );
      final repo = SupportRemoteRepository(fakeDio(backend));

      final page = await repo.list(status: TicketStatus.inProgress, page: 1);
      expect(backend.requests.last.path, ApiPaths.supportTickets);
      expect(backend.requests.last.queryParameters, {
        'page': 1,
        'size': 20,
        'status': 'IN_PROGRESS',
      });
      expect([for (final t in page.items) t.id], [1, 2]);

      await repo.list();
      expect(
        backend.requests.last.queryParameters.containsKey('status'),
        isFalse,
      );
    });

    test('create gửi đúng body, lỗi BE ra ApiException kèm message', () async {
      Object? reply = ok(ticketJson(5));
      var status = 201;
      final backend = FakeBackend((o) async => (status, reply));
      final repo = SupportRemoteRepository(fakeDio(backend));

      final t = await repo.create(
        const NewTicket(
          subject: '  [TEST mobile] Lỗi  ',
          description: ' Mô tả ',
          priority: TicketPriority.high,
          securityRelated: true,
        ),
      );
      expect(backend.requests.last.method, 'POST');
      expect(backend.requests.last.data, {
        'subject': '[TEST mobile] Lỗi',
        'description': 'Mô tả',
        'priority': 'HIGH',
        'isSecurityRelated': true,
      });
      expect(t.id, 5);

      status = 400;
      reply = apiError('Độ ưu tiên không hợp lệ');
      await expectLater(
        repo.create(const NewTicket(subject: 'a', description: 'b')),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Độ ưu tiên không hợp lệ',
          ),
        ),
      );
    });
  });

  testWidgets('M-50: Manager (staff) cũng thấy Yêu cầu hỗ trợ', (tester) async {
    await _openSupport(tester, email: 'staff@demo.vn');
    expect(find.byKey(const Key('ticket_1042')), findsOneWidget);
  });

  testWidgets('T-50: hàng có trạng thái, Quá hạn, ưu tiên; lọc trạng thái '
      'gửi lên repository', (tester) async {
    final repo = _Repo();
    await _openSupport(tester, repo: repo);

    expect(find.byType(SoMockBanner), findsOneWidget);
    // Mới tạo trước.
    expect(
      tester.getTopLeft(find.byKey(const Key('ticket_1039'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('ticket_1042'))).dy),
    );
    expect(find.byKey(const Key('ticket_overdue_1042')), findsOneWidget);
    expect(find.byKey(const Key('ticket_overdue_1041')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('ticket_meta_1042'))).data,
      startsWith('#1042 · Ưu tiên Cao · '),
    );

    await tester.tap(find.byKey(const Key('ticket_filter_resolved')));
    await tester.pumpAndSettle();
    expect(repo.listCalls.last, TicketStatus.resolved);
    expect(find.byKey(const Key('ticket_1038')), findsOneWidget);
    expect(find.byKey(const Key('ticket_1042')), findsNothing);

    await tester.tap(find.byKey(const Key('ticket_filter_inProgress')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ticket_1041')), findsOneWidget);
    expect(find.byKey(const Key('ticket_1038')), findsNothing);

    await tester.tap(find.byKey(const Key('ticket_filter_all')));
    await tester.pumpAndSettle();
    expect(repo.listCalls.last, isNull);
    expect(find.byKey(const Key('ticket_1038')), findsOneWidget);
  });

  testWidgets('T-50: chi tiết có mô tả, ưu tiên, hạn xử lý, ghi chú xử lý', (
    tester,
  ) async {
    await _openSupport(tester);
    await tapVisible(tester, find.byKey(const Key('ticket_1038')));
    expect(find.byType(SupportTicketScreen), findsOneWidget);
    expect(find.text('Cửa hàng có 2 shop TikTok, muốn nối cả hai.'), findsOne);
    expect(find.text('Thấp'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('ticket_resolution')),
        matching: find.textContaining('mỗi cửa hàng kết nối một shop'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('ticket_1042')));
    expect(
      find.descendant(
        of: find.byKey(const Key('ticket_sla')),
        matching: find.textContaining('Quá hạn'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('ticket_resolution')),
        matching: find.textContaining('chưa ghi chú'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('T-50: form kiểm tra trống; gửi đủ trường, về Tất cả và báo '
      'đã gửi', (tester) async {
    final repo = _Repo();
    await _openSupport(tester, repo: repo);
    await tester.tap(find.byKey(const Key('ticket_filter_resolved')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ticket_create')));
    await tester.pumpAndSettle();
    await _submit(tester);
    expect(find.text('Tiêu đề không được để trống'), findsOneWidget);
    expect(find.text('Mô tả không được để trống'), findsOneWidget);
    expect(repo.created, isNull);

    await _fillTicket(tester, 'Không in được vận đơn', 'Bấm In thì báo lỗi.');
    await tapVisible(tester, find.byKey(const Key('ticket_priority_critical')));
    await tapVisible(tester, find.byKey(const Key('ticket_security')));
    await _submit(tester);

    expect(repo.created?.subject, 'Không in được vận đơn');
    expect(repo.created?.priority, TicketPriority.critical);
    expect(repo.created?.securityRelated, isTrue);
    expect(find.byType(SoBottomSheet), findsNothing);
    expect(find.text('Đã gửi yêu cầu hỗ trợ'), findsOneWidget);
    expect(repo.listCalls.last, isNull);
    expect(find.byKey(const Key('ticket_1043')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('ticket_1043'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('ticket_1039'))).dy),
    );
  });

  testWidgets('T-50: ưu tiên mặc định Trung bình; tiêu đề dừng ở 120 ký tự', (
    tester,
  ) async {
    final repo = _Repo();
    await _openSupport(tester, repo: repo);
    await tester.tap(find.byKey(const Key('ticket_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ticket_title')), 'a' * 150);
    await tester.pump();
    expect(find.text('a' * 120), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ticket_description')), 'b');
    await _submit(tester);
    expect(repo.created?.priority, TicketPriority.medium);
    expect(repo.created?.securityRelated, isFalse);
  });

  testWidgets('T-50: gửi lỗi -> banner có message BE, giữ chữ đã nhập', (
    tester,
  ) async {
    await _openSupport(
      tester,
      repo: _Repo(
        failCreate: const ApiException(
          type: ApiErrorType.validation,
          message: 'Độ ưu tiên không hợp lệ',
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('ticket_create')));
    await tester.pumpAndSettle();
    await _fillTicket(tester, 'Tiêu đề A', 'Mô tả B');
    await _submit(tester);

    expect(find.byKey(const Key('ticket_submit_error')), findsOneWidget);
    expect(find.text('Độ ưu tiên không hợp lệ'), findsOneWidget);
    expect(find.text('Tiêu đề A'), findsOneWidget);
    expect(find.byType(SoBottomSheet), findsOneWidget);
  });

  testWidgets('T-50: lỗi tải -> Thử lại', (tester) async {
    final repo = _Repo(failList: true);
    await _openSupport(tester, repo: repo);
    expect(find.byKey(const Key('ticket_error')), findsOneWidget);

    await tapVisible(tester, find.text('Thử lại'));
    expect(repo.listCalls, hasLength(2));
    expect(find.byKey(const Key('ticket_1042')), findsOneWidget);
  });

  testWidgets('T-50 và chi tiết vừa 360dp, chữ phóng 1.3', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openSupport(tester);
    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.byKey(const Key('ticket_1042')));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ticket_create')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
