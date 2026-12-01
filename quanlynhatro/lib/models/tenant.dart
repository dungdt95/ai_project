class Tenant {
  final int? id;
  final int roomId;
  final String fullName;
  final String? phone;
  final String? idCard;
  final DateTime? contractStart;
  final DateTime? contractEnd;
  final int deposit;
  final bool isCurrent;
  final String? notes;
  final String? idFrontPath; // đường dẫn tương đối dưới media/
  final String? idBackPath;
  final String? contractImagePath;
  final DateTime? moveOutDate; // ngày trả phòng
  final DateTime? birthDate; // ngày sinh (từ CCCD, tùy chọn)
  final String? permanentAddress; // hộ khẩu thường trú (từ CCCD, tùy chọn)

  Tenant({
    this.id,
    required this.roomId,
    required this.fullName,
    this.phone,
    this.idCard,
    this.contractStart,
    this.contractEnd,
    this.deposit = 0,
    this.isCurrent = true,
    this.notes,
    this.idFrontPath,
    this.idBackPath,
    this.contractImagePath,
    this.moveOutDate,
    this.birthDate,
    this.permanentAddress,
  });

  int? daysToExpire() {
    if (contractEnd == null) return null;
    final today = DateTime.now();
    final end = DateTime(contractEnd!.year, contractEnd!.month, contractEnd!.day);
    final now = DateTime(today.year, today.month, today.day);
    return end.difference(now).inDays;
  }

  bool get isExpired {
    final d = daysToExpire();
    return d != null && d < 0;
  }

  bool get isExpiring {
    final d = daysToExpire();
    return d != null && d >= 0 && d <= 30;
  }

  Tenant copyWith({
    int? id,
    int? roomId,
    String? fullName,
    String? phone,
    String? idCard,
    DateTime? contractStart,
    DateTime? contractEnd,
    int? deposit,
    bool? isCurrent,
    String? notes,
    String? idFrontPath,
    String? idBackPath,
    String? contractImagePath,
    DateTime? moveOutDate,
    DateTime? birthDate,
    String? permanentAddress,
  }) {
    return Tenant(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      idCard: idCard ?? this.idCard,
      contractStart: contractStart ?? this.contractStart,
      contractEnd: contractEnd ?? this.contractEnd,
      deposit: deposit ?? this.deposit,
      isCurrent: isCurrent ?? this.isCurrent,
      notes: notes ?? this.notes,
      idFrontPath: idFrontPath ?? this.idFrontPath,
      idBackPath: idBackPath ?? this.idBackPath,
      contractImagePath: contractImagePath ?? this.contractImagePath,
      moveOutDate: moveOutDate ?? this.moveOutDate,
      birthDate: birthDate ?? this.birthDate,
      permanentAddress: permanentAddress ?? this.permanentAddress,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'room_id': roomId,
        'full_name': fullName,
        'phone': phone,
        'id_card': idCard,
        'contract_start': contractStart?.toIso8601String(),
        'contract_end': contractEnd?.toIso8601String(),
        'deposit': deposit,
        'is_current': isCurrent ? 1 : 0,
        'notes': notes,
        'id_front_path': idFrontPath,
        'id_back_path': idBackPath,
        'contract_image_path': contractImagePath,
        'move_out_date': moveOutDate?.toIso8601String(),
        'birth_date': birthDate?.toIso8601String(),
        'permanent_address': permanentAddress,
      };

  factory Tenant.fromMap(Map<String, dynamic> map) => Tenant(
        id: map['id'] as int?,
        roomId: map['room_id'] as int,
        fullName: map['full_name'] as String,
        phone: map['phone'] as String?,
        idCard: map['id_card'] as String?,
        contractStart: map['contract_start'] != null
            ? DateTime.tryParse(map['contract_start'] as String)
            : null,
        contractEnd: map['contract_end'] != null
            ? DateTime.tryParse(map['contract_end'] as String)
            : null,
        deposit: (map['deposit'] as num?)?.toInt() ?? 0,
        isCurrent: (map['is_current'] as int? ?? 1) == 1,
        notes: map['notes'] as String?,
        idFrontPath: map['id_front_path'] as String?,
        idBackPath: map['id_back_path'] as String?,
        contractImagePath: map['contract_image_path'] as String?,
        moveOutDate: map['move_out_date'] != null
            ? DateTime.tryParse(map['move_out_date'] as String)
            : null,
        birthDate: map['birth_date'] != null
            ? DateTime.tryParse(map['birth_date'] as String)
            : null,
        permanentAddress: map['permanent_address'] as String?,
      );
}
