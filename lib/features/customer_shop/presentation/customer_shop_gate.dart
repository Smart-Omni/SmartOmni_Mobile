import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/customer_shop.dart';
import 'customer_shop_providers.dart';

/// Phiên khách chưa gắn cửa hàng (khách đăng ký không nhập mã, máy mới):
/// - đúng một cửa hàng (không bị khóa): tự chuyển sang cửa hàng đó;
/// - nhiều cửa hàng: mở C-00 để chọn (một lần mỗi tài khoản);
/// - chưa có cửa hàng: các màn hiện `NoShopState` (tham gia theo mã).
///
/// Trong lúc này các provider loyalty không gọi API (`currentShopProvider`
/// trả `null`), vì BE trả 403 khi token thiếu tenant.
class CustomerShopGate extends ConsumerStatefulWidget {
  const CustomerShopGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CustomerShopGate> createState() => _CustomerShopGateState();
}

class _CustomerShopGateState extends ConsumerState<CustomerShopGate> {
  /// Tài khoản (userId) đã được xử lý, để không mở C-00 lặp lại.
  int? _handledFor;

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(
      currentSessionProvider.select(
        (s) => s != null && s.role.isCustomer && s.tenantId == null
            ? s.userId
            : null,
      ),
    );
    if (userId != null && userId != _handledFor) {
      final shops = ref.watch(myShopsProvider).value;
      if (shops != null) {
        _handledFor = userId;
        WidgetsBinding.instance.addPostFrameCallback((_) => _resolve(shops));
      }
    }
    return widget.child;
  }

  Future<void> _resolve(List<CustomerShop> shops) async {
    if (!mounted) return;
    if (shops.length == 1 && !shops.single.locked) {
      try {
        await ref
            .read(authControllerProvider.notifier)
            .switchShop(shops.single.code);
      } catch (_) {
        // Không chuyển được: NoShopState vẫn mời khách chọn cửa hàng.
      }
    } else if (shops.length > 1) {
      unawaited(context.push(Routes.customerShops));
    }
  }
}
