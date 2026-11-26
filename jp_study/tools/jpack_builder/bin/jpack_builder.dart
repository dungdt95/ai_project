import 'dart:io';

import 'package:jpack_builder/jpack_builder.dart';

Future<void> main(List<String> args) async {
  exitCode = await runCli(args);
}
