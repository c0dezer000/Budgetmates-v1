import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'driver.dart';
import 'helpers.dart';

/// The policy makes promises. These fail when the app stops keeping them.
void main() {
  testWidgets('the policy can be read in the app', (t) async {
    await t.everySize(() => MemoryRecords(records()), () async {
      await t.go(find.byTooltip('Plan settings'));
      await t.go('Help and privacy');
      await t.go('Privacy policy');
      await t.go('The short version');
      expect(find.textContaining('cannot use the internet'), findsOneWidget);
      await t.go('Contact');
    });
  });

  test('the released app cannot use the internet or cloud backup', () {
    final own = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(own.contains('android.permission.INTERNET'), isFalse);
    expect(own.contains('android.permission.CAMERA'), isFalse);
    expect(own, contains('android:allowBackup="false"'));
  });

  test('nothing in the app opens a connection', () {
    final risky = RegExp(r'\b(HttpClient|Socket|WebSocket)\b|package:http');
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        expect(risky.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    }
  });
}
