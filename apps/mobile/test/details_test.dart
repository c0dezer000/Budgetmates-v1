import 'dart:async';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/format.dart';
import 'package:budgetmates_money/budgetmates_money.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'driver.dart';
import 'helpers.dart';

const more = 'Add category, note, date or photo';

void main() {
  testWidgets('a quick expense still takes two fields', (t) async {
    final store = MemoryRecords(records());
    await t.open(store);
    await t.go('Expense');
    expect(find.text('Category'), findsNothing);
    await t.fill('Name', 'Lunch');
    await t.fill('Amount', '350');
    await t.go('Save expense');
    final e = store.value!.plan.journal.entries.single;
    expect((e.category, e.note, e.day), (null, null, today()));
  });

  testWidgets('category, note, date and photo are saved', (t) async {
    final store = MemoryRecords(records());
    await t.open(store, phone: FakePhone()..picks = [dot]);
    await t.go('Expense');
    await t.fill('Name', 'Lunch');
    await t.fill('Amount', '350');
    await t.go(more);
    expect(find.text('Salary'), findsNothing);
    await t.go('Food');
    await t.fill('Note', 'With Ana');
    await t.go('Choose photos');
    expect(photos, findsOneWidget);
    await t.go(find.textContaining('Date · '));
    final picker = t.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    expect(picker.lastDate.day, today().dayOfMonth);
    final day = today() + -3;
    picker.onDateChanged(DateTime(day.year, day.month, day.dayOfMonth));
    await t.pumpAndSettle();
    await t.go('OK');
    expect(find.textContaining('Your cash goes down now'), findsOneWidget);
    await t.go('Save expense');
    final e = store.value!.plan.journal.entries.single;
    expect((e.category, e.note, e.day), (Category.food, 'With Ana', day));
    expect(store.pictures.values.single.$1, e.id);
    expect(find.text('₱2,450'), findsOneWidget);

    await t.activity();
    expect(find.textContaining('· Food'), findsOneWidget);
    await t.fill('Search activity', 'ana');
    expect(find.text('Lunch'), findsOneWidget);
    await t.go('Lunch');
    expect(find.textContaining('With Ana'), findsOneWidget);
    expect(photos, findsOneWidget);
  });

  testWidgets('photos of an entry that was not saved wait on Home', (t) async {
    final store = MemoryRecords(records());
    await t.open(store, phone: FakePhone()..picks = [dot]);
    await t.go('Income');
    await t.go(more);
    expect(find.text('Food'), findsNothing);
    await t.go('Choose photos');
    expect(store.pictures, hasLength(1));
    await t.go(find.byTooltip('Close'));
    expect(store.saves, 0);
    await t.quit();
    await t.open(store);
    await t.go('Unfinished entry');
    expect(photos, findsOneWidget);
    await t.go('Finish as expense');
    await t.fill('Name', 'Lunch');
    await t.fill('Amount', '350');
    expect(photos, findsOneWidget);
    await t.go('Save expense');
    expect(find.text('Unfinished entry'), findsNothing);
    final e = store.value!.plan.journal.entries.single;
    expect(store.pictures.values.single.$1, e.id);
    expect(find.text('₱2,450'), findsOneWidget);
  });

  testWidgets('unfinished photos are deleted only when asked', (t) async {
    final r = records();
    final store = MemoryRecords(
      r.copy(plan: r.plan.spend('l', today(), 'Lunch', 35000)),
    );
    store.pictures.addAll({'a': ('l', dot), 'b': ('gone', dot)});
    await t.open(store);
    expect(store.pictures.keys, ['a', 'b']);
    await t.go('Unfinished entry');
    await t.go('Delete photos');
    await t.go('Cancel');
    expect(store.pictures, hasLength(2));
    await t.go('Delete photos');
    await t.go('Delete');
    expect(store.pictures.keys, ['a']);
    expect(find.text('Unfinished entry'), findsNothing);
  });

  testWidgets('a photo taken as Android closed the app is kept', (t) async {
    final store = MemoryRecords(records());
    await t.open(store, phone: FakePhone()..lost = [dot]);
    expect(store.pictures, hasLength(1));
    await t.go(find.byTooltip('Hide amounts'));
    await t.go('Unfinished entry');
    expect(photos, findsNothing);
  });

  testWidgets('closing during a save keeps its photos', (t) async {
    final store = MemoryRecords(records());
    await t.open(store, phone: FakePhone()..picks = [dot]);
    await t.go('Expense');
    await t.fill('Name', 'Lunch');
    await t.fill('Amount', '350');
    await t.go(more);
    await t.go('Choose photos');
    store.gate = Completer();
    await t.tap(find.text('Save expense'));
    await t.pump();
    await t.go(find.byTooltip('Close'));
    store.gate!.complete();
    await t.pumpAndSettle();
    expect(store.value!.plan.journal.entries, hasLength(1));
    expect(store.pictures, hasLength(1));
  });

  testWidgets('a full phone can still save the entry', (t) async {
    final store = MemoryRecords(records())..full = true;
    await t.open(store, phone: FakePhone()..picks = [dot]);
    await t.go('Expense');
    await t.fill('Name', 'Lunch');
    await t.fill('Amount', '350');
    await t.go(more);
    await t.go('Choose photos');
    expect(find.textContaining('You can still save the entry'), findsOneWidget);
    await t.go('Save expense');
    expect(store.saves, 1);
  });

  testWidgets('a correction can change only the category', (t) async {
    final r = records();
    final store = MemoryRecords(
      r.copy(plan: r.plan.spend('l', today(), 'Lunch', 35000, note: 'Hi')),
    );
    await t.open(store);
    await t.activity();
    await t.go('Lunch');
    await t.go('Correct entry');
    await t.go('Food');
    expect(find.textContaining('Your cash stays the same'), findsOneWidget);
    await t.go('Save correction');
    final e = store.value!.plan.journal.correctionOf('l')!;
    expect((e.category, e.note, e.cash), (Category.food, 'Hi', -35000));
  });

  testWidgets('activity filters by category', (t) async {
    final r = records();
    Records add(Records r, String id, Category c) =>
        r.copy(plan: r.plan.spend(id, today(), id, 100, category: c));
    final store = MemoryRecords(
      add(add(r, 'Rice', Category.food), 'Jeep', Category.transport),
    );
    await t.open(store);
    await t.activity();
    await t.go(find.byTooltip('Filters'));
    expect(find.text('Health'), findsNothing);
    await t.go('Transport');
    expect(find.text('Rice'), findsNothing);
    expect(find.text('Jeep'), findsOneWidget);
    await t.go('Any category');
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets('the longer form fits every size', (t) async {
    await t.everySize(() => MemoryRecords(records()), () async {
      await t.go('Expense');
      await t.go(more);
    });
  });
}
