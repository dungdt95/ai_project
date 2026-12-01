/// Người ở cùng của một khách thuê (không phải người đứng tên hợp đồng).
class RoomMember {
  final int? id;
  final int tenantId;
  final String fullName;
  final String? phone;
  final String? idCard;
  final String? idFrontPath; // đường dẫn tương đối dưới media/
  final String? idBackPath;
  final String? notes;

  RoomMember({
    this.id,
    required this.tenantId,
    required this.fullName,
    this.phone,
    this.idCard,
    this.idFrontPath,
    this.idBackPath,
    this.notes,
  });

  RoomMember copyWith({
    int? id,
    int? tenantId,
    String? fullName,
    String? phone,
    String? idCard,
    String? idFrontPath,
    bool clearIdFront = false,
    String? idBackPath,
    bool clearIdBack = false,
    String? notes,
  }) {
    return RoomMember(
      id: id ?? this.id,
      tenantId: tenantId ?? this.tenantId,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      idCard: idCard ?? this.idCard,
      idFrontPath: clearIdFront ? null : (idFrontPath ?? this.idFrontPath),
      idBackPath: clearIdBack ? null : (idBackPath ?? this.idBackPath),
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'tenant_id': tenantId,
        'full_name': fullName,
        'phone': phone,
        'id_card': idCard,
        'id_front_path': idFrontPath,
        'id_back_path': idBackPath,
        'notes': notes,
      };

  factory RoomMember.fromMap(Map<String, dynamic> map) => RoomMember(
        id: map['id'] as int?,
        tenantId: (map['tenant_id'] as num).toInt(),
        fullName: (map['full_name'] as String?) ?? '',
        phone: map['phone'] as String?,
        idCard: map['id_card'] as String?,
        idFrontPath: map['id_front_path'] as String?,
        idBackPath: map['id_back_path'] as String?,
        notes: map['notes'] as String?,
      );
}
