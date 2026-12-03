import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/timer_notification_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/services/wakelock_service.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/voice_command.dart';
import '../../data/cooking_flow.dart';
import '../../data/providers.dart';
import '../../models/active_timer.dart';
import '../../models/recipe.dart';
import '../shared_states.dart';
import 'cooking_dialogs.dart';
import 'cooking_finish.dart';
import 'cooking_speaker.dart';
import 'cooking_widgets.dart';
import 'sos_sheet.dart';
import 'timer_alerts.dart';
import 'timer_controller.dart';

/// Màn Cooking Mode: tải món rồi giao cho [CookingView].
class CookingScreen extends ConsumerWidget {
  const CookingScreen({
    super.key,
    required this.recipeId,
    this.servings,
    this.resume = false,
  });

  final String recipeId;
  final int? servings;

  /// true: mở lại đúng bước của phiên nấu dở (từ "Tiếp tục nấu").
  final bool resume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recipeByIdProvider(recipeId));
    // Giữ nguyên màn khi dữ liệu được làm mới, tránh mất trạng thái đang nấu.
    return async.when(
      skipLoadingOnReload: true,
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingView()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          message: 'Không đọc được công thức này.',
          onRetry: () => ref.invalidate(recipeByIdProvider(recipeId)),
        ),
      ),
      data: (recipe) {
        if (recipe == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyView(
              message: 'Không tìm thấy món này.',
              icon: Icons.restaurant,
            ),
          );
        }
        return CookingView(
          key: ValueKey(recipe.id),
          recipe: recipe,
          servings: servings,
          resume: resume,
        );
      },
    );
  }
}

class CookingView extends ConsumerStatefulWidget {
  const CookingView({
    super.key,
    required this.recipe,
    this.servings,
    this.resume = false,
  });

  final Recipe recipe;
  final int? servings;
  final bool resume;

  @override
  ConsumerState<CookingView> createState() => _CookingViewState();
}

class _CookingViewState extends ConsumerState<CookingView> {
  late final WakelockService _wakelock;
  late final TtsService _tts;
  late final VoiceCommandService _voice;
  late final CookingFlow _flow;
  late final Clock _clock;
  late final TimerNotificationService _notifications;
  late final RecipeRevision _revision;
  late final PageController _pageController;
  late final ValueNotifier<int> _nowMs;
  late final int _servings;
  Timer? _ticker;

  int _index = 0;
  bool _autoRead = false;
  bool _listening = false;
  late final ExpiredTimerAlerts _alerts;
  late final CookingSpeaker _speaker;

  Recipe get _recipe => widget.recipe;
  RecipeStep get _step => _recipe.steps[_index];

