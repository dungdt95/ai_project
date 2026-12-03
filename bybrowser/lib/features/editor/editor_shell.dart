import 'package:flutter/material.dart';

import '../../core/models/document_ref.dart';
import '../../core/recent/recent_files.dart';
import '../../core/saf/saf_service.dart';
import '../../shared/dialogs.dart';
import '../ai_assistant/ai_assistant_sheet.dart';
import '../ai_assistant/document_context_extractor.dart';
import 'document_editor.dart';

/// Khung chung cho mọi màn hình sửa file: AppBar với tên file, dấu `*` khi
/// chưa lưu, nút Lưu / Lưu thành…, chặn nút Back khi còn thay đổi.
class EditorShell extends StatefulWidget {
  const EditorShell({
    super.key,
    required this.document,
    required this.controller,
    required this.recents,
    required this.child,
    this.actions = const [],
    this.bottomBar,
    this.menuItems = const [],
    this.onMenuSelected,
    this.switchViewLabel,
    this.onSwitchView,
    this.aiContextLoader,
    this.onInsertAiText,
  });

  final DocumentRef document;
  final DocumentEditorController controller;
  final RecentFilesStore recents;
  final Widget child;

  /// Nút bổ sung cho từng loại editor (tìm kiếm, undo…).
  final List<Widget> actions;
  final Widget? bottomBar;

  /// Mục menu thêm vào menu ⋮ (sau "Lưu thành…"); giá trị trả về qua [onMenuSelected].
  final List<PopupMenuEntry<String>> menuItems;
  final ValueChanged<String>? onMenuSelected;

  /// Mục menu mở lại file bằng trình sửa khác (ví dụ CSV: bảng ↔ văn bản).
  /// Hỏi lưu nếu còn thay đổi, rồi gọi [onSwitchView] với file hiện tại
  /// (có thể đã đổi sau "Lưu thành…").
  final String? switchViewLabel;
  final ValueChanged<DocumentRef>? onSwitchView;

  /// Nếu khác null, hiển thị nút Trợ lý AI trên AppBar.
  final Future<DocumentAiContext> Function()? aiContextLoader;
  final ValueChanged<String>? onInsertAiText;

  @override
  State<EditorShell> createState() => _EditorShellState();

  /// Đóng tuần tự mọi màn hình đang mở phía trên Home theo đúng [PopScope].
  /// Trả về `false` nếu người dùng chọn Hủy hoặc lưu thất bại.
  static Future<bool> closeActiveEditors(
    NavigatorState navigator, {
    Route<dynamic>? rootRoute,
  }) =>
      _EditorShellState.closeActiveEditors(navigator, rootRoute: rootRoute);
}

class _EditorShellState extends State<EditorShell> {
  static final List<_EditorShellState> _activeShells = [];

