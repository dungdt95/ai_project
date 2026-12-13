import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/app_update_service.dart';

import '../../core/providers/app_providers.dart';
import '../../models/app_settings.dart';
import '../library/library_provider.dart';

/// Màn hình Cài đặt: API Key Gemini, ngôn ngữ mặc định, văn phong Nhật, Từ điển thuật ngữ, Theme.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _glossaryController = TextEditingController();

  bool _obscureApiKey = true;
  bool _initializedKeyField = false;
  bool _isTestingConnection = false;
  bool _isBackupBusy = false;
  bool? _connectionOk;
  String? _connectionMessage;

  @override
  void dispose() {
    _apiKeyController.dispose();
    _glossaryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Cài đặt',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Lỗi tải cài đặt: $err')),
        data: (settings) {
          if (!_initializedKeyField) {
            _apiKeyController.text = settings.geminiApiKey;
            _initializedKeyField = true;
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              // 1. Gemini API Key
              _SettingsSectionCard(
                title: 'Kết nối Gemini AI (2.5 Flash)',
                icon: Icons.key_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _apiKeyController,
                      obscureText: _obscureApiKey,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key',
                        hintText: 'AIza...',
                        suffixIcon: IconButton(
                          tooltip: _obscureApiKey ? 'Hiện key' : 'Ẩn key',
                          onPressed: () {
                            setState(() {
                              _obscureApiKey = !_obscureApiKey;
                            });
                          },
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'API Key được lưu cục bộ trên máy (hoặc truyền qua --dart-define=GEMINI_API_KEY=...). Không bao giờ lưu cứng trong mã nguồn.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () async {
                            await controller.setApiKey(_apiKeyController.text);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Đã lưu Gemini API Key.'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('Lưu Key'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _isTestingConnection
                              ? null
                              : () => _testConnection(controller),
                          icon: _isTestingConnection
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.wifi_tethering_rounded,
                                  size: 18),
                          label: const Text('Kiểm tra kết nối API'),
                        ),
                      ],
                    ),
                    if (_connectionMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _connectionOk == true
                              ? Colors.green.withAlpha(30)
                              : scheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _connectionMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _connectionOk == true
                                ? Colors.green.shade700
                                : scheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 2. Ngôn ngữ & Tiếng Nhật
              _SettingsSectionCard(
                title: 'Ngôn ngữ & Nghe dịch (Việt – Nhật – Anh)',
                icon: Icons.translate_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<LanguagePair>(
                      key: ValueKey(settings.defaultLanguagePair),
                      initialValue: settings.defaultLanguagePair,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Cặp ngôn ngữ mặc định',
                      ),
                      items: [
                        for (final pair in LanguagePair.values)
                          DropdownMenuItem(
                            value: pair,
                            child: Text(
                              pair.labelVi,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          controller.setDefaultLanguagePair(val);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<JapanesePoliteness>(
                      key: ValueKey(settings.japanesePoliteness),
                      initialValue: settings.japanesePoliteness,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Văn phong khi dịch sang tiếng Nhật',
                      ),
                      items: [
                        for (final style in JapanesePoliteness.values)
                          DropdownMenuItem(
                            value: style,
                            child: Text(
                              style.labelVi,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          controller.setJapanesePoliteness(val);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Hiển thị Furigana / Romaji'),
                      subtitle: const Text(
                        'Hiển thị phiên âm dễ đọc bên dưới câu tiếng Nhật',
                      ),
                      value: settings.showJapaneseReading,
                      onChanged: controller.setShowJapaneseReading,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tự động đọc bản dịch (TTS)'),
                      subtitle: const Text(
                        'Phát giọng nói ngay sau khi dịch trong Hội thoại 2 chiều',
                      ),
                      value: settings.autoPlayTts,
                      onChanged: controller.setAutoPlayTts,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 3. Từ điển thuật ngữ / Tên riêng
              _SettingsSectionCard(
                title: 'Từ điển thuật ngữ & Tên riêng',
                icon: Icons.menu_book_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thêm tên dự án, đồng nghiệp (Tanaka-san, Minh...) hoặc từ chuyên ngành IT / Katakana để AI nhận diện chính xác hơn.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _glossaryController,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addGlossary(controller),
                            decoration: const InputDecoration(
                              hintText: 'VD: Tanaka-san, K8s, Sprint Review...',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => _addGlossary(controller),
                          child: const Text('Thêm'),
                        ),
                      ],
                    ),
                    if (settings.customGlossary.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final term in settings.customGlossary)
                            InputChip(
                              label: Text(term),
                              onDeleted: () =>
                                  controller.removeGlossaryTerm(term),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 4. Giao diện Sáng / Tối
              _SettingsSectionCard(
                title: 'Giao diện hiển thị',
                icon: Icons.palette_outlined,
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<AppThemePreference>(
                    segments: [
                      for (final pref in AppThemePreference.values)
                        ButtonSegment(
                          value: pref,
                          label: Text(pref.labelVi),
                        ),
                    ],
                    selected: {settings.themePreference},
                    onSelectionChanged: (sel) {
                      controller.setThemePreference(sel.first);
                    },
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // 5. Sao lưu & Khôi phục dữ liệu
              _SettingsSectionCard(
                title: 'Sao lưu & Khôi phục dữ liệu',
                icon: Icons.backup_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Đang lưu cục bộ: ${ref.watch(libraryMeetingsProvider).value?.length ?? 0} cuộc họp',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Xuất toàn bộ biên bản, transcript, đầu việc và cài đặt ra file .json để lưu lên Google Drive / iCloud. File sao lưu KHÔNG bao gồm Gemini API Key.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _isBackupBusy ? null : _exportBackup,
                          icon: _isBackupBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cloud_upload_outlined,
                                  size: 18),
                          label: const Text('Xuất sao lưu (Drive / File)'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _isBackupBusy
                              ? null
                              : () => _importBackup(controller),
                          icon: const Icon(Icons.restore_page_outlined,
                              size: 18),
                          label: const Text('Khôi phục từ file'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 6. Cập nhật ứng dụng
              _SettingsSectionCard(
                title: 'Cập nhật ứng dụng',
                icon: Icons.system_update_outlined,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        AppUpdateService.checkAndPrompt(context, manual: true),
                    icon: const Icon(Icons.system_update_outlined, size: 18),
                    label: const Text('Kiểm tra cập nhật'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addGlossary(SettingsController controller) async {
    final text = _glossaryController.text.trim();
    if (text.isEmpty) return;
    _glossaryController.clear();
    await controller.addGlossaryTerm(text);
  }

  Future<void> _testConnection(SettingsController controller) async {
    final key = _apiKeyController.text.trim();
    await controller.setApiKey(key);

    setState(() {
      _isTestingConnection = true;
      _connectionOk = null;
      _connectionMessage = null;
    });

    try {
      final ok = await ref
          .read(geminiMeetingServiceProvider)
          .testConnection(key);
      if (!mounted) return;
      setState(() {
        _isTestingConnection = false;
        _connectionOk = ok;
        _connectionMessage = ok
            ? 'Kết nối thành công tới Gemini 2.5 Flash!'
            : 'Không xác minh được mô hình Gemini 2.5 Flash.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTestingConnection = false;
        _connectionOk = false;
        _connectionMessage = e.toString();
      });
    }
  }

  Future<void> _exportBackup() async {
    setState(() => _isBackupBusy = true);
    try {
      final box = context.findRenderObject() as RenderBox?;
      final origin =
          box == null ? null : box.localToGlobal(Offset.zero) & box.size;
      await ref
          .read(backupServiceProvider)
          .shareBackupFile(sharePositionOrigin: origin);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không xuất được file sao lưu: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
    }
  }

  Future<void> _importBackup(SettingsController controller) async {
    setState(() => _isBackupBusy = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Chọn file sao lưu (.json)',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked == null || picked.path == null) {
        return;
      }

      final rawJson = await File(picked.path!).readAsString();
      final result =
          await ref.read(backupServiceProvider).importBackupJson(rawJson);

      await controller.reload();
      await ref.read(libraryMeetingsProvider.notifier).refresh();
      if (!mounted) return;
      setState(() {
        _initializedKeyField = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã khôi phục ${result.meetingsCount} cuộc họp, ${result.segmentsCount} đoạn thoại và ${result.actionItemsCount} đầu việc.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi khôi phục dữ liệu: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isBackupBusy = false);
      }
    }
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