  @override
  void initState() {
    super.initState();
    _wakelock = ref.read(wakelockServiceProvider);
    _tts = ref.read(ttsServiceProvider);
    _voice = ref.read(voiceCommandServiceProvider);
    _flow = ref.read(cookingFlowProvider);
    _clock = ref.read(clockProvider);
    _notifications = ref.read(timerNotificationServiceProvider);
    _revision = ref.read(recipeRevisionProvider.notifier);

    final session = widget.resume
        ? ref.read(cookingSessionRepositoryProvider).load()
        : null;
    final resumed = session != null && session.recipeId == _recipe.id
        ? session
        : null;
    _servings = (widget.servings ?? resumed?.servings ?? _recipe.baseServings)
        .clamp(1, 12);
    _index = (resumed?.stepIndex ?? 0).clamp(0, _recipe.steps.length - 1);
    _pageController = PageController(initialPage: _index);
    _nowMs = ValueNotifier<int>(_clock.nowMs());
    _speaker = CookingSpeaker(_tts, _snack);
    _alerts = ExpiredTimerAlerts(
      ref: ref,
      clock: _clock,
      context: () => context,
      isActive: () => mounted,
    );

    unawaited(_wakelock.enable());
    unawaited(_saveStep());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _alerts.check());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_wakelock.disable());
    unawaited(_tts.stop());
    unawaited(_voice.stop());
    _pageController.dispose();
    _nowMs.dispose();
    // Cập nhật Home ("Tiếp tục nấu") sau khi cây widget ổn định.
    scheduleMicrotask(() {
      try {
        _revision.bump();
      } on Object {
        // Container đã bị huỷ (đóng app): bỏ qua.
      }
    });
    super.dispose();
  }

  void _snack(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  // ---- Bước & phiên nấu ----

  Future<void> _saveStep() async {
    // Bản nháp chỉ sống trong bộ nhớ: không thể "tiếp tục nấu" sau khi mở lại app.
    if (isDraftId(_recipe.id)) return;
    try {
      await _flow.saveStep(
        recipeId: _recipe.id,
        stepIndex: _index,
        servings: _servings,
      );
    } on Object catch (e) {
      debugPrint('Không lưu được phiên nấu: $e');
    }
  }

  void _onPageChanged(int i) {
    setState(() => _index = i);
    unawaited(_saveStep());
    unawaited(_tts.stop());
    if (_autoRead) unawaited(_speakCurrent());
  }

  void _goTo(int i) {
    if (i < 0 || i >= _recipe.steps.length) return;
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _finish() async {
    var skillTitles = const <String>[];
    final done = await finishCooking(
      context: context,
      ref: ref,
      flow: _flow,
      recipe: _recipe,
      servings: _servings,
      nowMs: _clock.nowMs,
      snack: _snack,
      onSkillsCompleted: (titles) => skillTitles = titles,
    );
    if (!done || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    context.canPop() ? context.pop() : context.go('/');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Đã nấu xong ${_recipe.title}. Chúc ngon miệng!'
            '${skillTitles.isEmpty ? '' : '\n🎉 Hoàn thành kỹ năng: ${skillTitles.join(', ')}'}',
          ),
        ),
      );
  }

  // ---- TTS ----

  Future<void> _speakCurrent() async {
    await _speaker.speak(_step);
  }

  Future<void> _toggleAutoRead(bool value) async {
    if (!value) {
      setState(() => _autoRead = false);
      await _tts.stop();
      return;
    }
    if (!await _speaker.ensure() || !mounted) return;
    setState(() => _autoRead = true);
    await _speakCurrent();
  }

  // ---- Giọng nói ----

  Future<void> _onMic() async {
    if (_listening) {
      await _voice.stop();
      return;
    }
    await _tts.stop(); // tránh mic thu lại giọng TTS
    if (!mounted) return;
    setState(() => _listening = true);
    final result = await _voice.listenOnce();
    if (!mounted) return;
    setState(() => _listening = false);
    final error = result.error;
    if (error != null) {
      _snack(voiceErrorMessage(error));
      return;
    }
    final text = result.text ?? '';
    if (text.trim().isEmpty) {
      _snack('Không nghe rõ, hãy bấm mic và nói lại.');
      return;
    }
    await _handleCommand(parseVoiceCommand(text));
  }

  Future<void> _handleCommand(VoiceCommand command) async {
    switch (command) {
      case NextStepCommand():
        if (_index >= _recipe.steps.length - 1) {
          _snack('Đây là bước cuối. Bấm "Hoàn thành" khi nấu xong.');
        } else {
          _goTo(_index + 1);
        }
      case PreviousStepCommand():
        _goTo(_index - 1);
      case RepeatStepCommand():
        await _speakCurrent();
      case StartTimerCommand(:final seconds):
        final s = seconds ?? _step.durationSeconds;
        if (s <= 0) {
          _snack('Bước này chưa có thời gian. Hãy nói ví dụ "hẹn giờ 5 phút".');
        } else {
          await _startTimer(s);
        }
      case AskAiCommand(:final text):
        _openAssistant(text);
    }
  }

  void _openAssistant(String question) {
    unawaited(_tts.stop());
    unawaited(
      showSosSheet(
        context,
        recipe: _recipe,
        stepIndex: _index,
        initialQuestion: question,
      ),
    );
  }

  // ---- Hẹn giờ ----

  Future<void> _startTimer(int seconds) async {
    final step = _step;
    final result = await ref
        .read(timerControllerProvider.notifier)
        .start(
          recipeId: _recipe.id,
          label: step.title.isNotEmpty ? step.title : 'Bước ${step.order}',
          stepOrder: step.order,
          durationSeconds: seconds,
          notificationBody: _recipe.title,
        );
    if (!mounted) return;
    final feedback = timerStartFeedback(result, seconds);
    _snack(
      feedback.message,
      action: feedback.offerExactSettings
          ? SnackBarAction(
              label: 'Mở cài đặt',
              onPressed: () =>
                  unawaited(_notifications.openExactAlarmSettings()),
            )
          : null,
    );
  }

  void _onTick() {
    if (!mounted) return;
    _nowMs.value = _clock.nowMs();
    _alerts.check();
  }

  Future<void> _onTimerTap(ActiveTimer t) async {
    final controller = ref.read(timerControllerProvider.notifier);
    final action = await showTimerActionsSheet(context, t);
    if (action == 'add') {
      _alerts.rearm(t.id);
      await controller.addMinute(t.id);
    } else if (action == 'cancel') {
      await controller.cancel(t.id);
    }
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    final steps = _recipe.steps;
    final timers = ref.watch(timerControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _recipe.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Hỏi AI Chef',
            iconSize: 30,
            icon: const Icon(Icons.support_agent),
            onPressed: () => _openAssistant(''),
          ),
          const Text('Tự đọc', style: TextStyle(fontSize: 16)),
          Switch(value: _autoRead, onChanged: _toggleAutoRead),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          ValueListenableBuilder<int>(
            valueListenable: _nowMs,
            builder: (_, now, _) =>
                MiniTimerBar(timers: timers, nowMs: now, onTap: _onTimerTap),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: steps.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (_, i) => StepPage(
                step: steps[i],
                total: steps.length,
                servings: _servings,
                baseServings: _recipe.baseServings,
                onStartTimer: () => _startTimer(steps[i].durationSeconds),
              ),
            ),
          ),
          CookingControls(
            servings: _servings,
            isFirst: _index == 0,
            isLast: _index == steps.length - 1,
            listening: _listening,
            onIngredients: () => showIngredientsSheet(
              context,
              recipe: _recipe,
              servings: _servings,
            ),
            onMic: _onMic,
            onPrevious: () => _goTo(_index - 1),
            onNext: () => _goTo(_index + 1),
            onFinish: _finish,
          ),
        ],
      ),
    );
  }
}