  late DocumentRef _doc = widget.document;
  bool _saving = false;
  Future<bool>? _inFlightClose;
  Route<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _activeShells.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _route = null;
    _activeShells.remove(this);
    super.dispose();
  }

  static Future<bool> closeActiveEditors(
    NavigatorState navigator, {
    Route<dynamic>? rootRoute,
  }) async {
    var steps = 0;
    const maxSteps = 16;
    while (navigator.canPop() && steps < maxSteps) {
      if (rootRoute != null && rootRoute.isCurrent) return true;
      steps++;

      // 1. Nếu có EditorShell đang mở hộp thoại "Lưu thay đổi?" (từ Back/Intent trước),
      //    chờ hộp thoại đó hoàn tất thay vì gọi maybePop() làm đóng nhầm dialog.
      final pending = _activeShells
          .map((s) => s._inFlightClose)
          .whereType<Future<bool>>()
          .firstOrNull;
      if (pending != null) {
        final closed = await pending;
        if (!closed) return false;
        continue;
      }

      // 2. Nếu route trên cùng là một EditorShell:
      final currentShell = _activeShells.where((s) {
        if (!s.mounted) return false;
        final r = s._route;
        return r != null && r.navigator == navigator && r.isCurrent;
      }).firstOrNull;

      if (currentShell != null) {
        await navigator.maybePop();
        final inFlight = currentShell._inFlightClose;
        if (inFlight != null) {
          final closed = await inFlight;
          if (!closed) return false;
        }
        if (currentShell.mounted && (currentShell._route?.isCurrent ?? false)) {
          return false;
        }
        continue;
      }

      // 3. Route trên cùng không phải EditorShell (vd: dialog cảnh báo, AboutPage, UnsupportedPage).
      final popped = await navigator.maybePop();
      if (!popped) return false;
    }
    return !navigator.canPop() || (rootRoute?.isCurrent ?? false);
  }

  Future<bool> _save() async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      widget.controller.commitPending();
      final bytes = await widget.controller.encode();
      await SafService.writeBytes(_doc.uri, bytes);
      widget.controller.markSaved();
      _doc = _doc.copyWith(size: bytes.length);
      await widget.recents.touch(_doc);
      if (mounted) showSnack(context, 'Đã lưu "${_doc.name}"');
      return true;
    } on SafException catch (e) {
      if (mounted) setState(() => _saving = false);
      if (mounted) await showErrorDialog(context, 'Không lưu được', e.message);
      return false;
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      if (mounted) await showErrorDialog(context, 'Không lưu được', '$e');
      return false;
    } finally {
      if (mounted && _saving) setState(() => _saving = false);
    }
  }

  Future<void> _saveAs() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      widget.controller.commitPending();
      final bytes = await widget.controller.encode();
      DocumentRef? target;
      try {
        target = await SafService.createDocument(
          suggestedName: _doc.name,
          mime: widget.controller.saveMime,
        );
      } on SafException catch (e) {
        if (mounted) setState(() => _saving = false);
        if (mounted) {
          await showErrorDialog(context, 'Không tạo được file', e.message);
        }
        return;
      }
      if (target == null) return;
      await SafService.writeBytes(target.uri, bytes);
      widget.controller.markSaved();
      final savedDoc = target.copyWith(size: bytes.length);
      if (mounted) setState(() => _doc = savedDoc);
      await widget.recents.touch(savedDoc);
      if (mounted) showSnack(context, 'Đã lưu "${savedDoc.name}"');
    } on SafException catch (e) {
      if (mounted) setState(() => _saving = false);
      if (mounted) await showErrorDialog(context, 'Không lưu được', e.message);
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      if (mounted) await showErrorDialog(context, 'Không lưu được', '$e');
    } finally {
      if (mounted && _saving) setState(() => _saving = false);
    }
  }

  Future<void> _switchView() async {
    widget.controller.commitPending();
    if (widget.controller.hasPendingChanges) {
      final action = await showUnsavedDialog(context, _doc.name);
      if (action == UnsavedAction.cancel) return;
      if (action == UnsavedAction.save && !await _save()) return;
    }
    if (mounted) widget.onSwitchView?.call(_doc);
  }

  Future<bool> _requestClose() {
    final existing = _inFlightClose;
    if (existing != null) return existing;
    final future = _performClose();
    _inFlightClose = future;
    return future.whenComplete(() => _inFlightClose = null);
  }

  Future<void> _onBack() async {
    await _requestClose();
  }

  Future<bool> _performClose() async {
    widget.controller.commitPending();
    if (!widget.controller.hasPendingChanges) {
      if (mounted) Navigator.of(context).pop();
      return true;
    }
    final action = await showUnsavedDialog(context, _doc.name);
    if (!mounted) return false;
    switch (action) {
      case UnsavedAction.cancel:
        return false;
      case UnsavedAction.discard:
        Navigator.of(context).pop();
        return true;
      case UnsavedAction.save:
        if (await _save() && mounted) {
          Navigator.of(context).pop();
          return true;
        }
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final dirty = widget.controller.hasPendingChanges;
        return PopScope(
          canPop: !dirty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _onBack();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: BackButton(onPressed: _onBack),
              title: Text(
                dirty ? '${_doc.name} *' : _doc.name,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                if (widget.aiContextLoader != null)
                  IconButton(
                    tooltip: 'Trợ lý AI',
                    icon: const Icon(Icons.auto_awesome_outlined),
                    onPressed: () {
                      widget.controller.commitPending();
                      showAiAssistantSheet(
                        context,
                        loadContext: widget.aiContextLoader!,
                        onInsertText: widget.onInsertAiText,
                      );
                    },
                  ),
                ...widget.actions,
                IconButton(
                  tooltip: 'Lưu (ghi đè file gốc)',
                  icon: _saving
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  onPressed: dirty && !_saving ? _save : null,
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'saveAs') {
                      _saveAs();
                    } else if (v == 'switchView') {
                      _switchView();
                    } else {
                      widget.onMenuSelected?.call(v);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'saveAs',
                      enabled: !_saving,
                      child: const ListTile(
                        dense: true,
                        leading: Icon(Icons.save_as_outlined),
                        title: Text('Lưu thành…'),
                      ),
                    ),
                    if (widget.switchViewLabel != null)
                      PopupMenuItem(
                        value: 'switchView',
                        enabled: !_saving,
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.swap_horiz),
                          title: Text(widget.switchViewLabel!),
                        ),
                      ),
                    if (widget.menuItems.isNotEmpty) const PopupMenuDivider(),
                    ...widget.menuItems,
                  ],
                ),
              ],
            ),
            // bottomBar nằm trong body (không dùng bottomNavigationBar) để luôn
            // hiển thị phía trên bàn phím.
            body: widget.bottomBar == null
                ? widget.child
                : Column(
                    children: [
                      Expanded(child: widget.child),
                      widget.bottomBar!,
                    ],
                  ),
          ),
        );
      },
    );
  }
}
