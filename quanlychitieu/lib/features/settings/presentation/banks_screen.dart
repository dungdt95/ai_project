import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/models/bank.dart';
import '../../../data/repositories/bank_repository.dart';

final _bankRepo = BankRepository();
final banksProvider = FutureProvider<List<Bank>>((ref) {
  ref.watch(dataVersionProvider);
  return _bankRepo.getAll();
});

class BanksScreen extends ConsumerWidget {
  const BanksScreen({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, Bank b) async {
    final ok = await showConfirmDialog(context, title: 'Xóa ngân hàng', content: 'Xóa ngân hàng "${b.name}"?');
    if (!ok) return;
    try {
      await _bankRepo.delete(b.id!);
    } catch (e) {
      // Khóa ngoại: ngân hàng đang có sổ tiết kiệm.
      debugPrint('Xóa ngân hàng lỗi: ${e.runtimeType}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Ngân hàng đang có sổ tiết kiệm, không thể xóa')));
      }
      return;
    }
    if (context.mounted) bumpDataVersion(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(banksProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ngân hàng')),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          debugPrint('Tải ngân hàng lỗi: ${e.runtimeType}');
          return const Center(child: Text('Không tải được danh sách ngân hàng'));
        },
        data: (banks) => ListView.builder(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: banks.length,
          itemBuilder: (_, i) {
            final b = banks[i];
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.depositLight,
                child: Text(b.code, style: const TextStyle(color: AppColors.deposit, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              title: Text(b.name),
              subtitle: Text(b.code),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: () => _delete(context, ref, b),
              ),
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_banks',
        onPressed: () async {
          final added = await showDialog<bool>(
            context: context,
            builder: (_) => const _AddBankDialog(),
          );
          if (added == true && context.mounted) bumpDataVersion(ref);
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _AddBankDialog extends StatefulWidget {
  const _AddBankDialog();

  @override
  State<_AddBankDialog> createState() => _AddBankDialogState();
}

class _AddBankDialogState extends State<_AddBankDialog> {
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_codeCtrl.text.trim().isEmpty || _nameCtrl.text.trim().isEmpty) return;
    try {
      await _bankRepo.insert(Bank(code: _codeCtrl.text.trim().toUpperCase(), name: _nameCtrl.text.trim()));
    } catch (e) {
      // Cột `code` là UNIQUE.
      debugPrint('Thêm ngân hàng lỗi: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Mã ngân hàng đã tồn tại')));
      }
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm ngân hàng'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _codeCtrl, decoration: const InputDecoration(labelText: 'Mã viết tắt (VD: VCB)', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Tên ngân hàng', border: OutlineInputBorder())),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(onPressed: _submit, child: const Text('Thêm')),
      ],
    );
  }
}
