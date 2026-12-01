/// Trạng thái thanh toán của hóa đơn (suy ra từ payments + kết chuyển nợ).
enum PaymentStatus { unpaid, partial, paid, carried }

class Invoice {
  final int? id;
  final int roomId;
  final int? tenantId;
  final int month;
  final int year;
  final int rentFee;
  final int internetFee;
  final int elevatorFee;
  final int washingFee;
  final int elecOld;
  final int elecNew;
  final int elecUnitPrice;
  final int waterOld;
  final int waterNew;
  final int waterUnitPrice;
  final bool isPaid;
  final DateTime? paidDate;
  final DateTime createdAt;
  final int extraFee; // âm = giảm trừ
  final String? extraFeeNote;
  final String? notes;
  final String? elecImagePath; // đường dẫn tương đối dưới media/
  final String? waterImagePath;

  /// Nợ cũ được kết chuyển vào hóa đơn này (từ hóa đơn trước).
  final int prevDebt;

  /// id hóa đơn đã nhận kết chuyển nợ của hóa đơn này; khác null = đã "đóng".
  final int? debtCarriedTo;

  /// Tổng đã thu = SUM(payments). KHÔNG phải cột của bảng invoices: được nạp
  /// khi query (cột ảo `paid_amount`) và không bao giờ ghi trong [toMap].
  final int paidAmount;

  Invoice({
    this.id,
    required this.roomId,
    this.tenantId,
    required this.month,
    required this.year,
    required this.rentFee,
    this.internetFee = 0,
    this.elevatorFee = 0,
    this.washingFee = 0,
    this.elecOld = 0,
    this.elecNew = 0,
    this.elecUnitPrice = 3500,
    this.waterOld = 0,
    this.waterNew = 0,
    this.waterUnitPrice = 32000,
    this.isPaid = false,
    this.paidDate,
    DateTime? createdAt,
    this.extraFee = 0,
    this.extraFeeNote,
    this.notes,
    this.elecImagePath,
    this.waterImagePath,
    this.prevDebt = 0,
    this.debtCarriedTo,
    this.paidAmount = 0,
  }) : createdAt = createdAt ?? DateTime.now();

  int get elecUsed => (elecNew - elecOld).clamp(0, 999999);
  int get elecFee => elecUsed * elecUnitPrice;
  int get waterUsed => (waterNew - waterOld).clamp(0, 999999);
  int get waterFee => waterUsed * waterUnitPrice;

  int get total =>
      rentFee +
      internetFee +
      elevatorFee +
      washingFee +
      elecFee +
      waterFee +
      extraFee;

  /// Số phải trả = tiền tháng này + nợ cũ kết chuyển.
  int get amountDue => total + prevDebt;

  /// Còn thiếu (không âm).
  int get remaining {
    final r = amountDue - paidAmount;
    return r < 0 ? 0 : r;
  }

  PaymentStatus get paymentStatus {
    if (debtCarriedTo != null) return PaymentStatus.carried;
    // HĐ không phải trả gì (vd giảm trừ hết) coi như đã thu, tránh kẹt "Chưa thu".
    if (amountDue <= 0) return PaymentStatus.paid;
    if (paidAmount <= 0) return PaymentStatus.unpaid;
    return paidAmount >= amountDue
        ? PaymentStatus.paid
        : PaymentStatus.partial;
  }

  /// Còn phải thu tiền (dùng để quyết định có hiện QR / nhắc nợ không).
  /// HĐ đã thu đủ hoặc đã kết chuyển nợ sang HĐ sau → false.
  bool get needsPayment =>
      paymentStatus != PaymentStatus.carried && remaining > 0;


