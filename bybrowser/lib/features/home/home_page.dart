import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/intent/open_intent.dart';
import '../../core/models/document_ref.dart';
import '../../core/recent/recent_files.dart';
import '../../core/saf/saf_service.dart';
import '../../core/settings/app_settings.dart';
import '../../services/app_update_service.dart';
import '../../shared/dialogs.dart';
import '../about/about_page.dart';
import '../ai_assistant/ai_settings_page.dart';
import '../editor/editor_shell.dart';
import 'file_templates.dart';
import 'open_document.dart';

/// Loại file có thể tạo mới từ Home.
enum NewFileType {
  txt('Văn bản (.txt)', 'txt', 'text/plain', Icons.description_outlined),
  md('Markdown (.md)', 'md', 'text/markdown', Icons.article_outlined),
  csv('Bảng CSV (.csv)', 'csv', 'text/csv', Icons.grid_on_outlined),
  xlsx(
    'Bảng tính Excel (.xlsx)',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    Icons.table_chart_outlined,
  ),
  docx(
    'Tài liệu Word (.docx)',
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    Icons.article_outlined,
  );

  const NewFileType(this.label, this.ext, this.mime, this.icon);
  final String label;
  final String ext;
  final String mime;
  final IconData icon;

  Uint8List template(String baseName) => switch (this) {
        NewFileType.txt => FileTemplates.blankText(),
        NewFileType.md => FileTemplates.blankMarkdown(baseName),
        NewFileType.csv => FileTemplates.blankCsv(),
        NewFileType.xlsx => FileTemplates.blankXlsx(),
        NewFileType.docx => FileTemplates.blankDocx(),
      };
}

/// Nhóm lọc danh sách gần đây.
enum RecentFilter {
  all('Tất cả'),
  text('Văn bản'),
  sheet('Bảng tính'),
  doc('Tài liệu'),
  slide('PDF & Slide');

  const RecentFilter(this.label);
  final String label;

