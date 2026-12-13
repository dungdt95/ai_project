import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_settings.dart';
import '../../core/ai/gemini_client.dart';
import '../../core/utils/money_format.dart';
import '../../data/providers.dart';
import '../../services/app_update_service.dart';
import '../shared/app_notes.dart';
import 'backup_section.dart';

/// Danh sách model tải từ API (Cài đặt → "Tải danh sách model").
class FetchedModelsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => const [];

  void set(List<String> models) => state = models;
}

final fetchedModelsProvider =
    NotifierProvider<FetchedModelsNotifier, List<String>>(
      FetchedModelsNotifier.new,
    );

/// Cài đặt AI: API key (nhập, ẩn/hiện, kiểm tra, xoá), model, xem lại lưu ý.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _keyController = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  bool _checkingUpdate = false;
  bool? _hasKey;

  @override
  void initState() {
    super.initState();
    _loadKeyState();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _loadKeyState() async {
    final key = await ref.read(secureKeyStoreProvider).read();
    if (mounted) setState(() => _hasKey = key != null);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final text = _keyController.text.trim();
    if (text.isEmpty) {
      _snack('Hãy nhập API key trước.');
      return;
    }
    try {
      await ref.read(secureKeyStoreProvider).write(text);
      _keyController.clear();
      if (!mounted) return;
      setState(() => _hasKey = true);
      _snack('Đã lưu API key.');
    } on Object catch (e) {
      debugPrint('Không lưu được key: ${e.runtimeType}');
      if (mounted) _snack('Không lưu được API key. Hãy thử lại.');
    }
  }

  /// Key đang nhập, nếu trống thì dùng key đã lưu.
  Future<String> _keyToUse() async {
    final typed = _keyController.text.trim();
    if (typed.isNotEmpty) return typed;
    return await ref.read(secureKeyStoreProvider).read() ?? '';
  }

  /// Gọi listModels: vừa kiểm tra key vừa cập nhật danh sách model.
  Future<List<String>?> _fetchModels() async {
    final key = await _keyToUse();
    if (!mounted) return null;
    if (key.isEmpty) {
      _snack('Chưa có API key để kiểm tra.');
      return null;
    }
    setState(() => _busy = true);
    try {
      final models = await ref
          .read(geminiClientProvider)
          .listModels(apiKey: key);
      if (!mounted) return null;
      ref.read(fetchedModelsProvider.notifier).set(models);
      return models;
    } on AiException catch (e) {
      if (mounted) _snack(e.message);
      return null;
    } on Object catch (e) {
      debugPrint('Lỗi tải model: ${e.runtimeType}');
      if (mounted) _snack('Không kiểm tra được key. Hãy thử lại.');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    final models = await _fetchModels();
    if (models != null && mounted) {
      _snack('API key hợp lệ. Tìm thấy ${models.length} model.');
    }
  }

  Future<void> _loadModels() async {
    final models = await _fetchModels();
    if (models != null && mounted) {
      _snack('Đã tải ${models.length} model.');
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá API key?'),
        content: const Text(
          'Key sẽ bị xoá khỏi máy. Bạn cần nhập lại để dùng tính năng AI.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(secureKeyStoreProvider).delete();
      _keyController.clear();
      if (!mounted) return;
      setState(() => _hasKey = false);
      _snack('Đã xoá API key.');
    } on Object catch (e) {
      debugPrint('Không xoá được key: ${e.runtimeType}');
      if (mounted) _snack('Không xoá được API key. Hãy thử lại.');
    }
  }

  Future<void> _setModel(String? model) async {
    if (model == null) return;
    try {
      await ref.read(aiSettingsProvider.notifier).setModel(model);
    } on Object catch (e) {
      debugPrint('Không lưu được model: ${e.runtimeType}');
      if (mounted) _snack('Không lưu được lựa chọn model.');
    }
  }

  Future<void> _setCurrency(String currency) async {
    try {
      await ref.read(currencyProvider.notifier).set(currency);
    } on Object catch (e) {
      debugPrint('Không lưu được tiền tệ: ${e.runtimeType}');
      if (mounted) _snack('Không lưu được lựa chọn tiền tệ.');
    }
  }

  Future<void> _showNotes() {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lưu ý khi dùng'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final n in appNotes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(n.icon),
                      const SizedBox(width: 12),
                      Expanded(child: Text(n.text)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(aiSettingsProvider);
    final fetched = ref.watch(fetchedModelsProvider);
    final currency = ref.watch(currencyProvider);
    final models = {
      ...AiSettings.availableModels,
      ...fetched,
      settings.model,
    }.toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Text('Cài đặt', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          Text('Gemini API key', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                _hasKey == true ? Icons.check_circle : Icons.info_outline,
                size: 18,
                color: _hasKey == true
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _hasKey == null
                      ? 'Đang kiểm tra…'
                      : _hasKey!
                      ? 'Đã lưu key trên máy (kho bảo mật của hệ điều hành).'
                      : 'Chưa có key. Cần key để dùng tính năng AI.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('api_key_field'),
            controller: _keyController,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Nhập API key mới',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Hiện key' : 'Ẩn key',
                icon: Icon(
                  _obscure ? Icons.visibility_outlined : Icons.visibility_off,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(onPressed: _save, child: const Text('Lưu key')),
              OutlinedButton(
                onPressed: _busy ? null : _check,
                child: const Text('Kiểm tra key'),
              ),
              OutlinedButton(
                onPressed: _hasKey == true ? _delete : null,
                child: const Text('Xoá key'),
              ),
            ],
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            ),
          const Divider(height: 32),
          Text('Model AI', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: ValueKey('${settings.model}/${models.length}'),
            initialValue: settings.model,
            isExpanded: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [
              for (final m in models)
                DropdownMenuItem(value: m, child: Text(m)),
            ],
            onChanged: _setModel,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : _loadModels,
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Tải danh sách model'),
            ),
          ),
          const Divider(height: 32),
          Text('Tiền tệ hiển thị giá', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const Key('currency_selector'),
            segments: [
              for (final c in supportedCurrencies)
                ButtonSegment(value: c, label: Text(c)),
            ],
            selected: {currency},
            onSelectionChanged: (v) => _setCurrency(v.first),
          ),
          const Divider(height: 32),
          const BackupSection(),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: const Text('Xem lại lưu ý'),
            subtitle: const Text('Kết quả chỉ tham khảo; ảnh gửi tới Gemini.'),
            onTap: _showNotes,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.system_update_outlined),
            title: const Text('Kiểm tra cập nhật'),
            subtitle: const Text('Tải và cài đặt phiên bản mới nhất'),
            trailing: _checkingUpdate
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _checkingUpdate
                ? null
                : () async {
                    setState(() => _checkingUpdate = true);
                    try {
                      await AppUpdateService.checkAndPrompt(
                        context,
                        manual: true,
                      );
                    } finally {
                      if (mounted) setState(() => _checkingUpdate = false);
                    }
                  },
          ),
        ],
      ),
    );
  }
}
