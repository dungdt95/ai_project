import 'package:flutter/foundation.dart';

import '../models/invoice.dart';
import '../models/location.dart';
import '../models/room.dart';
import '../models/tenant.dart';
import '../repositories/checkout_repository.dart';
import '../repositories/expense_repository.dart';
import '../repositories/invoice_repository.dart';
import '../repositories/location_repository.dart';
import '../repositories/payment_repository.dart';
import '../repositories/maintenance_repository.dart';
import '../repositories/room_asset_repository.dart';
import '../repositories/room_member_repository.dart';
import '../repositories/room_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/tenant_repository.dart';

class AppState extends ChangeNotifier {
  final RoomRepository _roomRepo = RoomRepository();
  final TenantRepository _tenantRepo = TenantRepository();
  final InvoiceRepository _invoiceRepo = InvoiceRepository();
  final SettingsRepository _settingsRepo = SettingsRepository();
  final LocationRepository _locationRepo = LocationRepository();
  final PaymentRepository _paymentRepo = PaymentRepository();
  final ExpenseRepository _expenseRepo = ExpenseRepository();
  final RoomMemberRepository _memberRepo = RoomMemberRepository();
  final CheckoutRepository _checkoutRepo = CheckoutRepository();
  final RoomAssetRepository _assetRepo = RoomAssetRepository();
  final MaintenanceRepository _maintenanceRepo = MaintenanceRepository();

  List<Location> locations = [];
  int _currentLocationId = -1;

  List<Room> rooms = [];
  Map<int, Tenant> currentTenantByRoom = {};
  Map<String, String> settings = {};

  bool _loading = false;
  int _dataVersion = 0;
  /// Tăng mỗi khi dữ liệu (phòng/khách/hóa đơn/địa điểm) thay đổi;
  /// các tab dùng cùng `currentLocationId` để biết khi nào cần tải lại.
  int get dataVersion => _dataVersion;
  bool get loading => _loading;

  RoomRepository get roomRepo => _roomRepo;
  TenantRepository get tenantRepo => _tenantRepo;
  InvoiceRepository get invoiceRepo => _invoiceRepo;
  SettingsRepository get settingsRepo => _settingsRepo;
  LocationRepository get locationRepo => _locationRepo;
  PaymentRepository get paymentRepo => _paymentRepo;
  ExpenseRepository get expenseRepo => _expenseRepo;
  RoomMemberRepository get memberRepo => _memberRepo;
  CheckoutRepository get checkoutRepo => _checkoutRepo;
  RoomAssetRepository get assetRepo => _assetRepo;
  MaintenanceRepository get maintenanceRepo => _maintenanceRepo;

  Location? get currentLocation => _currentLocationId == -1
      ? null
      : locations.where((l) => l.id == _currentLocationId).firstOrNull;

  int get currentLocationId => _currentLocationId;

  Future<void> loadAll() async {
    _loading = true;
    notifyListeners();

    locations = await _locationRepo.getAll();
    // Nếu chưa chọn, hoặc location đang chọn không còn tồn tại (vd sau restore)
    final valid = locations.any((l) => l.id == _currentLocationId);
    if (!valid && locations.isNotEmpty) {
      _currentLocationId = locations.first.id!;
    }

    await _loadRoomsForCurrentLocation();
    settings = await _settingsRepo.getAll();

    _loading = false;
    _dataVersion++;
    notifyListeners();
  }

  Future<void> switchLocation(int locationId) async {
    if (_currentLocationId == locationId) return;
    _currentLocationId = locationId;
    await _loadRoomsForCurrentLocation();
    _dataVersion++;
    notifyListeners();
  }

  Future<void> _loadRoomsForCurrentLocation() async {
    final locId = _currentLocationId == -1 ? null : _currentLocationId;
    rooms = await _roomRepo.getAll(locationId: locId);
    final tenants = await _tenantRepo.getAll(currentOnly: true);
    final roomIds = rooms.map((r) => r.id!).toSet();
    currentTenantByRoom = {
      for (final t in tenants)
        if (roomIds.contains(t.roomId)) t.roomId: t
    };
  }

  Future<void> reloadRooms() async {
    await _loadRoomsForCurrentLocation();
    _dataVersion++;
    notifyListeners();
  }

  Future<void> reloadLocations() async {
    locations = await _locationRepo.getAll();
    // Ensure currentLocationId still valid
    if (locations.isNotEmpty &&
        !locations.any((l) => l.id == _currentLocationId)) {
      _currentLocationId = locations.first.id!;
      await _loadRoomsForCurrentLocation();
    }
    _dataVersion++;
    notifyListeners();
  }

  /// Gọi sau mọi thao tác ghi hóa đơn/thu tiền để các tab tự tải lại.
  void notifyDataChanged() {
    _dataVersion++;
    notifyListeners();
  }

  /// Thêm khách mới vào phòng: khách cũ (nếu có) đánh dấu đã rời,
  /// phòng chuyển sang "occupied".
  Future<int> checkInTenant(Tenant tenant) async {
    await _tenantRepo.markPreviousAsLeft(tenant.roomId);
    final id = await _tenantRepo.insert(tenant.copyWith(isCurrent: true));
    await _setRoomStatus(tenant.roomId, 'occupied');
    await reloadRooms();
    return id;
  }

  /// Khách trả phòng: isCurrent=false và phòng chuyển sang "vacant".
  Future<void> markTenantLeft(Tenant tenant) async {
    await _tenantRepo.update(
        tenant.copyWith(isCurrent: false, moveOutDate: DateTime.now()));
    // Chỉ chuyển Trống khi phòng không còn khách hiện tại nào khác
    if (await _tenantRepo.getCurrentByRoom(tenant.roomId) == null) {
      await _setRoomStatus(tenant.roomId, 'vacant');
    }
    await reloadRooms();
  }

  Future<void> _setRoomStatus(int roomId, String status) async {
    final room = await _roomRepo.getById(roomId);
    if (room != null && room.status != status) {
      await _roomRepo.update(room.copyWith(status: status));
    }
  }

  Future<void> reloadSettings() async {
    settings = await _settingsRepo.getAll();
    notifyListeners();
  }

  Tenant? tenantOf(Room room) =>
      room.id == null ? null : currentTenantByRoom[room.id!];

  int get expiringCount =>
      currentTenantByRoom.values.where((t) => t.isExpiring && !t.isExpired).length;
  int get expiredCount =>
      currentTenantByRoom.values.where((t) => t.isExpired).length;

  /// Hóa đơn của location hiện tại trong tháng/năm cho trước.
  Future<List<Invoice>> invoicesOfMonth(int month, int year) async {
    if (_currentLocationId == -1) return [];
    final roomIds = await _roomRepo.getIdsByLocation(_currentLocationId);
    return _invoiceRepo.getByMonthAndRooms(month, year, roomIds);
  }

  /// Hóa đơn còn phải thu (needsPayment) của location hiện tại, từ đầu đến hết
  /// tháng đang xem (gồm các tháng trước còn nợ). Kỳ cũ nhất trước.
  Future<List<Invoice>> unpaidInvoicesUpTo(int month, int year) async {
    if (_currentLocationId == -1) return [];
    final roomIds = await _roomRepo.getIdsByLocation(_currentLocationId);
    final all = await _invoiceRepo.getUpToMonthByRooms(month, year, roomIds);
    return all.where((i) => i.needsPayment).toList();
  }

  /// Hóa đơn của TẤT CẢ location (dùng cho báo cáo tổng hợp).
  Future<List<Invoice>> invoicesOfMonthAll(int month, int year) =>
      _invoiceRepo.getByMonth(month, year);
}
