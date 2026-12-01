import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/constants.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/ai/message_composer_service.dart';
import '../../widgets/ai_feature_widgets.dart';

/// Màn "Soạn tin AI": chọn tình huống + giọng điệu, AI soạn, người dùng SỬA
/// rồi Copy/Chia sẻ. App không tự gửi tin.
class MessageComposerScreen extends StatefulWidget {
  final MessageContext context;
  final MessageScenario initialScenario;
  final List<MessageScenario> scenarios;

  const MessageComposerScreen({
    super.key,
    required this.context,
    required this.initialScenario,
    this.scenarios = MessageScenario.values,
  });

  @override
  State<MessageComposerScreen> createState() => _MessageComposerScreenState();
}

class _MessageComposerScreenState extends State<MessageComposerScreen> {
  late MessageScenario _scenario = widget.initialScenario;
  MessageTone _tone = MessageTone.polite;
  final _noteCtrl = TextEditingController();
  final _resultCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    _resultCtrl.dispose();
    super.dispose();
  }

  Future<void> _compose() async {
    if (!await ensureDataConsent(context)) return;
    if (!mounted) return;
    final base = widget.context;
    final ctx = MessageContext(
      buildingName: base.buildingName,
      roomNumber: base.roomNumber,
      tenantName: base.tenantName,
      amount: base.amount,
      month: base.month,
      year: base.year,
      daysLate: base.daysLate,
      contractEnd: base.contractEnd,
      extraNote: _noteCtrl.text,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    final client = GeminiClient();
    try {
      final service = MessageComposerService(
        client: client,
        config: AiConfigService(context.read<AppState>().settingsRepo),
      );
      final text = await service.compose(_scenario, _tone, ctx);
      if (!mounted) return;
      setState(() => _resultCtrl.text = text);
    } on GeminiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _resultCtrl.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã copy tin nhắn')));
  }

  Future<void> _share() async {
    final text = _resultCtrl.text.trim();
    if (text.isEmpty) return;
    await Share.share(text);
  }

  @override
  Widget build(BuildContext context) {
    final hasResult = _resultCtrl.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Soạn tin AI')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
              'Phòng ${widget.context.roomNumber}'
              '${(widget.context.tenantName ?? '').isEmpty ? '' : ' - ${widget.context.tenantName}'}',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          DropdownButtonFormField<MessageScenario>(
            initialValue: _scenario,
            decoration: const InputDecoration(
                labelText: 'Tình huống', border: OutlineInputBorder()),
            items: [
              for (final s in widget.scenarios)
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (v) => setState(() => _scenario = v ?? _scenario),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final t in MessageTone.values)
                ChoiceChip(
                  label: Text(t.label),
                  selected: _tone == t,
                  onSelected: (_) => setState(() => _tone = t),
                ),
            ],
          ),
          if (_scenario.needsExtraNote) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: _scenario == MessageScenario.maintenanceNotice
                    ? 'Nội dung bảo trì (vd: cắt nước 8h-11h ngày 5/12)'
                    : 'Mức giá mới / thời điểm áp dụng',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _busy ? null : _compose,
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome),
            label: Text(_busy ? 'Đang soạn...' : 'Soạn tin'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _resultCtrl,
            minLines: 5,
            maxLines: 12,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Tin nhắn (bạn có thể sửa trước khi gửi)',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: hasResult ? _copy : null,
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: hasResult ? _share : null,
                  icon: const Icon(Icons.share),
                  label: const Text('Chia sẻ'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
              'AI chỉ soạn nháp. Hãy đọc lại và sửa trước khi gửi; app không tự gửi tin.',
              style:
                  TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