  bool matches(DocumentKind k) => switch (this) {
        RecentFilter.all => true,
        RecentFilter.text =>
          k == DocumentKind.text || k == DocumentKind.markdown || k == DocumentKind.html,
        RecentFilter.sheet => k == DocumentKind.xlsx || k == DocumentKind.csv,
        RecentFilter.doc => k == DocumentKind.docx,
        RecentFilter.slide => k == DocumentKind.pdf || k == DocumentKind.pptx,
      };
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.recents, required this.settings});

  final RecentFilesStore recents;
  final AppSettings settings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _handlingIntent = false;
  String? _queuedIntentUri;

  final _searchCtrl = TextEditingController();
  bool _searching = false;
  String _query = '';
  RecentFilter _filter = RecentFilter.all;

  @override
  void initState() {
    super.initState();
    // File đến từ "Mở bằng…": lúc khởi động (pending) hoặc khi app đang chạy.
    OpenIntent.bind();
    OpenIntent.onOpen = _openFromIntent;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final uri = await OpenIntent.takePending();
      if (uri != null) {
        _openFromIntent(uri);
      } else if (mounted) {
        AppUpdateService.checkAndPrompt(context);
      }
    });
  }

  @override
  void dispose() {
    OpenIntent.onOpen = null;
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFromIntent(String uri) async {
    if (!mounted) return;
    if (_handlingIntent) {
      _queuedIntentUri = uri;
      return;
    }
    _handlingIntent = true;
    try {
      final navigator = Navigator.of(context);
      final rootRoute = ModalRoute.of(context);
      final closed = await EditorShell.closeActiveEditors(
        navigator,
        rootRoute: rootRoute,
      );
      if (!closed || !mounted) {
        _queuedIntentUri = null;
        return;
      }
      final targetUri = _queuedIntentUri ?? uri;
      _queuedIntentUri = null;
      final name = Uri.decodeComponent(targetUri.split('/').last);
      await openDocument(
        context,
        DocumentRef(uri: targetUri, name: name),
        widget.recents,
      );
    } finally {
      _handlingIntent = false;
      final next = _queuedIntentUri;
      _queuedIntentUri = null;
      if (next != null && mounted) {
        unawaited(_openFromIntent(next));
      }
    }
  }

  Future<void> _pickAndOpen() async {
    DocumentRef? ref;
    try {
      ref = await SafService.openDocument();
    } on SafException catch (e) {
      if (mounted) await showErrorDialog(context, 'Không chọn được file', e.message);
      return;
    }
    if (ref == null || !mounted) return;
    await openDocument(context, ref, widget.recents);
  }

  Future<void> _createNew() async {
    final type = await showModalBottomSheet<NewFileType>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Tạo file mới', style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final t in NewFileType.values)
              ListTile(
                leading: Icon(t.icon),
                title: Text(t.label),
                onTap: () => Navigator.pop(ctx, t),
              ),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;
    final baseName = 'Tai lieu moi';
    DocumentRef? target;
    try {
      target = await SafService.createDocument(
        suggestedName: '$baseName.${type.ext}',
        mime: type.mime,
      );
      if (target == null) return;
      // Tên do người dùng đặt trong hộp thoại hệ thống có thể khác đề xuất.
      final title = target.name.contains('.')
          ? target.name.substring(0, target.name.lastIndexOf('.'))
          : target.name;
      await SafService.writeBytes(target.uri, type.template(title));
    } on SafException catch (e) {
      if (mounted) await showErrorDialog(context, 'Không tạo được file', e.message);
      return;
    }
    if (!mounted) return;
    await openDocument(context, target, widget.recents);
  }

  Future<void> _remove(DocumentRef ref, int index) async {
    await widget.recents.remove(ref.uri);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    var undone = false;
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text('Đã gỡ "${ref.name}" khỏi danh sách'),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () {
            undone = true;
            widget.recents.restoreAt(index, ref);
          },
        ),
      ),
    );
    await controller.closed;
    // Chỉ thả quyền truy cập khi người dùng không hoàn tác.
    if (!undone) {
      try {
        await SafService.releasePermission(ref.uri);
      } catch (_) {
        // Không quan trọng nếu thả quyền thất bại.
      }
    }
  }

  Future<void> _clearAll() async {
    final items = List<DocumentRef>.of(widget.recents.items);
    if (items.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa toàn bộ danh sách?'),
        content: Text(
          'Gỡ ${items.length} file khỏi danh sách gần đây (file gốc trong máy không bị xóa).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xóa tất cả')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.recents.clearAll();
    for (final r in items) {
      try {
        await SafService.releasePermission(r.uri);
      } catch (_) {}
    }
  }

  Future<void> _chooseTheme() async {
    final mode = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Giao diện'),
        children: [
          for (final m in ThemeMode.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Row(
                children: [
                  Icon(
                    m == widget.settings.themeMode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(themeModeLabel(m)),
                ],
              ),
            ),
        ],
      ),
    );
    if (mode != null) await widget.settings.setThemeMode(mode);
  }

  Future<void> _about() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AboutPage(version: '${info.version} (${info.buildNumber})'),
    ));
  }

  List<DocumentRef> _visible(List<DocumentRef> items) {
    final q = _query.trim().toLowerCase();
    return items
        .where((r) => _filter.matches(r.kind))
        .where((r) => q.isEmpty || r.name.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Tìm file gần đây…',
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : const Text('ByBrowser'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Đóng tìm kiếm' : 'Tìm kiếm',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _searchCtrl.clear();
                _query = '';
              }
            }),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'new':
                  _createNew();
                case 'ai':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AiSettingsPage()),
                  );
                case 'clear':
                  _clearAll();
                case 'theme':
                  _chooseTheme();
                case 'about':
                  _about();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'new',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.note_add_outlined),
                  title: Text('Tạo file mới'),
                ),
              ),
              PopupMenuItem(
                value: 'ai',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.auto_awesome_outlined),
                  title: Text('Cài đặt Trợ lý AI'),
                ),
              ),
              PopupMenuItem(
                value: 'clear',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.clear_all),
                  title: Text('Xóa danh sách gần đây'),
                ),
              ),
              PopupMenuItem(
                value: 'theme',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.brightness_6_outlined),
                  title: Text('Giao diện sáng / tối'),
                ),
              ),
              PopupMenuItem(
                value: 'about',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.info_outline),
                  title: Text('Giới thiệu & giới hạn'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.recents,
        builder: (context, _) {
          final all = widget.recents.items;
          if (all.isEmpty) return _EmptyState(onOpen: _pickAndOpen, onCreate: _createNew);
          final items = _visible(all);
          return Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  itemCount: RecentFilter.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, i) {
                    final f = RecentFilter.values[i];
                    return FilterChip(
                      label: Text(f.label),
                      selected: _filter == f,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _filter = f),
                    );
                  },
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('Không có file phù hợp.'))
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final ref = items[i];
                          return Dismissible(
                            key: ValueKey(ref.uri),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: Theme.of(context).colorScheme.errorContainer,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 24),
                              child: Icon(Icons.delete_outline,
                                  color: Theme.of(context).colorScheme.onErrorContainer),
                            ),
                            onDismissed: (_) => _remove(ref, all.indexOf(ref)),
                            child: ListTile(
                              leading: _KindIcon(kind: ref.kind),
                              title: Text(ref.name,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                [ref.kind.label, formatFileSize(ref.size)]
                                    .where((s) => s.isNotEmpty)
                                    .join(' · '),
                              ),
                              onTap: () => openDocument(context, ref, widget.recents),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'new',
            tooltip: 'Tạo file mới',
            onPressed: _createNew,
            child: const Icon(Icons.note_add_outlined),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'open',
            onPressed: _pickAndOpen,
            icon: const Icon(Icons.folder_open),
            label: const Text('Mở file'),
          ),
        ],
      ),
    );
  }
}

class _KindIcon extends StatelessWidget {
  const _KindIcon({required this.kind});
  final DocumentKind kind;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (kind) {
      DocumentKind.text => (Icons.description_outlined, Colors.blueGrey),
      DocumentKind.markdown => (Icons.article_outlined, Colors.indigo),
      DocumentKind.html => (Icons.language_outlined, Colors.deepOrange),
      DocumentKind.xlsx => (Icons.table_chart_outlined, Colors.green),
      DocumentKind.csv => (Icons.grid_on_outlined, Colors.teal),
      DocumentKind.docx => (Icons.article_outlined, Colors.blue),
      DocumentKind.pdf => (Icons.picture_as_pdf_outlined, Colors.red),
      DocumentKind.pptx => (Icons.slideshow_outlined, Colors.orange),
      DocumentKind.unsupported => (Icons.insert_drive_file_outlined, Colors.grey),
    };
    return CircleAvatar(
      backgroundColor: color.withValues(alpha: 0.15),
      child: Icon(icon, color: color),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onOpen, required this.onCreate});
  final VoidCallback onOpen;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open, size: 80, color: theme.colorScheme.primary),
            const SizedBox(height: 24),
            Text('Chưa có file nào', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Nhấn "Mở file" để chọn văn bản, Markdown, HTML, CSV, Excel, Word, '
              'PDF hoặc PowerPoint trong máy — hoặc tạo file mới. '
              'Dùng nút ✨ trong mỗi tài liệu để AI tóm tắt và phân tích.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Tạo file mới'),
            ),
          ],
        ),
      ),
    );
  }
}
