import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/constants.dart';

/// Xem bản thảo hợp đồng / biên bản bàn giao (tạo từ mẫu cố định, không AI).
/// Có thể sửa trực tiếp rồi Copy/Chia sẻ.
class ContractDraftScreen extends StatefulWidget {
  final String leaseText;
  final String handoverText;
  const ContractDraftScreen(
      {super.key, required this.leaseText, required this.handoverText});

  @override
  State<ContractDraftScreen> createState() => _ContractDraftScreenState();
}

class _ContractDraftScreenState extends State<ContractDraftScreen> {
  late final TextEditingController _lease =
      TextEditingController(text: widget.leaseText);
  late final TextEditingController _handover =
      TextEditingController(text: widget.handoverText);

  @override
  void dispose() {
    _lease.dispose();
    _handover.dispose();
    super.dispose();
  }

  Widget _tab(TextEditingController c) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: c,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: c.text));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã copy nội dung')));
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Share.share(c.text),
                  icon: const Icon(Icons.share),
                  label: const Text('Chia sẻ'),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(
              'Bản thảo tham khảo, chưa có giá trị pháp lý cho đến khi hai bên '
              'kiểm tra, chỉnh sửa và ký.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bản thảo hợp đồng'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Hợp đồng thuê'),
            Tab(text: 'Biên bản bàn giao'),
          ]),
        ),
        body: TabBarView(children: [_tab(_lease), _tab(_handover)]),
      ),
    );
  }
}
