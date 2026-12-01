import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/ai/pending_scan_queue.dart';
import '../../widgets/meter_photo_widgets.dart';

/// Cài đặt Trợ lý AI: bật/tắt, API key, chuỗi model, kiểm tra kết nối.
class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  late final AiConfigService _config;
  late final PendingScanQueue _queue;
  final _keyCtrl = TextEditingController();
  final _modelsCtrl = TextEditingController();
  bool _enabled = false;
  AiFeatureFlags _flags = AiFeatureFlags.off;
  bool _showKey = false;
  bool _loading = true;
  bool _testing = false;
  DateTime? _consentAt;
  int _pendingTotal = 0;
  String? _testMsg;
  bool _testOk = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppState>().settingsRepo;
    _config = AiConfigService(settings);
    _queue = PendingScanQueue(
      read: () => settings.get(PendingScanQueue.settingsKey),
      write: (v) => settings.set(PendingScanQueue.settingsKey, v),
    );
    _load();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _modelsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final enabled = await _config.isEnabled();
    final key = await _config.getApiKey();
    final models = await _config.getModels();
    final consent = await _config.getConsentAt();
    final flags = await _config.getFeatureFlags();
    final pending = await _queue.all();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _flags = flags;
      _keyCtrl.text = key ?? '';
      _modelsCtrl.text = models.join('\n');
      _consentAt = consent;
      _pendingTotal = pending.length;
      _loading = false;
    });
  }

  Future<void> _saveAll() async {
    await _config.setApiKey(_keyCtrl.text);
    await _config.setModels(AiConfigService.parseModels(_modelsCtrl.text));
    await _config.setEnabled(_enabled);
    await _refreshFlags();
  }

  /// Nạp lại cờ hiển thị và báo các tab đang mở cập nhật nút AI.
  Future<void> _refreshFlags() async {
    final flags = await _config.getFeatureFlags();
    if (!mounted) return;
    setState(() => _flags = flags);
    context.read<AppState>().notifyDataChanged();
  }

  Future<void> _toggle(bool v) async {
    if (v && !await _confirmConsentIfNeeded()) return;
    setState(() => _enabled = v);
    await _config.setEnabled(v);
    await _refreshFlags();
  }

  Future<void> _toggleFeature(AiFeature f, bool v) async {
    await _config.setFeatureOn(f, v);
    await _refreshFlags();
  }

  Future<bool> _confirmConsentIfNeeded() async {
    if (_consentAt != null) return true;
    final ok = await askPrivacyConsent(context);
    if (!ok) return false;
    await _config.recordConsent();
    _consentAt = await _config.getConsentAt();
    return true;
  }

  Future<void> _save() async {
    await _saveAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã lưu cài đặt AI')));
  }

  Future<void> _test() async {
    if (!await _confirmConsentIfNeeded()) return;
    await _saveAll();
    setState(() {
      _testing = true;
      _testMsg = null;
    });
    final client = GeminiClient();
    try {
      final model = await _config.testConnection(client);
      if (!mounted) return;
      setState(() {
        _testOk = true;
        _testMsg = 'Kết nối thành công (model: $model).';
      });
    } on GeminiException catch (e) {
      if (!mounted) return;
      setState(() {
        _testOk = false;
        _testMsg = e.message;
      });
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trợ lý AI')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SwitchListTile(
                  value: _enabled,
                  onChanged: _toggle,
                  title: const Text('Bật Trợ lý AI'),
                  subtitle: const Text(
                      'Đọc số công tơ điện/nước từ ảnh chụp. AI chỉ điền sẵn, bạn vẫn kiểm tra và bấm Lưu.'),
                  contentPadding: EdgeInsets.zero,
                ),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('Tính năng AI',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const Text(
                    'Mỗi tính năng bật/tắt riêng. Tắt thì nút tương ứng được ẩn, '
                    'app hoạt động như chưa có AI. Cần bật Trợ lý AI và có API key.',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                SwitchListTile(
                  value: _flags.meterOcr,
                  onChanged: (v) => _toggleFeature(AiFeature.meterOcr, v),
                  title: const Text('Đọc số điện/nước qua ảnh'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _flags.idCardOcr,
                  onChanged: (v) => _toggleFeature(AiFeature.idCardOcr, v),
                  title: const Text('Quét CCCD khi thêm khách'),
                  subtitle: const Text(
                      'Cần khách đồng ý cho chụp. Ảnh không được lưu lại.'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _flags.bankReconcile,
                  onChanged: (v) => _toggleFeature(AiFeature.bankReconcile, v),
                  title: const Text(
                      'Đối khớp chuyển khoản từ ảnh chụp màn hình'),
                  subtitle: const Text(
                      'AI chỉ đọc giao dịch; bạn xác nhận từng khoản trước khi ghi thu.'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _flags.expenseScan,
                  onChanged: (v) => _toggleFeature(AiFeature.expenseScan, v),
                  title: const Text('Quét biên lai chi phí'),
                  subtitle: const Text(
                      'AI đọc số tiền, ngày, hạng mục từ ảnh hóa đơn; bạn kiểm tra rồi mới lưu.'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _flags.messageComposer,
                  onChanged: (v) => _toggleFeature(AiFeature.messageComposer, v),
                  title: const Text('Soạn tin nhắn AI'),
                  subtitle: const Text(
                      'Soạn tin nhắc tiền/gia hạn/thông báo cho khách. Gửi tên khách, số phòng, số tiền lên Google; bạn sửa rồi tự gửi.'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _flags.assistantChat,
                  onChanged: (v) => _toggleFeature(AiFeature.assistantChat, v),
                  title: const Text('Hỏi đáp dữ liệu AI'),
                  subtitle: const Text(
                      'Chat hỏi về tiền nợ, hợp đồng, điện nước. AI chỉ được đọc (không sửa dữ liệu); kết quả tra cứu (tên khách, số phòng, số tiền) được gửi lên Google.'),
                  contentPadding: EdgeInsets.zero,
                ),
                const Divider(),
                const SizedBox(height: 8),
                TextField(
                  controller: _keyCtrl,
                  obscureText: !_showKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Gemini API key',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _showKey ? 'Ẩn key' : 'Hiện key',
                      icon: Icon(
                          _showKey ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _showKey = !_showKey),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const _KeyGuide(),
                const SizedBox(height: 16),
                TextField(
                  controller: _modelsCtrl,
                  maxLines: 4,
                  minLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Chuỗi model dự phòng (mỗi dòng một model)',
                    helperText:
                        'App thử từ trên xuống; nếu model đầu bận/hết hạn mức sẽ chuyển sang model kế.',
                    helperMaxLines: 3,
                    border: OutlineInputBorder(),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _modelsCtrl.text =
                        AiConfigService.defaultModels.join('\n')),
                    child: const Text('Khôi phục model mặc định'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _testing ? null : _test,
                        icon: _testing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.wifi_tethering),
                        label: const Text('Kiểm tra kết nối'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _save,
                        icon: const Icon(Icons.save),
                        label: const Text('Lưu'),
                      ),
                    ),
                  ],
                ),
                if (_testMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(_testMsg!,
                      style: TextStyle(
                          color: _testOk ? Colors.green.shade700 : Colors.red)),
                ],
                const SizedBox(height: 20),
                const Divider(),
                const Text('Quyền riêng tư',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text(kAiPrivacyText, style: TextStyle(fontSize: 13)),
                const SizedBox(height: 6),
                Text(
                    _consentAt == null
                        ? 'Bạn chưa đồng ý (sẽ được hỏi ở lần dùng AI đầu tiên).'
                        : 'Bạn đã đồng ý lúc ${_fmt(_consentAt!)}.',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                if (_pendingTotal > 0) ...[
                  const SizedBox(height: 12),
                  Text(
                      'Có $_pendingTotal ảnh đang chờ quét AI. Mở "Ghi số điện nước" của tháng tương ứng và bấm nút đồng hồ cát để quét.',
                      style: const TextStyle(fontSize: 12)),
                ],
              ],
            ),
    );
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _KeyGuide extends StatelessWidget {
  const _KeyGuide();

  @override
  Widget build(BuildContext context) {
    return const ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('Cách lấy API key miễn phí',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      childrenPadding: EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('1. Mở trang aistudio.google.com và đăng nhập tài khoản Google.\n'
            '2. Chọn "Get API key" > "Create API key".\n'
            '3. Sao chép key (bắt đầu bằng AIza...) rồi dán vào ô phía trên.\n'
            '4. Bấm "Kiểm tra kết nối", sau đó "Lưu".\n\n'
            'Gói miễn phí có giới hạn số lần gọi mỗi ngày; key được lưu mã hóa trên máy này, không nằm trong file backup.',
            style: TextStyle(fontSize: 13)),
      ],
    );
  }
}
