import 'package:flutter/material.dart';

/// Token màu của SmartOmni (docs/DESIGN.md bản 3 – Mono + Glass).
///
/// Là một [ThemeExtension] để sau này thêm bản tối chỉ bằng một bộ giá trị
/// mới. Widget lấy màu qua `SoColors.of(context)` hoặc `context.soColors`,
/// không gõ mã màu trực tiếp.
@immutable
class SoColors extends ThemeExtension<SoColors> {
  const SoColors({
    required this.ground,
    required this.ambientGlow,
    required this.surface,
    required this.border,
    required this.borderStrong,
    required this.focus,
    required this.fill,
    required this.fillStrong,
    required this.glassThin,
    required this.glassRegular,
    required this.glassThick,
    required this.glassStroke,
    required this.ink,
    required this.ink2,
    required this.muted,
    required this.brand,
    required this.brandPress,
    required this.brandTint,
    required this.onBrand,
    required this.info,
    required this.infoTint,
    required this.success,
    required this.successTint,
    required this.warning,
    required this.warningTint,
    required this.danger,
    required this.dangerTint,
    required this.onDanger,
    required this.held,
    required this.shopee,
    required this.tiktok,
    required this.scrim,
    required this.shadowTint,
    required this.tierStandardBg,
    required this.tierStandardInk,
    required this.tierGoldBg,
    required this.tierGoldInk,
    required this.tierPlatinumBg,
    required this.tierPlatinumInk,
    required this.tierDiamondBg,
    required this.tierDiamondInk,
  });

  /// Nền màn hình (Scaffold), nằm dưới `SoAmbientBackground`.
  final Color ground;

  /// Một vệt sáng xám rất nhẹ của nền. Chỉ dùng trong `SoAmbientBackground`.
  final Color ambientGlow;

  /// Thẻ đặc, nhóm danh sách, ô nhập.
  final Color surface;

  /// Viền thẻ, viền ô nhập, viền ngoài mảnh của kính.
  final Color border;

  /// Viền nút viền (outline).
  final Color borderStrong;

  /// Viền ô nhập khi focus (không có vòng màu).
  final Color focus;

  /// Secondary: nút phụ, chip chưa chọn, CodeTag, rãnh segmented, skeleton.
  final Color fill;

  /// Nút phụ khi nhấn, nút vô hiệu, tay kéo sheet, đường chia.
  final Color fillStrong;

  /// Kính mỏng: AppBar khi cuộn, toast.
  final Color glassThin;

  /// Kính thường: thanh tab nổi, thẻ nổi bật.
  final Color glassRegular;

  /// Kính dày: bottom sheet.
  final Color glassThick;

  /// Viền trong 1px của mọi tấm kính.
  final Color glassStroke;

  /// Chữ chính, chip đang chọn.
  final Color ink;

  /// Chữ phụ, nhãn ô nhập.
  final Color ink2;

  /// Chú thích, thời gian, placeholder. Chỉ trên nền đặc hoặc kính dày.
  final Color muted;

  /// Mực đen (primary của web): nút chính, tab đang chọn, liên kết.
  final Color brand;

  /// Nút chính khi nhấn.
  final Color brandPress;

  /// Muted của web: nền thông tin, nhãn AI, dải "Dữ liệu mẫu", viên tab
  /// đang chọn.
  final Color brandTint;
  final Color onBrand;

  /// Đơn đang vận chuyển.
  final Color info;
  final Color infoTint;

  final Color success;
  final Color successTint;
  final Color warning;
  final Color warningTint;
  final Color danger;
  final Color dangerTint;
  final Color onDanger;

  /// Phần hàng đang giữ chỗ trên thanh tồn kho. Không dùng làm màu chữ.
  final Color held;

  /// Chỉ dùng cho chấm tròn 8px cạnh chữ "Shopee".
  final Color shopee;

  /// Chỉ dùng cho chấm tròn 8px cạnh chữ "TikTok Shop".
  final Color tiktok;

  /// Lớp phủ sau sheet, kèm làm mờ nền.
  final Color scrim;

  /// Màu gốc của mọi bóng (xem `SoShadow`).
  final Color shadowTint;

  final Color tierStandardBg;
  final Color tierStandardInk;
  final Color tierGoldBg;
  final Color tierGoldInk;
  final Color tierPlatinumBg;
  final Color tierPlatinumInk;
  final Color tierDiamondBg;
  final Color tierDiamondInk;

