import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../services/ai/ai_client.dart';
import '../../../services/ai/ai_providers.dart';
import '../../../services/ai/ai_transaction_service.dart';
import '../../transactions/presentation/add_transaction_screen.dart';

String _mimeOf(XFile f) {
  final declared = f.mimeType;
  if (declared != null && declared.startsWith('image/')) return declared;
  final name = f.path.toLowerCase();
  if (name.endsWith('.png')) return 'image/png';
  if (name.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

/// Chọn ảnh hóa đơn → AI đọc → mở form thêm giao dịch điền sẵn. Không bao giờ tự lưu.
Future<void> startReceiptScan(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Chụp hóa đơn'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Chọn từ thư viện'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text('Ảnh sẽ được gửi tới Gemini để đọc. Bạn xem lại kết quả trước khi lưu.',
                style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    ),
  );
  if (source == null) return;

  void snack(String m) => messenger.showSnackBar(SnackBar(content: Text(m)));
  final XFile? file;
  try {
    file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 80);
  } catch (e) {
    debugPrint('Chọn ảnh lỗi: ${e.runtimeType}');
    snack('Không mở được máy ảnh/thư viện ảnh. Hãy kiểm tra quyền truy cập.');
    return;
  }
  if (file == null) return;

  if (!context.mounted) return;
  // showDialog dùng root navigator; giữ tham chiếu để luôn đóng được hộp thoại chờ kể cả khi
  // màn gọi đã bị hủy trong lúc chờ AI.
  final dialogNavigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text('AI đang đọc hóa đơn...')),
          ],
        ),
      ),
    ),
  );
  ReceiptData? data;
  try {
    final bytes = await file.readAsBytes();
    final client = await ref.read(aiConfigServiceProvider).createClient();
    final cats = await CategoryRepository().getAll();
    data = await aiScanReceipt(client, bytes, _mimeOf(file), cats, now: DateTime.now());
  } on AiException catch (e) {
    snack(e.message);
  } catch (e) {
    debugPrint('Quét hóa đơn lỗi: ${e.runtimeType}');
    snack('Không đọc được hóa đơn. Vui lòng thử lại.');
  } finally {
    dialogNavigator.pop(); // đóng hộp thoại chờ
  }
  if (!context.mounted) return;
  final d = data;
  if (d == null) return;
  navigator.push(MaterialPageRoute(
    builder: (_) => AddTransactionScreen(
      initialType: 'expense',
      initialCategoryId: d.categoryId,
      initialAmount: d.total,
      initialDate: d.date,
      initialNote: d.note.isEmpty ? null : d.note,
    ),
  ));
}
