import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ai/ai_provider.dart';
import '../../../core/ai/ai_settings.dart';
import '../../../core/ai/gemini_client.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/database/hive_boxes.dart';
import '../../backup/data/backup_service.dart';
import '../../backup/domain/backup_manifest.dart';
import '../../library/data/ai_metadata_service.dart';
import '../../../core/storage/app_dirs.dart';
import '../../library/data/local_music_repo.dart';
import '../../library/data/media_export_service.dart';
import '../../library/domain/song.dart';
import '../../library/presentation/export_songs.dart';
import '../../library/presentation/missing_songs.dart';
import '../../lyrics/presentation/lyrics_provider.dart';
import '../../youtube/data/youtube_repo.dart';
import '../../youtube/presentation/download_notifier.dart';
import '../../../core/platform/platform_info.dart';
import '../../../services/app_update_service.dart';

/// Màn hình Cài đặt tổng hợp: (1) Trợ lý AI (Gemini BYOK) & Dọn tên hàng loạt,
/// (2) Sao lưu & Phục hồi dữ liệu (Quick JSON + Full ZIP + Tải lại bài YouTube thiếu).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _backupService = BackupService();
  late final TextEditingController _keyCtrl;
  bool _obscureKey = true;
  bool _testingKey = false;
  bool _loadingModels = false;
  List<String> _fetchedModels = const [];
  bool _includeApiKeyInBackup = false;

  BackupStats? _stats;
  bool _busy = false;
  double _busyProgress = 0;
  String _busyLabel = '';
  List<BackupSongRecord> _missingYoutube = const [];
  bool _redownloading = false;
  bool _checkingMissing = false;
  bool _exportingAll = false;
  bool _checkingUpdate = false;
  int _exportDone = 0;
  int _exportTotal = 0;

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: ref.read(aiSettingsProvider).apiKey);
    _refreshStats();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshStats() async {
    final s = await _backupService.getStats();
    if (mounted) setState(() => _stats = s);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveApiKey() async {
    await ref.read(aiSettingsProvider.notifier).setApiKey(_keyCtrl.text);
    _snack('Đã lưu Gemini API Key');
  }

  Future<void> _fetchModels({bool silent = false}) async {
    await ref.read(aiSettingsProvider.notifier).setApiKey(_keyCtrl.text);
    final settings = ref.read(aiSettingsProvider);
    if (!settings.hasApiKey) {
      if (!silent) _snack('Vui lòng nhập Gemini API Key trước.');
      return;
    }
    setState(() => _loadingModels = true);
    try {
      final list = await ref
          .read(geminiClientProvider)
          .listAvailableModels(settings.apiKey);
      if (!mounted) return;
      if (list.isEmpty) {
        if (!silent) _snack('Không tìm thấy model Gemini nào cho API Key này.');
        return;
      }
      setState(() => _fetchedModels = list);
      if (!list.contains(settings.model)) {
        final preferred = list.firstWhere(
          (m) => m.contains('flash') || m.contains('hydrogen'),
          orElse: () => list.first,
        );
        await ref.read(aiSettingsProvider.notifier).setModel(preferred);
        if (!silent) {
          _snack('Đã tải ${list.length} model và tự chọn "$preferred"');
        }
      } else if (!silent) {
        _snack('Đã tải ${list.length} model khả dụng');
      }
    } catch (e) {
      if (!silent) _snack(friendlyAiError(e));
    } finally {
      if (mounted) setState(() => _loadingModels = false);
    }
  }

  Future<void> _testApiKey() async {
    await ref.read(aiSettingsProvider.notifier).setApiKey(_keyCtrl.text);
    var settings = ref.read(aiSettingsProvider);
    setState(() => _testingKey = true);
    try {
      try {
        await ref.read(geminiClientProvider).testConnection(settings);
        _snack('Kết nối Gemini (${settings.model}) thành công!');
      } catch (_) {
        // Nếu model hiện tại trả 404, tự tải danh sách model thật của key và thử lại 1 lần.
        await _fetchModels(silent: true);
        settings = ref.read(aiSettingsProvider);
        await ref.read(geminiClientProvider).testConnection(settings);
        _snack('Đã tự chọn model khả dụng "${settings.model}" và kết nối thành công!');
      }
    } catch (e) {
      _snack(friendlyAiError(e));
    } finally {
      if (mounted) setState(() => _testingKey = false);
    }
  }

  Future<void> _openBatchClean() async {
    final settings = ref.read(aiSettingsProvider);
    if (!settings.hasApiKey) {
      _snack('Hãy nhập Gemini API Key trước khi dọn tên hàng loạt.');
      return;
    }
    final songs = ref.read(libraryProvider);
    if (songs.isEmpty) {
      _snack('Thư viện đang trống.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => _BatchCleanDialog(songs: songs),
    );
  }

  // ── Backup & Restore ────────────────────────────────────────────────────────

  Future<void> _exportJson() async {
    setState(() {
      _busy = true;
      _busyProgress = 0.5;
      _busyLabel = 'Đang xuất bản sao lưu nhanh (.json)...';
    });
    try {
      final path = await _backupService.exportJsonBackup(
        includeApiKey: _includeApiKeyInBackup,
      );
      if (path != null) {
        _snack('Đã lưu bản sao lưu nhanh!');
      }
    } catch (e) {
      _snack('Lỗi sao lưu nhanh: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportFullZip() async {
    setState(() {
      _busy = true;
      _busyProgress = 0.05;
      _busyLabel = 'Đang chuẩn bị đóng gói...';
    });
    try {
      final path = await _backupService.exportFullZipBackup(
        includeApiKey: _includeApiKeyInBackup,
        onProgress: (p, label) {
          if (mounted) {
            setState(() {
              _busyProgress = p;
              _busyLabel = label;
            });
          }
        },
      );
      if (path != null) {
        _snack('Đã lưu bản sao lưu đầy đủ (.zip)!');
      }
    } catch (e) {
      _snack('Lỗi sao lưu đầy đủ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndRestore() async {
    try {
      final picked = await _backupService.pickAndInspectBackup();
      if (picked == null || !mounted) return;

      final mode = await showDialog<RestoreMode>(
        context: context,
        builder: (ctx) => _RestorePreviewDialog(manifest: picked.manifest),
      );
      if (mode == null || !mounted) return;

      setState(() {
        _busy = true;
        _busyProgress = 0.05;
        _busyLabel = 'Đang phục hồi dữ liệu...';
      });

      final result = await _backupService.restoreBackup(
        picked.filePath,
        mode: mode,
        onProgress: (p, label) {
          if (mounted) {
            setState(() {
              _busyProgress = p;
              _busyLabel = label;
            });
          }
        },
      );

      // Làm mới toàn bộ Riverpod providers từ Hive ngay lập tức.
      ref.read(libraryProvider.notifier).setSongs(HiveBoxes.songs.values.toList());
      ref.read(playlistProvider.notifier).reloadFromHive();
      ref.read(lyricsProvider.notifier).reloadFromHive();
      ref.read(aiSettingsProvider.notifier).reloadFromHive();
      _keyCtrl.text = ref.read(aiSettingsProvider).apiKey;
      await _refreshStats();

      if (!mounted) return;
      setState(() => _missingYoutube = result.missingYoutubeSongs);
      _snack(
        'Đã phục hồi ${result.songsRestored} bài, '
        '${result.playlistsRestored} playlist, '
        '${result.lyricsRestored} lời Karaoke.',
      );
    } catch (e) {
      _snack('Lỗi phục hồi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cleanMissingSongs() async {
    if (_checkingMissing) return;
    setState(() => _checkingMissing = true);
    final repo = LocalMusicRepo();
    try {
      final missing = await repo.findMissingSongs();
      if (!mounted) return;
      if (missing.isEmpty) {
        _snack('Mọi bài trong thư viện đều còn file.');
        return;
      }
      final removed = await confirmAndRemoveMissing(context, ref, repo, missing);
      if (removed > 0) {
        _snack('Đã gỡ $removed bài mất file khỏi thư viện.');
        await _refreshStats();
      }
    } catch (e) {
      debugPrint('Lỗi kiểm tra bài mất file: $e');
      _snack('Không kiểm tra được bài mất file, vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _checkingMissing = false);
    }
  }

  Future<void> _exportAllToMusic() async {
    if (_exportingAll) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final dirPath = (await AppDirs.musicDir()).path;
    final songs = container
        .read(libraryProvider)
        .where((s) => isSongExportable(s, dirPath))
        .toList();
    if (!mounted) return;
    if (songs.isEmpty) {
      _snack('Không có bài nào cần chuyển ra thư mục Music.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: Text('Chuyển ${songs.length} bài ra thư mục Music?'),
        content: const Text(
          'File nhạc được chuyển (không nhân đôi) sang Music/MusicPlayer để không mất '
          'khi gỡ app. Bài đang phát sẽ được bỏ qua. Thao tác có thể mất vài phút.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Chuyển',
                style: TextStyle(color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _exportingAll = true;
      _exportDone = 0;
      _exportTotal = songs.length;
    });
    final service = MediaExportService();
    var success = 0, failed = 0, skipped = 0;
    String? stopReason;
    for (final song in songs) {
      // Từng bài có thể lỗi riêng; chỉ dừng cả lô khi máy không hỗ trợ.
      final r = await exportSongToMusic(container, service, song);
      switch (r.outcome) {
        case ExportOutcome.done:
          success++;
        case ExportOutcome.playing:
          skipped++;
        case ExportOutcome.unsupported:
          stopReason = r.message;
        case ExportOutcome.failed || ExportOutcome.notApplicable:
          failed++;
      }
      if (stopReason != null) break;
      if (mounted) setState(() => _exportDone++);
    }
    if (mounted) setState(() => _exportingAll = false);
    await _refreshStats();
    _snack(stopReason ??
        'Đã chuyển $success bài, $failed lỗi'
            '${skipped > 0 ? ', bỏ qua $skipped bài đang phát' : ''}.');
  }

  Future<void> _redownloadMissingYoutube() async {
    if (_missingYoutube.isEmpty || _redownloading) return;
    setState(() => _redownloading = true);
    final repo = YoutubeRepo();
    try {
      var queued = 0;
      for (final r in _missingYoutube) {
        final video = await repo.getVideo(r.id);
        if (video == null) continue;
        // Xoá bản ghi thiếu file khỏi library tạm thời để DownloadNotifier chấp nhận tải,
        // sau khi tải xong sẽ giữ nguyên lời Karaoke & playlist (cùng videoId).
        ref.read(libraryProvider.notifier).removeSong(r.id);
        ref.read(downloadProvider.notifier).enqueueAll([video]);
        queued++;
      }
      if (!mounted) return;
      setState(() => _missingYoutube = const []);
      _snack('Đã xếp hàng tải lại $queued bài YouTube (xem tiến độ ở tab YouTube).');
    } catch (e) {
      _snack('Lỗi khi xếp hàng tải lại: $e');
    } finally {
      repo.dispose();
      if (mounted) setState(() => _redownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ai = ref.watch(aiSettingsProvider);
    final stats = _stats;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt & Sao lưu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // ── PHẦN 1: TRỢ LÝ AI (GEMINI BYOK) ────────────────────────────────
          const _SectionHeader(
            icon: Icons.auto_awesome,
            title: 'Trợ lý AI (Gemini API)',
          ),
          Card(
            color: const Color(0xFF1D1D1D),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _keyCtrl,
                    obscureText: _obscureKey,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key (miễn phí)',
                      labelStyle: const TextStyle(color: Colors.white60),
                      hintText: 'AIza...',
                      hintStyle: const TextStyle(color: Colors.white24),
                      filled: true,
                      fillColor: const Color(0xFF121212),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Dán từ bộ nhớ tạm',
                            icon: const Icon(Icons.paste,
                                size: 18, color: Colors.white54),
                            onPressed: () async {
                              final data =
                                  await Clipboard.getData(Clipboard.kTextPlain);
                              if (data?.text != null) {
                                _keyCtrl.text = data!.text!.trim();
                              }
                            },
                          ),
                          IconButton(
                            icon: Icon(
                              _obscureKey
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              size: 18,
                              color: Colors.white54,
                            ),
                            onPressed: () =>
                                setState(() => _obscureKey = !_obscureKey),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Builder(builder: (_) {
                          final modelOptions = <String>{
                            ..._fetchedModels,
                            if (_fetchedModels.isEmpty) ...AiSettings.availableModels,
                            ai.model,
                          }.toList();
                          return DropdownButtonFormField<String>(
                            // initialValue chỉ áp dụng lần đầu → đổi key để cập nhật khi model đổi.
                            key: ValueKey(ai.model),
                            initialValue: ai.model,
                            isExpanded: true,
                            dropdownColor: const Color(0xFF282828),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              labelText: 'Model',
                              labelStyle: const TextStyle(color: Colors.white60),
                              filled: true,
                              fillColor: const Color(0xFF121212),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                            items: modelOptions
                                .map((m) => DropdownMenuItem(
                                      value: m,
                                      child: Text(m, overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                ref.read(aiSettingsProvider.notifier).setModel(v);
                              }
                            },
                          );
                        }),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Tải danh sách model khả dụng từ API Key',
                        icon: _loadingModels
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Color(0xFF1DB954)),
                              )
                            : const Icon(Icons.refresh, color: Color(0xFF1DB954)),
                        onPressed: _loadingModels ? null : _fetchModels,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saveApiKey,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                          ),
                          child: const Text('Lưu Key'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _testingKey ? null : _testApiKey,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1DB954),
                            foregroundColor: Colors.white,
                          ),
                          child: _testingKey
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Kiểm tra'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Lấy key miễn phí tại aistudio.google.com → Get API key → Create API key.',
                    style: TextStyle(color: Colors.white38, fontSize: 11.5),
                  ),
                  const Divider(color: Colors.white12, height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: const Color(0xFF1DB954),
                    title: const Text('Tự chuẩn hoá tên bài khi tải YouTube',
                        style: TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: const Text(
                        'AI tự dọn rác tiêu đề & tách đúng tên ca sĩ sau khi tải xong',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                    value: ai.autoCleanOnDownload,
                    onChanged: (v) => ref
                        .read(aiSettingsProvider.notifier)
                        .setAutoCleanOnDownload(v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: const Color(0xFF1DB954),
                    title: const Text('Nghe lại để xác nhận chỗ nghi vấn',
                        style: TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: const Text(
                        'Sau khi tạo/sửa lời, AI nghe lại vài đoạn ngắn để xác nhận câu thiếu hoặc từ bổ sung (tốn thêm lượt API)',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                    value: ai.verifyWithAudio,
                    onChanged: (v) => ref
                        .read(aiSettingsProvider.notifier)
                        .setVerifyWithAudio(v),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openBatchClean,
                      icon: const Icon(Icons.cleaning_services_outlined,
                          size: 18, color: Color(0xFF1DB954)),
                      label: const Text('Dọn tên hàng loạt bằng AI'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // ── THƯ VIỆN: DỌN BÀI MẤT FILE ─────────────────────────────────────
          const _SectionHeader(
            icon: Icons.library_music_outlined,
            title: 'Thư viện',
          ),
          Card(
            color: const Color(0xFF1D1D1D),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tìm các bài có trong thư viện nhưng file đã bị xoá hoặc không còn trên máy. '
                    'Bạn được hỏi trước khi gỡ.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _checkingMissing ? null : _cleanMissingSongs,
                      icon: _checkingMissing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Color(0xFF1DB954)),
                            )
                          : const Icon(Icons.delete_sweep_outlined,
                              size: 18, color: Color(0xFF1DB954)),
                      label: const Text('Dọn bài mất file'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // ── PHẦN 2: SAO LƯU & PHỤC HỒI DỮ LIỆU ─────────────────────────────
          const _SectionHeader(
            icon: Icons.backup_outlined,
            title: 'Sao lưu & Phục hồi dữ liệu',
          ),
          Card(
            color: const Color(0xFF1D1D1D),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stats != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF121212),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${stats.songCount} bài hát  ·  ${stats.playlistCount} playlist  ·  '
                        '${stats.lyricsCount} lời Karaoke\nDung lượng nhạc & ảnh bìa: ${stats.mediaSizeLabel}',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12.5, height: 1.5),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Nhạc tải về nằm trong thư mục riêng của app và sẽ bị xoá khi gỡ app. '
                          'Chuyển ra thư mục Music để giữ lại (cần Android 10 trở lên).',
                          style: TextStyle(color: Colors.amber, fontSize: 12.5),
                        ),
                        const SizedBox(height: 8),
                        if (_exportingAll) ...[
                          LinearProgressIndicator(
                            value: _exportTotal == 0 ? null : _exportDone / _exportTotal,
                            backgroundColor: Colors.white12,
                            valueColor: const AlwaysStoppedAnimation(Color(0xFF1DB954)),
                          ),
                          const SizedBox(height: 6),
                          Text('Đang chuyển $_exportDone/$_exportTotal...',
                              style: const TextStyle(color: Colors.white60, fontSize: 12)),
                        ] else
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _busy ? null : _exportAllToMusic,
                              icon: const Icon(Icons.drive_file_move_outline, size: 18),
                              label: const Text('Chuyển tất cả ra thư mục Music'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber,
                                foregroundColor: Colors.black,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: const Color(0xFF1DB954),
                    value: _includeApiKeyInBackup,
                    onChanged: (v) =>
                        setState(() => _includeApiKeyInBackup = v ?? false),
                    title: const Text('Kèm Gemini API Key trong bản sao lưu',
                        style: TextStyle(color: Colors.white70, fontSize: 13)),
                    subtitle: const Text('Mặc định tắt để tránh lộ key khi chia sẻ file',
                        style: TextStyle(color: Colors.white38, fontSize: 11)),
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _busyProgress,
                      backgroundColor: Colors.white12,
                      valueColor:
                          const AlwaysStoppedAnimation(Color(0xFF1DB954)),
                    ),
                    const SizedBox(height: 6),
                    Text(_busyLabel,
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 12)),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _busy ? null : _exportJson,
                      icon: const Icon(Icons.description_outlined, size: 18),
                      label: const Text('Sao lưu nhanh (.json – Playlist & Lời)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1DB954),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _exportFullZip,
                      icon: const Icon(Icons.folder_zip_outlined,
                          size: 18, color: Color(0xFF1DB954)),
                      label:
                          const Text('Sao lưu đầy đủ (.zip – Gồm cả file nhạc)'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _pickAndRestore,
                      icon: const Icon(Icons.restore,
                          size: 18, color: Colors.amber),
                      label: const Text('Phục hồi từ file (.json / .zip)'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber,
                        side: BorderSide(
                            color: Colors.amber.withValues(alpha: 0.4)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  if (_missingYoutube.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Phát hiện ${_missingYoutube.length} bài YouTube chưa có file nhạc trên máy này.',
                            style: const TextStyle(
                                color: Colors.amber, fontSize: 12.5),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _redownloading
                                  ? null
                                  : _redownloadMissingYoutube,
                              icon: const Icon(Icons.download, size: 18),
                              label: Text(_redownloading
                                  ? 'Đang xếp hàng...'
                                  : 'Tải lại ${_missingYoutube.length} bài YouTube bị thiếu'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.amber,
                                foregroundColor: Colors.black,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (isMobilePlatform && Platform.isAndroid) ...[
            const SizedBox(height: 16),
            const _SectionHeader(
              icon: Icons.system_update_outlined,
              title: 'Cập nhật ứng dụng',
            ),
            Card(
              child: ListTile(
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
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title});
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF1DB954), size: 18),
            const SizedBox(width: 8),
            Text(title,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      );
}

// ── Dialog xem trước bản sao lưu trước khi phục hồi ───────────────────────────

class _RestorePreviewDialog extends StatelessWidget {
  const _RestorePreviewDialog({required this.manifest});
  final BackupManifest manifest;

  @override
  Widget build(BuildContext context) {
    final dt = manifest.createdAt;
    String two(int n) => n.toString().padLeft(2, '0');
    final dateStr =
        '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';

    return AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: const Text('Phục hồi bản sao lưu?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ngày tạo: $dateStr',
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            '• ${manifest.songs.length} bài hát\n'
            '• ${manifest.playlists.length} playlist\n'
            '• ${manifest.lyrics.length} lời Karaoke\n'
            '• Kèm file nhạc: ${manifest.includesMedia ? 'Có (.zip)' : 'Không (.json)'}',
            style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.5),
          ),
          const SizedBox(height: 10),
          const Text(
            '• Gộp (Khuyên dùng): giữ dữ liệu hiện tại, chỉ thêm phần còn thiếu.\n'
            '• Ghi đè: xoá toàn bộ dữ liệu cũ và thay bằng bản sao lưu.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Huỷ', style: TextStyle(color: Colors.white54)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, RestoreMode.replace),
          child:
              const Text('Ghi đè', style: TextStyle(color: Colors.redAccent)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, RestoreMode.merge),
          child: const Text('Gộp (Khuyên dùng)',
              style: TextStyle(
                  color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}

// ── Dialog Dọn tên hàng loạt bằng AI (xem Trước → Sau) ────────────────────────

class _BatchCleanDialog extends ConsumerStatefulWidget {
  const _BatchCleanDialog({required this.songs});
  final List<Song> songs;

  @override
  ConsumerState<_BatchCleanDialog> createState() => _BatchCleanDialogState();
}

class _BatchCleanDialogState extends ConsumerState<_BatchCleanDialog> {
  bool _loading = true;
  String? _error;
  List<CleanedMetadata> _changes = const [];
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(_run);
  }

  Future<void> _run() async {
    try {
      final service = AiMetadataService(ref.read(geminiClientProvider));
      final results = await service.cleanBatch(
        settings: ref.read(aiSettingsProvider),
        songs: widget.songs.take(25).toList(),
      );
      final byId = {for (final s in widget.songs) s.id: s};
      final changed = results.where((c) {
        final orig = byId[c.id];
        return orig != null &&
            (orig.title != c.title || orig.artist != c.artist);
      }).toList();
      if (!mounted) return;
      setState(() {
        _changes = changed;
        _selectedIds
          ..clear()
          ..addAll(changed.map((c) => c.id));
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyAiError(e);
        _loading = false;
      });
    }
  }

  void _apply() {
    var count = 0;
    for (final c in _changes) {
      if (!_selectedIds.contains(c.id)) continue;
      final updated = ref
          .read(libraryProvider.notifier)
          .updateMetadata(c.id, title: c.title, artist: c.artist);
      if (updated != null) {
        ref.read(playerProvider.notifier).refreshSongInfo(updated);
        count++;
      }
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã chuẩn hoá $count bài hát bằng AI')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final s in widget.songs) s.id: s};
    return AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: const Text('Dọn tên hàng loạt (AI)'),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: _loading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF1DB954)),
                    SizedBox(height: 12),
                    Text('AI đang phân tích tối đa 25 bài...',
                        style: TextStyle(color: Colors.white60, fontSize: 13)),
                  ],
                ),
              )
            : _error != null
                ? Center(
                    child: Text(_error!,
                        style: const TextStyle(color: Colors.redAccent)))
                : _changes.isEmpty
                    ? const Center(
                        child: Text('Tên các bài hát đã gọn đẹp sẵn rồi!',
                            style: TextStyle(color: Colors.white70)))
                    : ListView.builder(
                        itemCount: _changes.length,
                        itemBuilder: (_, i) {
                          final c = _changes[i];
                          final orig = byId[c.id]!;
                          return CheckboxListTile(
                            value: _selectedIds.contains(c.id),
                            activeColor: const Color(0xFF1DB954),
                            contentPadding: EdgeInsets.zero,
                            title: Text('${c.title} – ${c.artist}',
                                style: const TextStyle(
                                    color: Color(0xFF1DB954), fontSize: 13)),
                            subtitle: Text('Cũ: ${orig.title} – ${orig.artist}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 11)),
                            onChanged: (v) {
                              setState(() {
                                if (v == true) {
                                  _selectedIds.add(c.id);
                                } else {
                                  _selectedIds.remove(c.id);
                                }
                              });
                            },
                          );
                        },
                      ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng', style: TextStyle(color: Colors.white54)),
        ),
        if (!_loading && _changes.isNotEmpty)
          TextButton(
            onPressed: _selectedIds.isNotEmpty ? _apply : null,
            child: Text('Áp dụng (${_selectedIds.length})',
                style: const TextStyle(
                    color: Color(0xFF1DB954), fontWeight: FontWeight.bold)),
          ),
      ],
    );
  }
}
