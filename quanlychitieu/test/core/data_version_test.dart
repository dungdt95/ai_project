import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/providers/data_version_provider.dart';

final _bumper = Provider<void Function()>((ref) => () => bumpDataVersion(ref));

void main() {
  test('bumpDataVersion tăng version (nhận Ref) và làm provider phụ thuộc tính lại', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    var runs = 0;
    final dependent = FutureProvider<int>((ref) async {
      ref.watch(dataVersionProvider);
      return ++runs;
    });

    expect(await container.read(dependent.future), 1);
    expect(container.read(dataVersionProvider), 0);

    container.read(_bumper)();

    expect(container.read(dataVersionProvider), 1);
    expect(await container.read(dependent.future), 2);
  });

  test('đối số sai kiểu bị từ chối', () {
    expect(() => bumpDataVersion('x'), throwsArgumentError);
  });
}
