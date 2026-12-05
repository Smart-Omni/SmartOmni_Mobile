import '../../store_profile/domain/store_profile.dart';
import '../domain/registration.dart';

/// Tài khoản khách đăng ký ở chế độ mock.
class MockCustomerAccount {
  const MockCustomerAccount({
    required this.userId,
    required this.tenantId,
    required this.request,
  });

  final int userId;

  /// Cửa hàng khách tham gia khi đăng ký; `null` = đăng ký không nhập mã.
  final int? tenantId;
  final RegistrationRequest request;

  String get email => request.email;
  String get password => request.password;
  String? get shopCode => request.shopCode;
}

/// Kho tài khoản khách đăng ký mới, chỉ nằm trong bộ nhớ (tắt app là mất).
/// Đăng nhập mock, cửa hàng mock và điểm mock cùng đọc kho này, để tài khoản
/// mới đăng nhập lại được và chỉ thấy cửa hàng vừa tham gia.
class MockAccountStore {
  final _accounts = <String, MockCustomerAccount>{};

  /// Đăng ký xong, chờ nhập OTP.
  final _pending = <String, MockCustomerAccount>{};
  final _attemptsLeft = <String, int>{};

  /// Cửa hàng khách tham gia thêm qua switch-shop (email -> mã cửa hàng).
  final _joinedShops = <String, List<String>>{};

  /// Mật khẩu đã đổi (Đổi mật khẩu ở C-40), áp cho cả tài khoản demo.
  final _changedPasswords = <String, String>{};

  /// Hồ sơ đã sửa ở màn "Hồ sơ cá nhân" (email -> dữ liệu đã lưu).
  final _profiles =
      <String, ({String fullName, String phone, String avatar})>{};

  /// Gian hàng đã sửa ở "Hồ sơ cửa hàng" (tenantId -> cấu hình). Thẻ hồ sơ
  /// M-50 đọc tên cửa hàng từ đây.
  final storefronts = <int, StorefrontConfig>{};

  static String _key(String email) => email.trim().toLowerCase();

  ({String fullName, String phone, String avatar})? profileOf(String email) =>
      _profiles[_key(email)];

  void saveProfile(
    String email, {
    required String fullName,
    required String phone,
    required String avatar,
  }) => _profiles[_key(email)] = (
    fullName: fullName,
    phone: phone,
    avatar: avatar,
  );

  MockCustomerAccount? find(String? email) =>
      email == null ? null : _accounts[_key(email)];

  MockCustomerAccount? pending(String email) => _pending[_key(email)];

  void addPending(MockCustomerAccount account) {
    _pending[_key(account.email)] = account;
    resetAttempts(account.email);
  }

  void resetAttempts(String email) =>
      _attemptsLeft[_key(email)] = OtpRules.maxAttempts;

  /// Trừ một lượt thử, trả về số lượt còn lại.
  int useAttempt(String email) {
    final left = (_attemptsLeft[_key(email)] ?? 0) - 1;
    _attemptsLeft[_key(email)] = left < 0 ? 0 : left;
    return _attemptsLeft[_key(email)]!;
  }

  int attemptsLeft(String email) => _attemptsLeft[_key(email)] ?? 0;

  /// OTP đúng: tài khoản chờ thành tài khoản dùng được.
  MockCustomerAccount activate(String email) {
    final account = _pending.remove(_key(email))!;
    _attemptsLeft.remove(_key(email));
    _accounts[_key(email)] = account;
    return account;
  }

  /// Id cho tài khoản mới, không trùng tài khoản demo.
  int nextUserId() => 100 + _accounts.length + _pending.length;

  /// Mật khẩu hiện tại của [email]: đã đổi > lúc đăng ký > mật khẩu demo.
  String passwordFor(String email, {required String fallback}) =>
      _changedPasswords[_key(email)] ?? find(email)?.password ?? fallback;

  void changePassword(String email, String password) =>
      _changedPasswords[_key(email)] = password;

  /// Cửa hàng [email] đã tham gia thêm (ngoài cửa hàng có sẵn).
  List<String> joinedShops(String? email) => email == null
      ? const []
      : List.unmodifiable(_joinedShops[_key(email)] ?? const []);

  /// Ghi membership khi khách chuyển sang cửa hàng [code] (giống BE upsert).
  void joinShop(String email, String code) {
    final codes = _joinedShops.putIfAbsent(_key(email), () => []);
    if (!codes.contains(code)) codes.add(code);
  }
}