  static const light = SoColors(
    ground: Color(0xFFFAFAFA),
    ambientGlow: Color(0xFFE8E8E8),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE5E5E5),
    borderStrong: Color(0xFFD4D4D4),
    focus: Color(0xFFB5B5B5),
    fill: Color(0xFFF0F0F0),
    fillStrong: Color(0xFFE5E5E5),
    glassThin: Color(0x99FFFFFF), // α 60%
    glassRegular: Color(0xA8FFFFFF), // α 66%
    glassThick: Color(0xB8FFFFFF), // α 72%
    glassStroke: Color(0xCCFFFFFF), // α 80%
    ink: Color(0xFF171717),
    ink2: Color(0xFF404040),
    muted: Color(0xFF737373),
    brand: Color(0xFF171717),
    brandPress: Color(0xFF333333),
    brandTint: Color(0xFFF5F5F5),
    onBrand: Color(0xFFFFFFFF),
    info: Color(0xFF1F64C8),
    infoTint: Color(0xFFE4EEFC),
    success: Color(0xFF1E7B45),
    successTint: Color(0xFFE3F4EA),
    warning: Color(0xFF9A5B00),
    warningTint: Color(0xFFFDF0DA),
    danger: Color(0xFFC42A2A),
    dangerTint: Color(0xFFFFF1F2),
    onDanger: Color(0xFFFFFFFF),
    held: Color(0xFFC48A3A),
    shopee: Color(0xFFEE4D2D),
    tiktok: Color(0xFF111111),
    scrim: Color(0x47171717), // α 28%
    shadowTint: Color(0xFF171717),
    tierStandardBg: Color(0xFFF0F0F0),
    tierStandardInk: Color(0xFF404040),
    tierGoldBg: Color(0xFFE5E5E5),
    tierGoldInk: Color(0xFF171717),
    tierPlatinumBg: Color(0xFF404040),
    tierPlatinumInk: Color(0xFFFFFFFF),
    tierDiamondBg: Color(0xFF171717),
    tierDiamondInk: Color(0xFFFFFFFF),
  );

  static SoColors of(BuildContext context) =>
      Theme.of(context).extension<SoColors>() ?? light;

  List<Color> get _values => [
    ground,
    ambientGlow,
    surface,
    border,
    borderStrong,
    focus,
    fill,
    fillStrong,
    glassThin,
    glassRegular,
    glassThick,
    glassStroke,
    ink,
    ink2,
    muted,
    brand,
    brandPress,
    brandTint,
    onBrand,
    info,
    infoTint,
    success,
    successTint,
    warning,
    warningTint,
    danger,
    dangerTint,
    onDanger,
    held,
    shopee,
    tiktok,
    scrim,
    shadowTint,
    tierStandardBg,
    tierStandardInk,
    tierGoldBg,
    tierGoldInk,
    tierPlatinumBg,
    tierPlatinumInk,
    tierDiamondBg,
    tierDiamondInk,
  ];

  static SoColors _fromValues(List<Color> v) => SoColors(
    ground: v[0],
    ambientGlow: v[1],
    surface: v[2],
    border: v[3],
    borderStrong: v[4],
    focus: v[5],
    fill: v[6],
    fillStrong: v[7],
    glassThin: v[8],
    glassRegular: v[9],
    glassThick: v[10],
    glassStroke: v[11],
    ink: v[12],
    ink2: v[13],
    muted: v[14],
    brand: v[15],
    brandPress: v[16],
    brandTint: v[17],
    onBrand: v[18],
    info: v[19],
    infoTint: v[20],
    success: v[21],
    successTint: v[22],
    warning: v[23],
    warningTint: v[24],
    danger: v[25],
    dangerTint: v[26],
    onDanger: v[27],
    held: v[28],
    shopee: v[29],
    tiktok: v[30],
    scrim: v[31],
    shadowTint: v[32],
    tierStandardBg: v[33],
    tierStandardInk: v[34],
    tierGoldBg: v[35],
    tierGoldInk: v[36],
    tierPlatinumBg: v[37],
    tierPlatinumInk: v[38],
    tierDiamondBg: v[39],
    tierDiamondInk: v[40],
  );

  /// Bộ token chỉ thay qua bản sáng/tối, nên không cần đổi từng màu.
  @override
  SoColors copyWith() => this;

  @override
  SoColors lerp(SoColors? other, double t) {
    if (other == null) return this;
    final a = _values;
    final b = other._values;
    return _fromValues([
      for (var i = 0; i < a.length; i++) Color.lerp(a[i], b[i], t)!,
    ]);
  }
}
