import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/models/borrower.dart';
import '../../../data/repositories/borrower_repository.dart';

final _borrowerRepo = BorrowerRepository();
final borrowersListProvider = FutureProvider<List<Borrower>>((ref) {
  ref.watch(dataVersionProvider);
  return _borrowerRepo.getAll();
});

class BorrowersScreen extends ConsumerWidget {
  const BorrowersScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, Borrower? existing) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _BorrowerDialog(existing: existing),
    );
    if (saved == true && context.mounted) bumpDataVersion(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Borrower b) async {
    final ok = await showConfirmDialog(context, title: 'Xóa người vay', content: 'Xóa "${b.name}"?');
    if (!ok) return;
    try {
      await _borrowerRepo.delete(b.id!);
    } catch (e) {
      // Khóa ngoại: người vay còn khoản vay.
      debugPrint('Xóa người vay lỗi: ${e.runtimeType}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Người này còn khoản vay, không thể xóa')));
      }
      return;
    }
    if (context.mounted) bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(borrowersListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Người vay')),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải người vay lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được danh sách người vay'));
        },
        data: (borrowers) => borrowers.isEmpty
            ? const Center(child: Text('Chưa có người vay nào'))
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 88),
                itemCount: borrowers.length,
                itemBuilder: (_, i) {
                  final b = borrowers[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.loanLight,
                      child: Text(b.name.isNotEmpty ? b.name[0].toUpperCase() : '?',
                          style: const TextStyle(color: AppColors.loan, fontWeight: FontWeight.bold)),
                    ),
                    title: Text(b.name),
                    subtitle: b.phone != null ? Text(b.phone!) : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(context, ref, b),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _delete(context, ref, b),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_borrowers',
        onPressed: () => _edit(context, ref, null),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _BorrowerDialog extends StatefulWidget {
  final Borrower? existing;
  const _BorrowerDialog({this.existing});

  @override
  State<_BorrowerDialog> createState() => _BorrowerDialogState();
}

class _BorrowerDialogState extends State<_BorrowerDialog> {
  late final _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
  late final _phoneCtrl = TextEditingController(text: widget.existing?.phone ?? '');
  late final _noteCtrl = TextEditingController(text: widget.existing?.note ?? '');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    final b = Borrower(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
    );
    if (widget.existing == null) {
      await _borrowerRepo.insert(b);
    } else {
      await _borrowerRepo.update(b);
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Thêm người vay' : 'Sửa người vay'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Tên *', border: OutlineInputBorder()), autofocus: true),
            const SizedBox(height: 12),
            TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Số điện thoại', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _noteCtrl, decoration: const InputDecoration(labelText: 'Ghi chú', border: OutlineInputBorder())),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(onPressed: _submit, child: const Text('Lưu')),
      ],
    );
  }
}
