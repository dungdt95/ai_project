import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/constants.dart';
import '../../models/invoice.dart';
import '../../models/room.dart';
import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/ai/message_composer_service.dart';
import '../../utils/contract_template.dart';
import '../../utils/format_utils.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../../widgets/doc_photo_widgets.dart';
import '../../widgets/room_assets_section.dart';
import '../../widgets/room_maintenance_section.dart';
import '../../widgets/room_members_section.dart';
import '../ai/message_composer_screen.dart';
import '../invoices/invoice_create_screen.dart';
import '../invoices/invoice_detail_screen.dart';
import '../invoices/payment_actions.dart';
import '../tenants/extend_contract.dart';
import '../tenants/tenant_form_screen.dart';
import 'checkout_screen.dart';
import 'contract_draft_screen.dart';
import 'room_form_screen.dart';

class RoomDetailScreen extends StatefulWidget {
  final Room room;
  const RoomDetailScreen({super.key, required this.room});

  @override
  State<RoomDetailScreen> createState() => _RoomDetailScreenState();
}

class _RoomDetailScreenState extends State<RoomDetailScreen> {
  Room? _room;
  Tenant? _tenant;
  List<Tenant> _pastTenants = [];
  List<Invoice> _invoices = [];
  bool _showCompose = false;

  @override
  void initState() {
    super.initState();
    _room = widget.room;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final flagsFuture = loadAiFlags(context);
    final fresh = await app.roomRepo.getById(widget.room.id!);
    final t = await app.tenantRepo.getCurrentByRoom(widget.room.id!);
    final all = await app.tenantRepo.getByRoom(widget.room.id!);
    final inv = await app.invoiceRepo.getByRoom(widget.room.id!);
    final flags = await flagsFuture;
    if (mounted) {
      setState(() {
        _showCompose = flags.isVisible(AiFeature.messageComposer);
        _room = fresh ?? widget.room;
        _tenant = t;
        _pastTenants = all.where((x) => !x.isCurrent).toList();
        _invoices = inv;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room ?? widget.room;
    return Scaffold(
      appBar: AppBar(
        title: Text('Phòng ${room.roomNumber}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final updated = await Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => RoomFormScreen(room: room)),
              );
              if (updated == true) await _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final now = DateTime.now();
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => InvoiceCreateScreen(
              month: now.month,
              year: now.year,
              roomId: room.id,
            ),
          ));
          await _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('Tạo hóa đơn'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildRoomInfo(room),
          const SizedBox(height: 16),
          _buildTenantSection(room),
          if (_tenant?.id != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RoomMembersSection(
                        key: ValueKey('members_${_tenant!.id}'),
                        tenantId: _tenant!.id!),
                    const Divider(height: 32),
                    TenantDocsSection(
                        key: ValueKey('docs_${_tenant!.id}'),
                        tenant: _tenant!),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RoomAssetsSection(
                      key: ValueKey('assets_${room.id}'), roomId: room.id!),
                  const Divider(height: 32),
                  RoomMaintenanceSection(
                      key: ValueKey('maint_${room.id}'), room: room),
                ],
              ),
            ),
          ),
          if (_pastTenants.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildTenantHistory(),
          ],
          const SizedBox(height: 16),
          _buildInvoiceList(),
        ],
      ),
    );
  }

  Widget _buildRoomInfo(Room room) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Thông tin phòng',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            _row('Tầng', room.floor?.toString() ?? '-'),
            _row('Tiền phòng', '${FormatUtils.money(room.baseRent)}đ'),
            _row('Mạng internet', '${FormatUtils.money(room.internetFee)}đ'),
            _row('Thang máy, vệ sinh',
                '${FormatUtils.money(room.elevatorFee)}đ'),
            _row('Máy giặt', '${FormatUtils.money(room.washingFee)}đ'),
            _row('Trạng thái',
                room.isOccupied ? 'Đang thuê' : 'Trống'),
            if (room.notes != null) _row('Ghi chú', room.notes!),
          ],
        ),
      ),
    );
  }

  Widget _buildTenantSection(Room room) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Khách thuê hiện tại',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Spacer(),
                IconButton(
                  icon: Icon(_tenant == null ? Icons.add : Icons.edit),
                  onPressed: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => TenantFormScreen(
                          roomId: room.id!, tenant: _tenant),
                    ));
                    await _load();
                  },
                ),
              ],
            ),
            const Divider(),
            if (_tenant == null)
              const Text('Phòng chưa có khách thuê.',
                  style: TextStyle(color: AppColors.textSecondary))
            else ...[
              _row('Tên', _tenant!.fullName),
              _row('SĐT', _tenant!.phone ?? '-',
                  trailing: _tenant!.phone != null
                      ? Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.call, size: 20),
                              onPressed: () =>
                                  launchUrl(Uri.parse('tel:${_tenant!.phone}')),
                            ),
                            IconButton(
                              icon: const Icon(Icons.message, size: 20),
                              onPressed: () => launchUrl(
                                  Uri.parse('sms:${_tenant!.phone}')),
                            ),
                          ],
                        )
                      : null),
              _row('Ngày ký HĐ', FormatUtils.date(_tenant!.contractStart)),
              _row('Ngày hết HĐ', FormatUtils.date(_tenant!.contractEnd)),
              if (_tenant!.deposit > 0)
                _row('Tiền cọc', '${FormatUtils.money(_tenant!.deposit)}đ'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final app = context.read<AppState>();
                    if (await showExtendContractDialog(
                            context, app, _tenant!) &&
                        mounted) {
                      await _load();
                    }
                  },
                  icon: const Icon(Icons.event_repeat, size: 18),
                  label: const Text('Gia hạn hợp đồng'),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openContractDraft,
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: const Text('Bản thảo hợp đồng / biên bản bàn giao'),
                ),
              ),
              if (_showCompose)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _composeAi,
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('Soạn tin AI'),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openCheckout,
                  icon: const Icon(Icons.receipt_long, size: 18),
                  label: const Text('Quyết toán trả phòng'),
                ),
              ),
              if (_tenant!.daysToExpire() != null)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _tenant!.isExpired
                        ? Colors.red.withOpacity(0.1)
                        : (_tenant!.isExpiring
                            ? Colors.orange.withOpacity(0.1)
                            : Colors.green.withOpacity(0.1)),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _tenant!.isExpired
                        ? 'Đã quá hạn ${-_tenant!.daysToExpire()!} ngày'
                        : 'Còn ${_tenant!.daysToExpire()} ngày',
                    style: TextStyle(
                      color: _tenant!.isExpired
                          ? Colors.red
                          : (_tenant!.isExpiring
                              ? Colors.orange.shade800
                              : Colors.green),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Bản thảo hợp đồng + biên bản bàn giao từ mẫu cố định (không AI).
  Future<void> _openContractDraft() async {
    final room = _room;
    final tenant = _tenant;
    if (room == null || tenant == null) return;
    final app = context.read<AppState>();
    final location = await app.locationRepo.getById(room.locationId);
    final assets = await app.assetRepo.listByRoom(room.id!);
    if (!mounted || location == null) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ContractDraftScreen(
        leaseText: buildLeaseContractDraft(
            location: location, room: room, tenant: tenant, assets: assets),
        handoverText: buildHandoverReportDraft(
            location: location, room: room, tenant: tenant, assets: assets),
      ),
    ));
  }

  /// Soạn tin AI cho khách hiện tại: mặc định hỏi gia hạn nếu HĐ sắp hết,
  /// nhắc tiền nếu còn nợ, ngược lại thông báo bảo trì.
  Future<void> _composeAi() async {
    final room = _room;
    final tenant = _tenant;
    if (room == null || tenant == null) return;
    final app = context.read<AppState>();
    final location = await app.locationRepo.getById(room.locationId);
    if (!mounted) return;
    final unpaid = _invoices.where((i) => i.needsPayment).toList();
    final inv = unpaid.isEmpty ? null : unpaid.first;
    final late =
        inv == null ? 0 : invoiceDaysLate(inv.month, inv.year, DateTime.now());
    final expiring = tenant.isExpiring || tenant.isExpired;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MessageComposerScreen(
        context: MessageContext(
          buildingName: location?.name ?? AppConstants.defaultBuildingName,
          roomNumber: room.roomNumber,
          tenantName: tenant.fullName,
          amount: inv?.remaining,
          month: inv?.month,
          year: inv?.year,
          daysLate: late,
          contractEnd: tenant.contractEnd,
        ),
        initialScenario: expiring
            ? MessageScenario.renewalInquiry
            : (inv != null
                ? (late > 0
                    ? MessageScenario.overdueReminder
                    : MessageScenario.firstReminder)
                : MessageScenario.maintenanceNotice),
      ),
    ));
  }

  Future<void> _openCheckout() async {
    final t = _tenant;
    final room = _room ?? widget.room;
    if (t == null || t.id == null || !t.isCurrent) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CheckoutScreen(room: room, tenant: t)));
    if (mounted) await _load();
  }

  /// Thời gian ở: "dd/MM/yyyy - dd/MM/yyyy" (ngày trả phòng nếu có, không thì
  /// ngày hết hạn HĐ).
  String _stayRange(Tenant t) {
    final from = FormatUtils.date(t.contractStart);
    final toDate = t.moveOutDate ?? t.contractEnd;
    final to = FormatUtils.date(toDate);
    if (from.isEmpty && to.isEmpty) return 'Không rõ thời gian ở';
    return '${from.isEmpty ? '?' : from} - ${to.isEmpty ? '?' : to}';
  }

  Widget _buildTenantHistory() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Lịch sử khách thuê',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            for (final t in _pastTenants)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(t.fullName),
                subtitle: Text('${(t.phone ?? '').isEmpty ? 'Chưa có SĐT' : t.phone}\n'
                    'Ở: ${_stayRange(t)}'
                    '${t.moveOutDate != null ? '\nTrả phòng: ${FormatUtils.date(t.moveOutDate)}' : ''}'),
                isThreeLine: true,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvoiceList() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Lịch sử hóa đơn',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            if (_invoices.isEmpty)
              const Text('Chưa có hóa đơn nào.',
                  style: TextStyle(color: AppColors.textSecondary))
            else
              ..._invoices.map((inv) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: paymentStatusStyle(inv.paymentStatus)
                          .color
                          .withValues(alpha: 0.15),
                      child: Icon(
                        inv.paymentStatus == PaymentStatus.paid
                            ? Icons.check
                            : Icons.pending,
                        color: paymentStatusStyle(inv.paymentStatus).color,
                      ),
                    ),
                    title:
                        Text(FormatUtils.monthName(inv.month, inv.year)),
                    subtitle: Text(
                        'Điện ${inv.elecUsed}kWh • Nước ${inv.waterUsed}m³'
                        ' • ${paymentStatusStyle(inv.paymentStatus).label}'),
                    trailing: Text('${FormatUtils.money(inv.amountDue)}đ',
                        style:
                            const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => InvoiceDetailScreen(invoiceId: inv.id!),
                      ));
                      await _load();
                    },
                  )),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
              width: 130,
              child: Text(label,
                  style: const TextStyle(color: AppColors.textSecondary))),
          Expanded(child: Text(value)),
          if (trailing != null) trailing,
        ],
      ),
    );
  }
}
