import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/input_formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../l10n/l10n.dart';
import 'shop_join.dart';

/// `false` trong widget test: không mở camera thật (plugin không chạy ở
/// môi trường test), màn chỉ dựng khung.
final cameraScannerEnabledProvider = Provider<bool>((ref) => true);

/// Quét mã cửa hàng (dự phòng khi camera của máy không mở app bằng link):
/// full màn camera, khung quét, đèn flash, nhập mã cửa hàng bằng tay.
/// Quét được link cửa hàng thì ghi vào [pendingShopJoinProvider], để
/// [ShopJoinCoordinator] làm như deep link.
class ShopScanScreen extends ConsumerStatefulWidget {
  const ShopScanScreen({super.key});

  @override
  ConsumerState<ShopScanScreen> createState() => ShopScanScreenState();
}

class ShopScanScreenState extends ConsumerState<ShopScanScreen> {
  MobileScannerController? _controller;

  /// Mã lạ vừa báo, để không báo lại liên tục khi camera vẫn thấy nó.
  String? _rejected;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(cameraScannerEnabledProvider)) {
      _controller = MobileScannerController(
        formats: const [BarcodeFormat.qrCode],
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// Một mã camera đọc được. Public để widget test gọi thay camera.
  void handleCode(String raw) {
    if (_done) return;
    if (ref.read(pendingShopJoinProvider.notifier).offerLink(raw)) {
      _done = true;
      unawaited(_controller?.stop());
      return;
    }
    if (raw == _rejected) return;
    _rejected = raw;
    showSoToast(context, context.l10n.shopScanNotSmartOmni);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw != null && raw.isNotEmpty) {
        handleCode(raw);
        return;
      }
    }
  }

  Future<void> _enterCode() async {
    final code = await showSoBottomSheet<String>(
      context: context,
      builder: (_) => const _ManualCodeSheet(),
    );
    if (code == null || !mounted) return;
    _done = true;
    unawaited(_controller?.stop());
    ref.read(pendingShopJoinProvider.notifier).set(code);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final l10n = context.l10n;
    final controller = _controller;
    final onDark = context.textTheme.bodyMedium?.copyWith(color: c.onBrand);

    return Scaffold(
      backgroundColor: c.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (controller != null)
            MobileScanner(
              controller: controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) =>
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                  ? _PermissionDenied(onEnterCode: _enterCode)
                  : _CameraError(
                      message: l10n.shopScanCameraError,
                      onEnterCode: _enterCode,
                    ),
            ),
          const IgnorePointer(child: _ScanFrame()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(SoSpace.s16),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const Key('scan_close'),
                        tooltip: l10n.close,
                        color: c.onBrand,
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => context.pop(),
                      ),
                      Expanded(
                        child: Text(
                          l10n.shopScanTitle,
                          textAlign: TextAlign.center,
                          style: context.textTheme.titleMedium?.copyWith(
                            color: c.onBrand,
                          ),
                        ),
                      ),
                      if (controller != null)
                        ValueListenableBuilder<MobileScannerState>(
                          valueListenable: controller,
                          builder: (context, state, _) {
                            final on = state.torchState == TorchState.on;
                            return IconButton(
                              key: const Key('scan_torch'),
                              tooltip: l10n.shopScanTorch,
                              color: c.onBrand,
                              isSelected: on,
                              icon: Icon(
                                on
                                    ? LucideIcons.flashlight
                                    : LucideIcons.flashlightOff,
                              ),
                              onPressed:
                                  state.torchState == TorchState.unavailable
                                  ? null
                                  : controller.toggleTorch,
                            );
                          },
                        )
                      else
                        const SizedBox(width: SoSize.touch),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    l10n.shopScanHint,
                    textAlign: TextAlign.center,
                    style: onDark,
                  ),
                  const SizedBox(height: SoSpace.s16),
                  SoButton.secondary(
                    key: const Key('scan_enter_code'),
                    label: l10n.shopScanEnterCode,
                    icon: LucideIcons.keyboard,
                    expand: true,
                    onPressed: _enterCode,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Khung vuông giữa màn: 4 góc trắng.
class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Center(
      child: SizedBox.square(
        dimension: 240,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: SoShape.squircle(
              SoRadius.lgAll,
            ).copyWith(side: BorderSide(color: c.onBrand, width: 3)),
          ),
        ),
      ),
    );
  }
}

/// Bị từ chối quyền camera: hướng dẫn mở Cài đặt, kèm nhập mã tay.
class _PermissionDenied extends StatelessWidget {
  const _PermissionDenied({required this.onEnterCode});

  final VoidCallback onEnterCode;

  @override
  Widget build(BuildContext context) => _CameraError(
    key: const Key('scan_permission_denied'),
    title: context.l10n.shopScanPermissionTitle,
    message: context.l10n.shopScanPermissionMessage,
    onEnterCode: onEnterCode,
  );
}

class _CameraError extends StatelessWidget {
  const _CameraError({
    super.key,
    this.title,
    required this.message,
    required this.onEnterCode,
  });

  final String? title;
  final String message;
  final VoidCallback onEnterCode;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return ColoredBox(
      color: c.ink,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(SoSpace.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.cameraOff, color: c.onBrand, size: 40),
              const SizedBox(height: SoSpace.s16),
              if (title != null) ...[
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: context.textTheme.titleMedium?.copyWith(
                    color: c.onBrand,
                  ),
                ),
                const SizedBox(height: SoSpace.s8),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMedium?.copyWith(color: c.onBrand),
              ),
              const SizedBox(height: SoSpace.s16),
              SoButton.secondary(
                label: context.l10n.shopScanEnterCode,
                icon: LucideIcons.keyboard,
                onPressed: onEnterCode,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nhập mã cửa hàng (subdomain) bằng tay; trả mã đã chuẩn hóa.
class _ManualCodeSheet extends StatefulWidget {
  const _ManualCodeSheet();

  @override
  State<_ManualCodeSheet> createState() => _ManualCodeSheetState();
}

class _ManualCodeSheetState extends State<_ManualCodeSheet> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_code.text.trim().toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SoBottomSheet(
      title: l10n.shopScanEnterCode,
      secondary: SoButton.secondary(
        label: l10n.cancel,
        onPressed: () => Navigator.of(context).pop(),
      ),
      primary: SoButton(
        key: const Key('scan_code_submit'),
        label: l10n.shopScanContinue,
        onPressed: _submit,
      ),
      child: Form(
        key: _formKey,
        child: SoTextField(
          key: const Key('scan_code'),
          label: l10n.valShopCodeField,
          controller: _code,
          hint: l10n.exampleHint('taobao123'),
          mono: true,
          inputFormatters: subdomainFormatters,
          textInputAction: TextInputAction.done,
          validator: Validators.subdomain,
          onSubmitted: (_) => _submit(),
        ),
      ),
    );
  }
}
