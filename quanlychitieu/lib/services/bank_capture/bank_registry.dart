/// Thông tin ứng dụng ngân hàng/ví điện tử được hỗ trợ đọc thông báo biến động số dư.
class BankAppInfo {
  final String packageName;
  final String code;
  final String name;
  final bool isPriority;
  final String defaultWalletType; // 'bank' | 'ewallet'

  const BankAppInfo({
    required this.packageName,
    required this.code,
    required this.name,
    this.isPriority = false,
    this.defaultWalletType = 'bank',
  });
}

/// Danh bạ ngân hàng và ví điện tử phổ biến tại Việt Nam (thuần Dart).
class BankRegistry {
  static const List<BankAppInfo> all = [
    BankAppInfo(
      packageName: 'com.tpb.mb.gprsandroid',
      code: 'TPB',
      name: 'TPBank',
      isPriority: true,
    ),
    BankAppInfo(
      packageName: 'com.mbmobile',
      code: 'MB',
      name: 'MB Bank',
      isPriority: true,
    ),
    BankAppInfo(
      packageName: 'vn.com.techcombank.bb.app',
      code: 'TCB',
      name: 'Techcombank',
      isPriority: true,
    ),
    BankAppInfo(
      packageName: 'com.VCB',
      code: 'VCB',
      name: 'Vietcombank',
    ),
    BankAppInfo(
      packageName: 'com.vnpay.bidv',
      code: 'BIDV',
      name: 'BIDV',
    ),
    BankAppInfo(
      packageName: 'com.vietinbank.ipay',
      code: 'CTG',
      name: 'VietinBank',
    ),
    BankAppInfo(
      packageName: 'mobile.acb.com.vn',
      code: 'ACB',
      name: 'ACB',
    ),
    BankAppInfo(
      packageName: 'com.vnpay.vpbankonline',
      code: 'VPB',
      name: 'VPBank',
    ),
    BankAppInfo(
      packageName: 'com.vib.myvib2',
      code: 'VIB',
      name: 'VIB',
    ),
    BankAppInfo(
      packageName: 'com.sacombank.mbanking',
      code: 'STB',
      name: 'Sacombank',
    ),
    BankAppInfo(
      packageName: 'com.vnpay.Agribank3g',
      code: 'AGR',
      name: 'Agribank',
    ),
    BankAppInfo(
      packageName: 'vn.shb.mbanking',
      code: 'SHB',
      name: 'SHB',
    ),
    BankAppInfo(
      packageName: 'com.vnpay.hdbank',
      code: 'HDB',
      name: 'HDBank',
    ),
    BankAppInfo(
      packageName: 'com.ocb.omni',
      code: 'OCB',
      name: 'OCB',
    ),
    BankAppInfo(
      packageName: 'com.mservice.momotransfer',
      code: 'MOMO',
      name: 'MoMo',
      defaultWalletType: 'ewallet',
    ),
    BankAppInfo(
      packageName: 'vn.com.vng.zalopay',
      code: 'ZLP',
      name: 'ZaloPay',
      defaultWalletType: 'ewallet',
    ),
  ];

  static final Map<String, BankAppInfo> _byPackage = {
    for (final b in all) b.packageName: b,
  };

  static BankAppInfo? findByPackage(String packageName) => _byPackage[packageName];

  /// Danh sách package mặc định bật khi người dùng kích hoạt tính năng.
  static List<String> get defaultEnabledPackages => [
        for (final b in all) b.packageName,
      ];
}
