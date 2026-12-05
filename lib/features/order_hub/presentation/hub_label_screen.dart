import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../orders/presentation/shipping_label_screen.dart';
import 'order_hub_providers.dart';

/// In vận đơn Shopee: dùng lại M-22 (xem trước, Chia sẻ PDF, In) với PDF
/// thật của `shipping-document`.
class HubLabelScreen extends ConsumerWidget {
  const HubLabelScreen({super.key, required this.orderSn});

  final String orderSn;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShippingLabelScreen(
    orderCode: orderSn,
    label: hubLabelProvider(orderSn),
    mock: !ref.watch(orderHubUseRemoteProvider),
  );
}
