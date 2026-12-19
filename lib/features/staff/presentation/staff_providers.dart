import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/invitation_repositories.dart';
import '../data/my_invitation_repositories.dart';
import '../data/staff_mock_repository.dart';
import '../data/staff_remote_repository.dart';
import '../domain/invitation.dart';
import '../domain/staff.dart';

/// `false`: T-20 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final staffUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.staff),
);

final staffRepositoryProvider = Provider<StaffRepository>(
  (ref) => ref.watch(staffUseRemoteProvider)
      ? StaffRemoteRepository(ref.watch(dioProvider))
      : StaffMockRepository(),
);

/// Danh sách đã sắp xếp (chủ cửa hàng → đang hoạt động → đã khóa).
final staffListProvider = FutureProvider.autoDispose<List<StaffMember>>(
  (ref) async => sortStaff(await ref.watch(staffRepositoryProvider).list()),
);

/// Lời mời đi chung cờ `staff` (cùng `auth-service`).
final invitationRepositoryProvider = Provider<InvitationRepository>(
  (ref) => ref.watch(staffUseRemoteProvider)
      ? InvitationRemoteRepository(ref.watch(dioProvider))
      : InvitationMockRepository(clock: ref.watch(clockProvider)),
);

final invitationListProvider =
    FutureProvider.autoDispose<List<ManagerInvitation>>((ref) async {
      final list = await ref.watch(invitationRepositoryProvider).list();
      return InvitationRules.sorted(list, ref.read(clockProvider)());
    });

/// Lời mời gửi tới tài khoản đang đăng nhập (A-06), cùng cờ `staff`.
final myInvitationRepositoryProvider = Provider<MyInvitationRepository>(
  (ref) => ref.watch(staffUseRemoteProvider)
      ? MyInvitationRemoteRepository(
          ref.watch(dioProvider),
          refresher: ref.watch(tokenRefresherProvider),
        )
      : MyInvitationMockRepository(clock: ref.watch(clockProvider)),
);

final myInvitationListProvider =
    FutureProvider.autoDispose<List<ManagerInvitation>>((ref) async {
      final list = await ref.watch(myInvitationRepositoryProvider).list();
      return InvitationRules.sorted(list, ref.read(clockProvider)());
    });
