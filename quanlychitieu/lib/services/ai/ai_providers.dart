import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/data_version_provider.dart';
import 'ai_config_service.dart';

final aiConfigServiceProvider = Provider<AiConfigService>((ref) => AiConfigService());

/// AI đã bật và có khóa. Tải lại khi dữ liệu đổi (vd. sau khôi phục backup); màn cài đặt AI
/// gọi `ref.invalidate` sau khi người dùng đổi cấu hình.
final aiReadyProvider = FutureProvider<bool>((ref) {
  ref.watch(dataVersionProvider);
  return ref.watch(aiConfigServiceProvider).isReady();
});
