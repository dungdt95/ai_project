import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/app_lock_service.dart';
import '../utils/app_lock_logic.dart';

/// Bọc toàn app: khi bật "Khóa app", yêu cầu xác thực lúc mở app và khi quay
/// lại sau hơn 1 phút ở nền. Công tắc tắt (mặc định) -> không làm gì cả.
/// Không bao giờ khóa cứng: lỗi hệ thống -> cho vào và tắt khóa.
class AppLockGate extends StatefulWidget {
  final Widget child;
  final Authenticator? authenticator;
  const AppLockGate({super.key, required this.child, this.authenticator});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate>
    with WidgetsBindingObserver {
  late final Authenticator _auth;
  bool _locked = false;
  bool _authing = false;
  DateTime? _backgroundedAt;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _auth = widget.authenticator ?? LocalAuthenticator();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onStart());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<bool> _enabled() async {
    try {
      return await AppLockSettings.isEnabled(
          context.read<AppState>().settingsRepo);
    } catch (_) {
      return false;
    }
  }

  Future<void> _onStart() async {
    final enabled = await _enabled();
    if (!mounted || !shouldLockOnStart(enabled: enabled)) return;
    setState(() => _locked = true);
    await _unlock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authing) return; // hộp thoại xác thực làm app inactive/paused
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _backgroundedAt;
      _backgroundedAt = null;
      _onResume(since);
    }
  }

  Future<void> _onResume(DateTime? since) async {
    final enabled = await _enabled();
    if (!mounted) return;
    final lock = shouldLockOnResume(
      enabled: enabled,
      alreadyLocked: _locked,
      backgroundedAt: since,
      now: DateTime.now(),
    );
    if (!lock) return;
    if (!_locked) setState(() => _locked = true);
    await _unlock();
  }

  Future<void> _unlock() async {
    if (_authing) return;
    _authing = true;
    AuthResult result;
    try {
      result = await _auth.authenticate('Xác thực để mở Quản Lý Nhà Trọ');
    } catch (_) {
      result = AuthResult.systemError;
    } finally {
      _authing = false;
    }
    if (!mounted) return;
    final next = afterAuth(result);
    if (next.disableLock) {
      await AppLockSettings.setEnabled(context.read<AppState>().settingsRepo, false);
      if (!mounted) return;
      _notice = 'Không xác thực được do lỗi của máy nên đã tắt Khóa app. '
          'Bạn có thể bật lại trong Cài đặt.';
    }
    setState(() => _locked = next.locked);
    if (next.disableLock && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final msg = _notice;
        if (!mounted || msg == null) return;
        _notice = null;
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(msg)));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline, size: 64),
                      const SizedBox(height: 12),
                      const Text('Ứng dụng đang khóa',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _unlock,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Mở khóa'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
