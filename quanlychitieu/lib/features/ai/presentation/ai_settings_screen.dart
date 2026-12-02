import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../services/ai/ai_client.dart';
import '../../../services/ai/ai_providers.dart';
import '../../../services/ai/gemini_client.dart';

class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final _keyCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  bool _loading = true;
  bool _enabled = false;
  bool _hasKey = false;
  bool _showKey = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cfg = ref.read(aiConfigServiceProvider);
    final enabled = await cfg.isEnabled();
    final hasKey = await cfg.hasApiKey();
    final model = await cfg.getModel();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _hasKey = hasKey;
      _modelCtrl.text = model;
      _loading = false;
    });
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _toggle(bool v) async {
    await ref.read(aiConfigServiceProvider).setEnabled(v);
    ref.invalidate(aiReadyProvider);
    if (mounted) setState(() => _enabled = v);
  }

  /// Lưu khóa (nếu có nhập) và model.
  Future<void> _save({bool quiet = false}) async {
    final cfg = ref.read(aiConfigServiceProvider);
    if (_keyCtrl.text.trim().isNotEmpty) {
      await cfg.setApiKey(_keyCtrl.text);
      _keyCtrl.clear();
    }
    await cfg.setModel(_modelCtrl.text);
    final hasKey = await cfg.hasApiKey();
    final model = await cfg.getModel();
    ref.invalidate(aiReadyProvider);
    if (!mounted) return;
    setState(() {
      _hasKey = hasKey;
      _modelCtrl.text = model;
    });
    if (!quiet) _snack('Đã lưu cấu hình AI');
  }

  Future<void> _deleteKey() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Xóa khóa API',
      content: 'Khóa API sẽ bị xóa khỏi máy này. Các tính năng AI sẽ ngừng hoạt động cho đến khi bạn nhập khóa mới.',
      confirmText: 'Xóa',
      confirmColor: Theme.of(context).colorScheme.error,
    );
    if (!ok || !mounted) return;
    await ref.read(aiConfigServiceProvider).clearApiKey();
    ref.invalidate(aiReadyProvider);
    if (mounted) setState(() => _hasKey = false);
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    try {
      await _save(quiet: true);
      final cfg = ref.read(aiConfigServiceProvider);
      if (!await cfg.hasApiKey()) {
        _snack('Hãy nhập khóa API trước.');
        return;
      }
      // Kiểm tra dùng chính khóa/model đã lưu, kể cả khi công tắc đang tắt.
      final client = GeminiClient(apiKey: (await cfg.getApiKey())!, model: await cfg.getModel());
      final json = await client.generateJson(
        'Trả về JSON {"ok": true}.',
        const {
          'type': 'OBJECT',
          'properties': {
            'ok': {'type': 'BOOLEAN'},
          },
        },
      );
      _snack(json['ok'] == true ? 'Kết nối thành công.' : 'AI phản hồi nhưng không như mong đợi.');
    } on AiException catch (e) {
      _snack(e.message);
    } catch (e) {
      debugPrint('Kiểm tra AI lỗi: ${e.runtimeType}');
      _snack('Không kiểm tra được kết nối. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Trợ lý AI (Gemini)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Bật tính năng AI'),
            subtitle: const Text('Mặc định tắt. Khi tắt, không có dữ liệu nào rời khỏi máy.'),
            value: _enabled,
            onChanged: _busy ? null : _toggle,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _keyCtrl,
            obscureText: !_showKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Khóa API Gemini',
              helperText: _hasKey
                  ? 'Đã lưu một khóa trong bộ nhớ an toàn của máy. Nhập khóa mới để thay thế.'
                  : 'Lấy khóa miễn phí tại Google AI Studio. Khóa chỉ lưu trên máy này.',
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _showKey ? 'Ẩn khóa' : 'Hiện khóa',
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _modelCtrl,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Tên model',
              helperText: 'Mặc định: $kDefaultGeminiModel. Đổi nếu Google ngừng hỗ trợ model này.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Lưu'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _test,
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.wifi_tethering),
                label: const Text('Kiểm tra kết nối'),
              ),
              if (_hasKey)
                TextButton.icon(
                  onPressed: _busy ? null : _deleteKey,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa khóa'),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Dữ liệu nào được gửi đi?',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const _Disclosure(
            icon: Icons.bolt,
            title: 'Phân tích câu nhập nhanh',
            body: 'Chỉ khi bạn bấm "Phân tích bằng AI": câu bạn gõ, tên các danh mục và ngày hôm nay.',
          ),
          const _Disclosure(
            icon: Icons.document_scanner_outlined,
            title: 'Quét hóa đơn',
            body: 'Chỉ khi bạn chọn ảnh: chính tấm ảnh đó (đã thu nhỏ) và tên các danh mục chi. Kết quả luôn qua màn xem lại, không tự lưu.',
          ),
          const _Disclosure(
            icon: Icons.insights_outlined,
            title: 'Phân tích chi tiêu (Báo cáo)',
            body: 'Chỉ khi bạn bấm "Phân tích": tổng thu/chi 3 tháng gần nhất, chi theo tên danh mục và hạn mức ngân sách. Không gửi ghi chú, tên người vay hay số điện thoại.',
          ),
          const _Disclosure(
            icon: Icons.chat_outlined,
            title: 'Trợ lý hỏi đáp',
            body: 'Câu hỏi của bạn và các số liệu tổng hợp mà AI yêu cầu (tổng thu/chi, theo danh mục, ngân sách, sổ sắp đến hạn, tổng nợ). Không gửi ghi chú, tên người hay số điện thoại. Lịch sử chat chỉ giữ trong bộ nhớ, thoát màn hình là mất.',
          ),
          const SizedBox(height: 8),
          Text(
            'Khóa API không nằm trong file sao lưu. Dữ liệu gửi tới Google theo điều khoản của khóa bạn dùng.',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Disclosure extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _Disclosure({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(body),
      );
}
