import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A tap that misses fails the test, so nothing passes on the wrong screen.
Future<void> testExecutable(FutureOr<void> Function() main) async {
  WidgetController.hitTestWarningShouldBeFatal = true;
  TestWidgetsFlutterBinding.ensureInitialized();
  final font =
      Directory(
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts',
      ).listSync().whereType<File>().firstWhere(
        (f) => f.path.toLowerCase().endsWith('roboto-regular.ttf'),
      );
  final bytes = ByteData.sublistView(font.readAsBytesSync());
  await (FontLoader('Phone')..addFont(Future.value(bytes))).load();
  await main();
}
