import 'dart:io';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// About ten years of daily use, in a real encrypted file.
void main() {
  test('ten years of entries open and save quickly', () {
    final folder = Directory.systemTemp.createTempSync('budgetmates-speed');
    addTearDown(() => folder.deleteSync(recursive: true));
    final first = records();
    final full = first.copy(
      plan: Plan(
        opening: 100000000,
        buffer: 0,
        nextPayday: first.plan.nextPayday,
        schedules: first.plan.schedules,
        journal: Journal([
          for (var i = 0; i < 10000; i++)
            Entry(
              id: 'e$i',
              day: today() + -((10000 - i) ~/ 3),
              title: 'Entry $i',
              lines: const [
                (account: 'cash', amount: -100),
                (account: 'expense', amount: 100),
              ],
            ),
        ]),
      ),
    );
    final file = File('${folder.path}/records.db');
    final f = RecordFile.open(file, 'a' * 64)..save(full);
    final clock = Stopwatch()..start();
    final read = f.read()!;
    final opened = clock.elapsedMilliseconds;
    clock.reset();
    f.save(read.copy(plan: read.plan.spend('new', today(), 'Lunch', 5000)));
    final saved = clock.elapsedMilliseconds;
    f.close();
    print('open $opened ms, save $saved ms');
    expect(opened, lessThan(500));
    expect(saved, lessThan(500));
  });
}
