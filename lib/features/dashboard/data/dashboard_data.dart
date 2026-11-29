/// Cảnh báo AI ở M-10.
///
/// ⚠️ BE (`ae83b09`) chưa có API cảnh báo: chỉ chế độ mock hiện danh sách
/// mẫu [mockAiAlerts]; BE thật thì nhóm "Cảnh báo AI" ghi "Sắp có".
enum AiAlertType { lowStock, priceAnomaly, demandSpike }

class AiAlert {
  const AiAlert({
    required this.type,
    required this.title,
    required this.detail,
  });

  final AiAlertType type;
  final String title;
  final String detail;
}

const mockAiAlerts = [
  AiAlert(
    type: AiAlertType.lowStock,
    title: 'Áo thun basic Trắng/L sắp hết',
    detail: 'Còn 3 sản phẩm có thể bán, dự kiến hết trong 2 ngày.',
  ),
  AiAlert(
    type: AiAlertType.priceAnomaly,
    title: 'Giá Quần jean Size 31 chênh lệch',
    detail: 'Giá trên TikTok Shop thấp hơn Shopee 18%.',
  ),
  AiAlert(
    type: AiAlertType.demandSpike,
    title: 'Túi tote canvas tăng nhu cầu',
    detail: 'Dự báo bán gấp 2 lần tuần trước.',
  ),
];