  Invoice copyWith({
    int? id,
    int? roomId,
    int? tenantId,
    int? month,
    int? year,
    int? rentFee,
    int? internetFee,
    int? elevatorFee,
    int? washingFee,
    int? elecOld,
    int? elecNew,
    int? elecUnitPrice,
    int? waterOld,
    int? waterNew,
    int? waterUnitPrice,
    bool? isPaid,
    DateTime? paidDate,
    bool clearPaidDate = false,
    DateTime? createdAt,
    int? extraFee,
    String? extraFeeNote,
    bool clearExtraFeeNote = false,
    String? notes,
    bool clearNotes = false,
    String? elecImagePath,
    bool clearElecImage = false,
    String? waterImagePath,
    bool clearWaterImage = false,
    int? prevDebt,
    int? debtCarriedTo,
    bool clearDebtCarriedTo = false,
    int? paidAmount,
  }) {
    return Invoice(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      tenantId: tenantId ?? this.tenantId,
      month: month ?? this.month,
      year: year ?? this.year,
      rentFee: rentFee ?? this.rentFee,
      internetFee: internetFee ?? this.internetFee,
      elevatorFee: elevatorFee ?? this.elevatorFee,
      washingFee: washingFee ?? this.washingFee,
      elecOld: elecOld ?? this.elecOld,
      elecNew: elecNew ?? this.elecNew,
      elecUnitPrice: elecUnitPrice ?? this.elecUnitPrice,
      waterOld: waterOld ?? this.waterOld,
      waterNew: waterNew ?? this.waterNew,
      waterUnitPrice: waterUnitPrice ?? this.waterUnitPrice,
      isPaid: isPaid ?? this.isPaid,
      paidDate: clearPaidDate ? null : (paidDate ?? this.paidDate),
      createdAt: createdAt ?? this.createdAt,
      extraFee: extraFee ?? this.extraFee,
      extraFeeNote:
          clearExtraFeeNote ? null : (extraFeeNote ?? this.extraFeeNote),
      notes: clearNotes ? null : (notes ?? this.notes),
      elecImagePath:
          clearElecImage ? null : (elecImagePath ?? this.elecImagePath),
      waterImagePath:
          clearWaterImage ? null : (waterImagePath ?? this.waterImagePath),
      prevDebt: prevDebt ?? this.prevDebt,
      debtCarriedTo:
          clearDebtCarriedTo ? null : (debtCarriedTo ?? this.debtCarriedTo),
      paidAmount: paidAmount ?? this.paidAmount,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'room_id': roomId,
        'tenant_id': tenantId,
        'month': month,
        'year': year,
        'rent_fee': rentFee,
        'internet_fee': internetFee,
        'elevator_fee': elevatorFee,
        'washing_fee': washingFee,
        'elec_old': elecOld,
        'elec_new': elecNew,
        'elec_unit_price': elecUnitPrice,
        'water_old': waterOld,
        'water_new': waterNew,
        'water_unit_price': waterUnitPrice,
        'is_paid': isPaid ? 1 : 0,
        'paid_date': paidDate?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
        'extra_fee': extraFee,
        'extra_fee_note': extraFeeNote,
        'notes': notes,
        'elec_image_path': elecImagePath,
        'water_image_path': waterImagePath,
        'prev_debt': prevDebt,
        'debt_carried_to': debtCarriedTo,
      };

  factory Invoice.fromMap(Map<String, dynamic> map) => Invoice(
        id: map['id'] as int?,
        roomId: map['room_id'] as int,
        tenantId: map['tenant_id'] as int?,
        month: map['month'] as int,
        year: map['year'] as int,
        rentFee: (map['rent_fee'] as num?)?.toInt() ?? 0,
        internetFee: (map['internet_fee'] as num?)?.toInt() ?? 0,
        elevatorFee: (map['elevator_fee'] as num?)?.toInt() ?? 0,
        washingFee: (map['washing_fee'] as num?)?.toInt() ?? 0,
        elecOld: (map['elec_old'] as num?)?.toInt() ?? 0,
        elecNew: (map['elec_new'] as num?)?.toInt() ?? 0,
        elecUnitPrice: (map['elec_unit_price'] as num?)?.toInt() ?? 3500,
        waterOld: (map['water_old'] as num?)?.toInt() ?? 0,
        waterNew: (map['water_new'] as num?)?.toInt() ?? 0,
        waterUnitPrice: (map['water_unit_price'] as num?)?.toInt() ?? 32000,
        isPaid: (map['is_paid'] as int? ?? 0) == 1,
        paidDate: map['paid_date'] != null
            ? DateTime.tryParse(map['paid_date'] as String)
            : null,
        createdAt: map['created_at'] != null
            ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
            : DateTime.now(),
        extraFee: (map['extra_fee'] as num?)?.toInt() ?? 0,
        extraFeeNote: map['extra_fee_note'] as String?,
        notes: map['notes'] as String?,
        elecImagePath: map['elec_image_path'] as String?,
        waterImagePath: map['water_image_path'] as String?,
        prevDebt: (map['prev_debt'] as num?)?.toInt() ?? 0,
        debtCarriedTo: map['debt_carried_to'] as int?,
        paidAmount: (map['paid_amount'] as num?)?.toInt() ?? 0,
      );
}

/// Hàm tiện dụng (để màn hình và test dùng chung một quy tắc).
bool invoiceNeedsPayment(Invoice inv) => inv.needsPayment;
