import 'dart:io';

import 'package:budgetmates/main.dart';
import 'package:budgetmates/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

void main() {
  Future<void> settings(WidgetTester t) =>
      t.go(find.byTooltip('Plan settings'));

  testWidgets('the checklist resumes, and ends when everything is done', (
    t,
  ) async {
    final r = records(bills: []);
    final store = MemoryRecords(r);
    await t.open(store);
    expect(find.text('0 of 6 done'), findsOneWidget);
    await t.go('Finish your plan');
    expect(find.text('₱14,000'), findsWidgets);
    await t.go('Bills');
    await t.fill('Name', 'Rent');
    await t.fill('Amount', '6000');
    await t.go(find.textContaining('Due · Choose date'));
    await t.go('OK');
    await t.go('Save bill');
    expect(find.bySemanticsLabel(RegExp('^Done')), findsOneWidget);
    await t.go(find.byTooltip('Close'));
    expect(find.text('1 of 6 done'), findsOneWidget);
    await t.quit();
    await t.open(store);
    expect(find.text('1 of 6 done'), findsOneWidget);
  });

  testWidgets('a hidden checklist stays in settings', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await t.go('Finish your plan');
    await t.go('Hide from Home');
    expect(find.text('Finish your plan'), findsNothing);
    await settings(t);
    await t.go('Setup checklist');
    expect(find.text('Your plan so far'), findsOneWidget);
    expect(find.text('Hide from Home'), findsNothing);
  });

  testWidgets('a missing payday is named, not shown as zero', (t) async {
    final r = records();
    await t.open(
      MemoryRecords(
        r.copy(
          plan: r.plan.withSettings(buffer: r.plan.buffer!, nextPayday: null),
        ),
      ),
    );
    await t.go('Finish your plan');
    expect(find.textContaining('Still missing: next payday'), findsOneWidget);
    expect(find.text('₱0'), findsNothing);
  });

  testWidgets('the look changes at once and is remembered', (t) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = MemoryRecords(records());
    Brightness shown() =>
        Theme.of(t.element(find.text('Budgetmates').first)).brightness;
    await t.pumpWidget(Budgetmates(store: store, phone: FakePhone()));
    await t.pumpAndSettle();
    expect(shown(), Brightness.light);
    await settings(t);
    await t.go('Appearance');
    await t.go('Dark');
    expect(shown(), Brightness.dark);
    await t.quit();
    await t.pumpWidget(Budgetmates(store: store, phone: FakePhone()));
    await t.pumpAndSettle();
    expect(shown(), Brightness.dark);
  });

  testWidgets('a change shows before and after, and hides with amounts', (
    t,
  ) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await settings(t);
    await t.fill('Buffer to keep untouched', '2000');
    await t.go('Save changes');
    await settings(t);
    await t.go('History of changes');
    expect(find.text('Buffer: ₱1,000 to ₱2,000'), findsOneWidget);
    await t.quit();
    await t.pumpWidget(
      MaterialApp(home: Material(child: EditsSheet(store, (_) => '••••'))),
    );
    await t.pumpAndSettle();
    expect(find.text('Buffer: •••• to ••••'), findsOneWidget);
    expect(find.textContaining('₱'), findsNothing);
  });

  testWidgets('settings screens fit every size', (t) async {
    final r = records();
    await t.everySize(
      () => MemoryRecords(r)..save(r.copy(name: 'Someone')),
      () async {
        await t.go('Finish your plan');
        await t.go(find.byTooltip('Close'));
        await settings(t);
        await t.go('Appearance');
        await t.go(find.byTooltip('Close'));
        await t.go('Help and privacy');
        await t.go(find.byTooltip('Close'));
        await t.go('History of changes');
      },
    );
  });

  test('help shows the real version', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('version: $appVersion+'),
    );
  });
}
