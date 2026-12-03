import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../shared/dialogs.dart';
import 'ai_settings.dart';
import 'ai_settings_page.dart';
import 'document_context_extractor.dart';
import 'gemini_client.dart';

/// Mở bảng Trợ lý AI dạng BottomSheet cho tài liệu đang mở.
///
/// Luôn kiểm tra hộp thoại xác nhận quyền riêng tư trước lần gửi dữ liệu đầu
/// tiên và kiểm tra API Key trước khi gọi mạng.
Future<void> showAiAssistantSheet(
  BuildContext context, {
  required Future<DocumentAiContext> Function() loadContext,
  ValueChanged<String>? onInsertText,
  AiSettings? settings,
  GeminiClient? client,
}) async {
  final aiSettings = settings ?? appAiSettings;
  if (!aiSettings.isLoaded) await aiSettings.load();
  if (!context.mounted) return;

  if (!aiSettings.hasAcceptedPrivacy) {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận quyền riêng tư Trợ lý AI'),
        content: const Text(
          'ByBrowser hoạt động offline cho việc đọc/sửa file. Khi bạn dùng '
          'Trợ lý AI, nội dung của tài liệu đang mở sẽ được gửi qua Internet '
          'tới Google Gemini API bằng API Key của chính bạn để tổng hợp và '
          'phân tích.\n\nBạn có đồng ý tiếp tục?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đồng ý'),
          ),
        ],
      ),
    );
    if (accepted != true || !context.mounted) return;
    await aiSettings.acceptPrivacy();
  }

  if (!aiSettings.hasApiKey && context.mounted) {
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chưa có Gemini API Key'),
        content: const Text(
          'Bạn cần nhập Gemini API Key cá nhân trong Cài đặt AI để sử dụng '
          'tính năng tổng hợp và phân tích tài liệu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mở Cài đặt AI'),
          ),
        ],
      ),
    );
    if (openSettings == true && context.mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AiSettingsPage(settings: aiSettings, client: client),
        ),
      );
    }
    if (!aiSettings.hasApiKey || !context.mounted) return;
  }
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, scrollController) => AiAssistantSheet(
        loadContext: loadContext,
        onInsertText: onInsertText,
        settings: aiSettings,
        client: client,
        scrollController: scrollController,
      ),
    ),
  );
}

class _ChatTurn {
  _ChatTurn({required this.role, required this.text, this.isError = false});

  final String role;
  String text;
  final bool isError;
}

class AiAssistantSheet extends StatefulWidget {
  const AiAssistantSheet({
    super.key,
    required this.loadContext,
    this.onInsertText,
    this.settings,
    this.client,
    this.scrollController,
  });

  final Future<DocumentAiContext> Function() loadContext;
  final ValueChanged<String>? onInsertText;
  final AiSettings? settings;
  final GeminiClient? client;
  final ScrollController? scrollController;

  @override
  State<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends State<AiAssistantSheet> {
  late final AiSettings _settings = widget.settings ?? appAiSettings;
  late final GeminiClient _client = widget.client ?? GeminiClient();
  late final bool _ownsClient = widget.client == null;

  final _input = TextEditingController();
  final List<_ChatTurn> _messages = [];
  DocumentAiContext? _docContext;
  bool _loadingContext = true;
  bool _streaming = false;
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _loadDocContext();
  }

