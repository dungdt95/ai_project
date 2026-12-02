import 'package:flutter/material.dart';
import '../../core/utils/payment_method.dart';

/// Loại ví. Lưu dạng chuỗi trong cột `wallets.type`.
class WalletTypes {
  static const cash = 'cash';
  static const bank = 'bank';
  static const ewallet = 'ewallet';
  static const credit = 'credit';

  static const all = [cash, bank, ewallet, credit];

  static String label(String type) {
    switch (type) {
      case cash:
        return 'Tiền mặt';
      case bank:
        return 'Tài khoản ngân hàng';
      case ewallet:
        return 'Ví điện tử';
      case credit:
        return 'Thẻ tín dụng';
      default:
        return 'Ví';
    }
  }

  static IconData icon(String type) {
    switch (type) {
      case cash:
        return Icons.payments_outlined;
      case bank:
        return Icons.account_balance_outlined;
      case ewallet:
        return Icons.phone_android;
      case credit:
        return Icons.credit_card;
      default:
        return Icons.account_balance_wallet_outlined;
    }
  }

  /// `payment_method` ghi kèm giao dịch để tương thích với dữ liệu/báo cáo cũ.
  static String paymentMethod(String type) {
    switch (type) {
      case cash:
        return PaymentMethods.cash;
      case credit:
        return PaymentMethods.credit;
      default:
        return PaymentMethods.qr;
    }
  }
}

class Wallet {
  final int? id;
  final String name;
  final String type;
  final double initialBalance; // credit: số âm = dư nợ ban đầu
  final double? creditLimit;
  final int? statementDay;
  final String? icon;
  final String? color;
  final bool isDefault;
  final bool isArchived;
  final int sortOrder;
  final String createdAt;

  const Wallet({
    this.id,
    required this.name,
    required this.type,
    this.initialBalance = 0,
    this.creditLimit,
    this.statementDay,
    this.icon,
    this.color,
    this.isDefault = false,
    this.isArchived = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  bool get isCredit => type == WalletTypes.credit;
  String get paymentMethod => WalletTypes.paymentMethod(type);

  factory Wallet.fromMap(Map<String, dynamic> m) => Wallet(
        id: m['id'] as int?,
        name: m['name'] as String,
        type: m['type'] as String,
        initialBalance: (m['initial_balance'] as num? ?? 0).toDouble(),
        creditLimit: (m['credit_limit'] as num?)?.toDouble(),
        statementDay: m['statement_day'] as int?,
        icon: m['icon'] as String?,
        color: m['color'] as String?,
        isDefault: (m['is_default'] as int? ?? 0) == 1,
        isArchived: (m['is_archived'] as int? ?? 0) == 1,
        sortOrder: m['sort_order'] as int? ?? 0,
        createdAt: m['created_at'] as String? ?? DateTime.now().toIso8601String(),
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'type': type,
        'initial_balance': initialBalance,
        'credit_limit': creditLimit,
        'statement_day': statementDay,
        'icon': icon,
        'color': color,
        'is_default': isDefault ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'sort_order': sortOrder,
        'created_at': createdAt,
      };
}

/// Ví kèm số dư hiện tại (credit: âm = đang nợ).
class WalletBalance {
  final Wallet wallet;
  final double balance;
  const WalletBalance(this.wallet, this.balance);

  /// Dư nợ của ví credit (dương = đang nợ, âm = trả dư).
  double get debt => -balance;

  /// Hạn mức còn lại; null nếu không phải credit hoặc chưa đặt hạn mức.
  double? get availableCredit {
    final limit = wallet.creditLimit;
    if (!wallet.isCredit || limit == null) return null;
    return limit - debt;
  }
}
