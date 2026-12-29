import 'dart:async';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/phone.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

extension on WidgetTester {
  Future<void> app(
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
  }

  Future<void> go(String label) async {
    await ensureVisible(find.text(label).last);
    await pumpAndSettle();
    await tap(find.text(label).last);
    await pumpAndSettle();
  }

  Future<void> options() async {
    await tap(find.byTooltip('Plan settings'));
    await pumpAndSettle();
    await go('Reminders and app lock');
  }

  void leave() {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      binding.handleAppLifecycleStateChanged(s);
    }
  }

  Future<void> comeBack() async {
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(s);
    }
    await pumpAndSettle();
  }
}

MemoryRecords saved({bool lock = false, Set<int> remind = const {}}) =>
    MemoryRecords(
      records().copy(
        prefs: Preferences(lock: lock, remind: remind),
      ),
    );
const isLocked = 'Budgetmates is locked';

void main() {
  group('reminders', () {
    testWidgets('are off until chosen, and ask the phone first', (t) async {
      final store = saved(), phone = FakePhone()..allowed = false;
      await t.app(store, phone);
      expect(phone.alerts, isEmpty);
      await t.options();
      await t.go('Remind me about bills');
      expect(store.value!.prefs.remind, {0, 1});
      expect(phone.alerts, isNotEmpty);
      final before = phone.alerts.length;
      await t.go('3 days before');
      expect(store.value!.prefs.remind, {0, 1, 3});
      expect(phone.alerts.length, greaterThan(before));
      await t.go('Remind me about bills');
      expect(store.value!.prefs.remind, isEmpty);
      expect(phone.alerts, isEmpty);
    });

    testWidgets('stay off when the phone says no', (t) async {
      final store = saved();
      final phone = FakePhone()
        ..allowed = false
        ..granted = false;
      await t.app(store, phone);
      await t.options();
      await t.go('Remind me about bills');
      expect(store.value!.prefs.remind, isEmpty);
      expect(find.textContaining('phone settings'), findsOneWidget);
    });

    testWidgets('say so when the phone blocks them later', (t) async {
      final phone = FakePhone()..allowed = false;
      await t.app(saved(remind: {0}), phone);
      await t.options();
      expect(find.textContaining('phone settings'), findsOneWidget);
    });

    testWidgets('follow payments and end with the plan', (t) async {
      final store = saved(remind: {0}), phone = FakePhone();
      await t.app(store, phone);
      expect(phone.alerts.length, 3);
      await t.go('Rent');
      await t.go('Record full payment today');
      expect(phone.alerts.length, 2);
      await t.go('Delete local plan');
      await t.go('Delete plan');
      expect(store.value, isNull);
      expect(phone.alerts, isEmpty);
    });

    testWidgets('that fail never lose a payment', (t) async {
      final store = saved(remind: {0}), phone = FakePhone();
      await t.app(store, phone);
      phone.broken = true;
      await t.go('Rent');
      await t.go('Record full payment today');
      expect(store.value!.plan.journal.entries.length, 1);
      expect(find.textContaining('Reminders could not be set'), findsOneWidget);
    });
  });

  group('app lock', () {
    testWidgets('shows nothing until the phone confirms', (t) async {
      final phone = FakePhone()
        ..answers = [Unlock.cancelled, Unlock.done]
        ..prompt = Completer();
      await t.app(saved(lock: true), phone);
      expect(phone.prompts, 1);
      expect(find.textContaining('₱', skipOffstage: false), findsNothing);
      phone.prompt!.complete();
      await t.pumpAndSettle();
      expect(find.text(isLocked), findsOneWidget);
      expect(find.textContaining('₱', skipOffstage: false), findsNothing);
      await t.go('Unlock');
      expect(find.text(isLocked), findsNothing);
      expect(find.text('₱2,800'), findsOneWidget);
      expect(phone.previewHidden, isTrue);
    });

    testWidgets('covers an open form and keeps what was typed', (t) async {
      final phone = FakePhone();
      await t.app(saved(lock: true), phone);
      await t.go('Expense');
      await t.enterText(find.widgetWithText(TextField, 'Name'), 'Lunch');
      phone.answers = [Unlock.cancelled, Unlock.done];
      t.leave();
      await t.comeBack();
      expect(find.text(isLocked), findsOneWidget);
      expect(find.text('Lunch'), findsNothing);
      await t.go('Unlock');
      expect(find.text('Lunch'), findsOneWidget);
    });

    testWidgets('the back button leaves instead of opening', (t) async {
      final calls = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          calls.add(c.method);
          return null;
        },
      );
      await t.app(saved(lock: true), FakePhone()..answers = [Unlock.cancelled]);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text(isLocked), findsOneWidget);
      expect(calls, contains('SystemNavigator.pop'));
    });

    testWidgets('does not ask again by itself after a cancel', (t) async {
      final phone = FakePhone()
        ..answers = [Unlock.cancelled]
        ..prompt = Completer();
      await t.app(saved(lock: true), phone);
      // The phone's own PIN screen sends the app to the back.
      t.leave();
      phone.prompt!.complete();
      await t.pump();
      await t.comeBack();
      expect(phone.prompts, 1);
      expect(find.text(isLocked), findsOneWidget);
    });

    testWidgets('turning it on and off needs the phone lock', (t) async {
      final store = saved(), phone = FakePhone();
      await t.app(store, phone);
      await t.options();
      phone.answers = [Unlock.noScreenLock];
      await t.go('Lock Budgetmates');
      expect(store.value!.prefs.lock, isFalse);
      expect(find.textContaining('Set a screen lock'), findsOneWidget);
      phone.answers = [Unlock.done];
      await t.go('Lock Budgetmates');
      expect(store.value!.prefs.lock, isTrue);
      phone.answers = [Unlock.cancelled];
      await t.go('Lock Budgetmates');
      expect(store.value!.prefs.lock, isTrue);
      phone.answers = [Unlock.done];
      await t.go('Lock Budgetmates');
      expect(store.value!.prefs.lock, isFalse);
      expect(phone.previewHidden, isFalse);
    });

    testWidgets('leaving while asked to turn it off still locks', (t) async {
      final phone = FakePhone();
      await t.app(saved(lock: true), phone);
      await t.options();
      phone
        ..answers = [Unlock.cancelled]
        ..prompt = Completer();
      await t.tap(find.text('Lock Budgetmates'));
      await t.pump();
      t.leave();
      phone.prompt!.complete();
      await t.pump();
      await t.comeBack();
      expect(find.text(isLocked), findsOneWidget);
    });

    testWidgets('without it, coming back asks nothing', (t) async {
      final phone = FakePhone();
      await t.app(saved(), phone);
      t.leave();
      await t.comeBack();
      expect(phone.prompts, 0);
      expect(find.text('₱2,800'), findsOneWidget);
    });
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final mode in Brightness.values) {
      testWidgets('both fit $width, ${mode.name}', (t) async {
        final phone = FakePhone();
        await t.app(
          saved(lock: true, remind: {0}),
          phone,
          width: width,
          text: 1.4,
          mode: mode,
        );
        await t.options();
        expect(t.takeException(), isNull);
        phone.answers = [Unlock.tooManyTries];
        t.leave();
        await t.comeBack();
        expect(find.text(isLocked), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
