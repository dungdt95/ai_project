import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/services/image_service.dart';
import '../../core/utils/html_text.dart';
import '../../core/utils/link_kind.dart';
import '../../data/import_providers.dart';
import '../../data/providers.dart';
import '../../models/recipe.dart';
import '../shared_states.dart';

enum _ImportMode { images, text, link }

/// Nhập công thức bằng AI từ ảnh / văn bản dán / link (PLAN_PHASE2 §5.1).
/// Kết quả là bản nháp: kiểm tra rồi bấm Lưu ở màn Chi tiết.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final _text = TextEditingController();
  final _link = TextEditingController();
  final List<Uint8List> _images = [];
  _ImportMode _mode = _ImportMode.link;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSourceKind source) async {
    final room = ImageService.maxImages - _images.length;
    if (room <= 0) return;
    final picked = await ref
        .read(imageServiceProvider)
        .pick(source, maxCount: room);
    if (picked.isEmpty || !mounted) return;
    setState(() => _images.addAll(picked.take(room)));
  }

  Future<Recipe> _run() {
    final service = ref.read(recipeImportServiceProvider);
    final profile = ref.read(familyProfileProvider);
    return switch (_mode) {
      _ImportMode.images => service.fromImages(_images, profile: profile),
      _ImportMode.text => service.fromText(_text.text, profile: profile),
      _ImportMode.link => service.fromLink(_link.text, profile: profile),
    };
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final recipe = await _run();
      ref.read(draftRecipesProvider.notifier).put(recipe);
      if (!mounted) return;
      context.push('/recipes/${recipe.id}');
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Không đọc được công thức. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = ref.watch(apiKeyStatusProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Nhập công thức bằng AI')),
      body: key.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Không đọc được trạng thái API Key.',
          onRetry: () => ref.invalidate(apiKeyStatusProvider),
        ),
        data: (hasKey) {
          if (!hasKey) {
            return NeedKeyView(
              message: 'Cần API Key để nhập công thức bằng AI',
              onOpenSettings: () => context.push('/settings'),
            );
          }
          if (_busy) return const LoadingView(message: 'Đang đọc công thức…');
          return _form(context);
        },
      ),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'AI đọc nội dung bạn đưa vào và soạn thành công thức nháp. '
          'Bạn kiểm tra lại rồi mới lưu.',
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        SegmentedButton<_ImportMode>(
          segments: const [
            ButtonSegment(
              value: _ImportMode.link,
              icon: Icon(Icons.link),
              label: Text('Link'),
            ),
            ButtonSegment(
              value: _ImportMode.text,
              icon: Icon(Icons.notes),
              label: Text('Văn bản'),
            ),
            ButtonSegment(
              value: _ImportMode.images,
              icon: Icon(Icons.photo_camera),
              label: Text('Ảnh'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() {
            _mode = s.first;
            _error = null;
          }),
        ),
        const SizedBox(height: 16),
        switch (_mode) {
          _ImportMode.link => _linkInput(theme),
          _ImportMode.text => _textInput(),
          _ImportMode.images => _imageInput(),
        },
        if (_error != null)
          Card(
            color: theme.colorScheme.errorContainer,
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: theme.textTheme.bodyLarge),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _submit,
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Trích công thức'),
        ),
      ],
    );
  }

  Widget _linkInput(ThemeData theme) {
    final kind = classifyLink(_link.text).kind;
    final warn = _link.text.trim().isNotEmpty && kind == LinkKind.unsupported;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _link,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Link bài viết hoặc video YouTube',
            hintText: 'https://…',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.link),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          warn
              ? 'Chưa đọc được link này (TikTok, Facebook, Instagram hoặc trang '
                    'YouTube không phải video). Hãy dán phần mô tả công thức vào '
                    'tab Văn bản.'
              : 'Hỗ trợ trang web công thức và video YouTube công khai. '
                    'TikTok/Facebook chưa đọc được: hãy dán mô tả vào tab Văn bản.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: warn ? theme.colorScheme.error : null,
          ),
        ),
      ],
    );
  }

  Widget _textInput() => TextField(
    controller: _text,
    minLines: 8,
    maxLines: 14,
    maxLength: maxImportChars,
    decoration: const InputDecoration(
      labelText: 'Dán nội dung công thức',
      alignLabelWithHint: true,
      border: OutlineInputBorder(),
    ),
  );

  Widget _imageInput() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () => _pick(ImageSourceKind.camera),
            icon: const Icon(Icons.photo_camera),
            label: const Text('Chụp ảnh'),
          ),
          OutlinedButton.icon(
            onPressed: () => _pick(ImageSourceKind.gallery),
            icon: const Icon(Icons.photo_library),
            label: const Text('Chọn ảnh'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'Ảnh trang sách, giấy ghi tay hoặc ảnh chụp màn hình '
        '(tối đa ${ImageService.maxImages} ảnh): '
        '${_images.length}/${ImageService.maxImages}',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < _images.length; i++)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _images[i],
                    width: 96,
                    height: 96,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(
                      width: 96,
                      height: 96,
                      child: Icon(Icons.image),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton.filled(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Bỏ ảnh ${i + 1}',
                    onPressed: () => setState(() => _images.removeAt(i)),
                    icon: const Icon(Icons.close, size: 16),
                  ),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}
