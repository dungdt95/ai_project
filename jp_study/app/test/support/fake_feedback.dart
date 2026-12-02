import 'package:jpstudy/data/feedback/feedback_service.dart';

/// Bản giả của FeedbackService: ghi lại các lần gọi theo thứ tự.
class FakeFeedbackService implements FeedbackService {
  final calls = <String>[];

  int count(String name) => calls.where((c) => c == name).length;

  @override
  void correct() => calls.add('correct');

  @override
  void wrong() => calls.add('wrong');

  @override
  void sessionDone() => calls.add('sessionDone');

  @override
  void comboMilestone(int n) => calls.add('combo:$n');

  @override
  Future<void> dispose() async {}
}
