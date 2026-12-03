import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/services/image_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../data/providers.dart';
import '../../models/recipe.dart';
import '../shared_states.dart';
import 'cooking_dialogs.dart';

/// AI Chef SOS: hỏi nhanh khi đang nấu (text / mic / ảnh), kèm ngữ cảnh món + bước.
Future<void> showSosSheet(
  BuildContext context, {
  required Recipe recipe,
  required int stepIndex,
  String initialQuestion = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SosSheet(
      recipe: recipe,
      stepIndex: stepIndex,
      initialQuestion: initialQuestion,
    ),
  );
}

class SosSheet extends ConsumerStatefulWidget {
  const SosSheet({
    super.key,
    required this.recipe,
    required this.stepIndex,
    this.initialQuestion = '',
  });

  final Recipe recipe;
  final int stepIndex;
  final String initialQuestion;

  @override
  ConsumerState<SosSheet> createState() => _SosSheetState();
}

class _SosSheetState extends ConsumerState<SosSheet> {
  late final TextEditingController _text;
  Uint8List? _image;
  String? _answer;
  String? _error;
  bool _loading = false;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.initialQuestion);
    if (widget.initialQuestion.trim().isNotEmpty) {
      unawaited(
        ref.read(apiKeyStatusProvider.future).then((has) {
          if (has && mounted) return _send();
        }),
      );
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = _text.text.trim();
    if (question.isEmpty || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _answer = null;
    });
    try {
      final answer = await ref
          .read(recipeAiServiceProvider)
          .askSos(
            recipe: widget.recipe,
            stepIndex: widget.stepIndex,
            question: question,
            profile: ref.read(familyProfileProvider),
            image: _image,
          );
      if (mounted) setState(() => _answer = answer);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _mic() async {
    final voice = ref.read(voiceCommandServiceProvider);
    if (_listening) {
      await voice.stop();
      return;
    }
    await ref.read(ttsServiceProvider).stop();
    if (!mounted) return;
    setState(() => _listening = true);
    final result = await voice.listenOnce();
    if (!mounted) return;
    setState(() => _listening = false);
    final err = result.error;
    if (err != null) {
      setState(() => _error = voiceErrorMessage(err));
      return;
    }
    final heard = (result.text ?? '').trim();
    if (heard.isEmpty) {
      setState(() => _error = voiceErrorMessage(VoiceError.noSpeech));
      return;
    }
    _text.text = heard;
    await _send();
  }

  Future<void> _pickImage(ImageSourceKind source) async {
    final images = await ref
        .read(imageServiceProvider)
        .pick(source, maxCount: 1);
    if (images.isNotEmpty && mounted) setState(() => _image = images.first);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasKey = ref.watch(apiKeyStatusProvider);
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: hasKey.when(
          loading: () => const SizedBox(height: 200, child: LoadingView()),
          error: (e, _) => SizedBox(
            height: 240,
            child: ErrorView(
              message: 'Không đọc được trạng thái API Key.',
              onRetry: () => ref.invalidate(apiKeyStatusProvider),
            ),
          ),
          data: (has) {
            if (!has) {
              return SizedBox(
                height: 360,
                child: NeedKeyView(
                  message: 'Cần API Key để hỏi AI Chef',
                  onOpenSettings: () {
                    Navigator.of(context).pop();
                    context.push('/settings');
                  },
                ),
              );
            }
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                Text('Hỏi AI Chef', style: theme.textTheme.titleLarge),
                Text(
                  '${widget.recipe.title} · bước ${widget.stepIndex + 1}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  minLines: 2,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  style: const TextStyle(fontSize: 20),
                  decoration: const InputDecoration(
                    hintText: 'Ví dụ: nước kho bị mặn thì cứu thế nào?',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton.filledTonal(
                      tooltip: _listening ? 'Đang nghe…' : 'Nói câu hỏi',
                      iconSize: 32,
                      onPressed: _loading ? null : _mic,
                      icon: Icon(_listening ? Icons.hearing : Icons.mic),
                    ),
                    IconButton.outlined(
                      tooltip: 'Chụp ảnh',
                      iconSize: 28,
                      onPressed: _loading
                          ? null
                          : () => _pickImage(ImageSourceKind.camera),
                      icon: const Icon(Icons.photo_camera),
                    ),
                    IconButton.outlined(
                      tooltip: 'Chọn ảnh',
                      iconSize: 28,
                      onPressed: _loading
                          ? null
                          : () => _pickImage(ImageSourceKind.gallery),
                      icon: const Icon(Icons.photo_library),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(120, 56),
                      ),
                      onPressed: _loading ? null : _send,
                      icon: const Icon(Icons.send),
                      label: const Text('Hỏi'),
                    ),
                  ],
                ),
                if (_image != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            _image!,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _image = null),
                          child: const Text('Bỏ ảnh'),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_error != null)
                  Text(
                    _error!,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                if (_answer != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: SelectableText(
                        _answer!,
                        style: const TextStyle(fontSize: 22, height: 1.4),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