  Future<void> _loadDocContext() async {
    try {
      final ctx = await widget.loadContext();
      if (mounted) {
        setState(() {
          _docContext = ctx;
          _loadingContext = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingContext = false);
        showSnack(context, 'Không trích xuất được nội dung tài liệu: $e');
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _input.dispose();
    if (_ownsClient) _client.close();
    super.dispose();
  }

  void _stopStreaming() {
    _sub?.cancel();
    _sub = null;
    if (mounted) setState(() => _streaming = false);
  }

  Future<void> _send(String rawPrompt) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || _streaming) return;
    final ctx = _docContext;
    if (ctx == null || ctx.isEmpty) {
      showSnack(
        context,
        ctx?.note ?? 'Tài liệu trống hoặc không thể trích xuất nội dung.',
      );
      return;
    }

    _input.clear();
    final history = <GeminiMessage>[
      for (final m in _messages)
        if (!m.isError) GeminiMessage(role: m.role, text: m.text),
      GeminiMessage(role: 'user', text: prompt),
    ];

    final assistantTurn = _ChatTurn(role: 'model', text: '');
    setState(() {
      _messages.add(_ChatTurn(role: 'user', text: prompt));
      _messages.add(assistantTurn);
      _streaming = true;
    });

    final stream = _client.streamGenerateContent(
      apiKey: _settings.apiKey,
      model: _settings.model,
      history: history,
      systemInstruction: ctx.buildSystemInstruction(),
      inlinePdfBytes: ctx.inlinePdfBytes,
    );

    _sub = stream.listen(
      (chunk) {
        if (!mounted) return;
        setState(() {
          assistantTurn.text += chunk;
        });
      },
      onError: (Object err) {
        if (!mounted) return;
        setState(() {
          if (assistantTurn.text.isEmpty) {
            _messages.removeLast();
          }
          _messages.add(_ChatTurn(role: 'model', text: '$err', isError: true));
          _streaming = false;
          _sub = null;
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          if (assistantTurn.text.isEmpty) {
            assistantTurn.text = '(Không nhận được phản hồi từ model.)';
          }
          _streaming = false;
          _sub = null;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctx = _docContext;
    final quickActions = ctx == null
        ? const <AiQuickAction>[]
        : DocumentContextExtractor.quickActionsFor(
            ctx.kind,
            extension: ctx.extension,
          );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Trợ lý AI · ${ctx?.title ?? 'Đang nạp…'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        _settings.model,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_messages.isNotEmpty)
                  IconButton(
                    tooltip: 'Xóa hội thoại',
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: _streaming
                        ? null
                        : () => setState(() => _messages.clear()),
                  ),
                IconButton(
                  tooltip: 'Cài đặt AI',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AiSettingsPage(
                          settings: _settings,
                          client: _client,
                        ),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
          ),
          if (_loadingContext)
            const LinearProgressIndicator()
          else if (ctx?.note != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  ctx!.note!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.tertiary,
                  ),
                ),
              ),
            ),
          if (quickActions.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                itemCount: quickActions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final qa = quickActions[i];
                  return ActionChip(
                    label: Text(qa.label),
                    onPressed: _streaming || _loadingContext
                        ? null
                        : () => _send(qa.prompt),
                  );
                },
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Chọn một tác vụ nhanh ở trên hoặc đặt câu hỏi về '
                        'nội dung tài liệu này.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) {
                      final m = _messages[i];
                      final isUser = m.role == 'user';
                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * 0.88,
                          ),
                          decoration: BoxDecoration(
                            color: m.isError
                                ? scheme.errorContainer
                                : isUser
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (isUser)
                                Text(
                                  m.text,
                                  style: TextStyle(
                                    color: scheme.onPrimaryContainer,
                                  ),
                                )
                              else if (m.isError)
                                Text(
                                  m.text,
                                  style: TextStyle(
                                    color: scheme.onErrorContainer,
                                  ),
                                )
                              else if (m.text.isEmpty && _streaming)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                MarkdownBody(
                                  data: m.text,
                                  selectable: true,
                                ),
                              if (!isUser && !m.isError && m.text.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                        icon: const Icon(Icons.copy, size: 15),
                                        label: const Text('Sao chép'),
                                        onPressed: () {
                                          Clipboard.setData(
                                            ClipboardData(text: m.text),
                                          );
                                          showSnack(context, 'Đã sao chép.');
                                        },
                                      ),
                                      if (widget.onInsertText != null)
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                          ),
                                          icon: const Icon(
                                            Icons.post_add_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Chèn vào file'),
                                          onPressed: () {
                                            widget.onInsertText!(m.text);
                                            Navigator.pop(context);
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: const InputDecoration(
                      hintText: 'Hỏi AI về tài liệu này…',
                      isDense: true,
                      filled: true,
                      border: OutlineInputBorder(borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                if (_streaming)
                  IconButton.filledTonal(
                    tooltip: 'Dừng',
                    icon: const Icon(Icons.stop),
                    onPressed: _stopStreaming,
                  )
                else
                  IconButton.filled(
                    tooltip: 'Gửi',
                    icon: const Icon(Icons.send),
                    onPressed: _loadingContext
                        ? null
                        : () => _send(_input.text),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
