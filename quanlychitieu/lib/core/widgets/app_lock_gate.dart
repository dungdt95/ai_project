import 'package:flutter/material.dart';
import '../../data/repositories/settings_repository.dart';
import '../../services/auth_service.dart';

/// Khóa nội dung app khi mở nguội và khi quay lại sau [lockAfter] ở nền.
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  static const lockAfter = Duration(seconds: 30);

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final _settings = SettingsRepository();
  // Mặc định khóa cho tới khi đọc xong cài đặt, tránh lộ nội dung lúc mở app.
  bool _locked = true;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lockIfEnabled();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (AuthService.inProgress) return;
    if (state == AppLifecycleState.paused) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (pausedAt != null &&
          DateTime.now().difference(pausedAt) >= AppLockGate.lockAfter) {
        _lockIfEnabled();
      }
    }
  }

  Future<void> _lockIfEnabled() async {
    final enabled = await _settings.isPinEnabled();
    if (!mounted) return;
    if (!enabled) {
      setState(() => _locked = false);
      return;
    }
    setState(() => _locked = true);
    await _unlock();
  }

  Future<void> _unlock() async {
    final ok = await AuthService.authenticate('Xác thực để mở ứng dụng');
    // Hộp thoại vừa đóng có thể kèm paused/resumed muộn: không tính là "ở nền".
    _pausedAt = null;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_locked) Positioned.fill(child: _LockScreen(onUnlock: _unlock)),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  final VoidCallback onUnlock;
  const _LockScreen({required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 64, color: scheme.primary),
            const SizedBox(height: 16),
            Text('Ứng dụng đã khóa', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onUnlock,
              icon: const Icon(Icons.lock_open),
              label: const Text('Mở khóa'),
            ),
          ],
        ),
      ),
    );
  }
}
