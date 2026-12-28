import 'dart:convert';

import 'package:budgetmates/format.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// One white dot.
final dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

extension on WidgetTester {
  Future<void> activity(
    MemoryRecords store,
    FakePhone phone, {
    double width = 390,
    double text = 1,
    Brightness mode = Brightness.light,
  }) async {
    view.physicalSize = Size(width, 2000);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      MaterialApp(
        theme: theme(mode),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(text),
          ),
          child: child!,
        ),
        home: Payday(store: store, phone: phone),
      ),
    );
    await pumpAndSettle();
    await tap(find.byIcon(Icons.swap_horiz));
    await pumpAndSettle();
  }

  Future<void> go(String label) async {
    await ensureVisible(find.text(label).last);
    await pumpAndSettle();
    await tap(find.text(label).last);
    await pumpAndSettle();
  }
}

MemoryRecords lunch() {
  final r = records();
  return MemoryRecords(
    r.copy(plan: r.plan.spend('l', today(), 'Lunch', 35000)),
  );
}

Finder get photos => find.bySemanticsLabel(RegExp(r'^Receipt photo \d'));

void main() {
  testWidgets('photos are added to an entry without changing it', (t) async {
    final store = lunch(), phone = FakePhone()..picks = [dot, dot];
    final before = store.value;
    await t.activity(store, phone);
    await t.go('Lunch');
    expect(photos, findsNothing);
    store.cleared = false;
    await t.go('Choose photos');
    expect(photos, findsNWidgets(2));
    phone.picks = [dot];
    await t.go('Take photo');
    expect(photos, findsNWidgets(3));
    expect(phone.cameras, [false, true]);
    expect([for (final p in store.pictures.values) p.$1], ['l', 'l', 'l']);
    expect(store.saves, 0);
    expect(identical(store.value, before), isTrue);
    // The unprotected copy from the camera is gone.
    expect(store.cleared, isTrue);
  });

  testWidgets('a photo opens, and deleting it keeps the entry', (t) async {
    final store = lunch()
      ..pictures['a'] = ('l', dot)
      ..pictures['b'] = ('l', dot);
    await t.activity(store, FakePhone());
    await t.go('Lunch');
    await t.tap(photos.first);
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await t.tap(find.byTooltip('Delete photo'));
    await t.pumpAndSettle();
    await t.go('Cancel');
    expect(store.pictures.length, 2);
    await t.tap(find.byTooltip('Delete photo'));
    await t.pumpAndSettle();
    await t.go('Delete');
    expect(store.pictures.keys, ['b']);
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(photos, findsOneWidget);
    expect(store.value!.plan.journal['l'], isNotNull);
  });

  testWidgets('a full phone says so and keeps the entry', (t) async {
    final store = lunch()..full = true;
    await t.activity(store, FakePhone()..picks = [dot]);
    await t.go('Lunch');
    await t.go('Choose photos');
    expect(find.text('Your phone is full. The entry is kept.'), findsOneWidget);
    expect(photos, findsNothing);
    expect(store.value!.plan.journal['l'], isNotNull);
  });

  testWidgets('without a camera the gallery still works', (t) async {
    final store = lunch(), phone = FakePhone()..noCamera = true;
    await t.activity(store, phone);
    await t.go('Lunch');
    await t.go('Take photo');
    expect(find.textContaining('camera'), findsOneWidget);
    phone.picks = [dot];
    await t.go('Choose photos');
    expect(photos, findsOneWidget);
  });

  testWidgets('a corrected entry still shows its receipt', (t) async {
    final store = lunch()..pictures['a'] = ('l', dot);
    final r = store.value!;
    store.value = r.copy(
      plan: r.plan.amend('l', today(), title: 'Dinner', amount: 5),
    );
    await t.activity(store, FakePhone());
    await t.go('Dinner');
    expect(photos, findsOneWidget);
  });

  testWidgets('receipts stay out of sight while amounts are hidden', (t) async {
    final store = lunch()..pictures['a'] = ('l', dot);
    await t.activity(store, FakePhone());
    await t.tap(find.byIcon(Icons.home_outlined));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Hide amounts'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.swap_horiz));
    await t.pumpAndSettle();
    await t.go('Lunch');
    expect(photos, findsNothing);
    expect(find.text('Choose photos'), findsNothing);
    expect(find.textContaining('Show amounts'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('receipts fit $width, ${mode.name}', (t) async {
        final store = lunch();
        for (var i = 0; i < 7; i++) {
          store.pictures['$i'] = ('l', dot);
        }
        await t.activity(
          store,
          FakePhone(),
          width: width,
          text: 1.4,
          mode: mode,
        );
        await t.go('Lunch');
        expect(photos, findsNWidgets(7));
        expect(t.takeException(), isNull);
        await t.tap(photos.first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  }
}
