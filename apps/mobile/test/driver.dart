import 'dart:convert';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// One white dot, in place of a photo.
final dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

Finder get photos => find.bySemanticsLabel(RegExp(r'^Receipt photo \d'));

/// Uses the app as a person would.
extension Driver on WidgetTester {
  Future<void> open(
    RecordStore store, {
    FakePhone? phone,
    double width = 390,
    double text = 1,
    Brightness mode = Brightness.light,
  }) async {
    view.physicalSize = Size(width, 2400);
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
        home: Payday(store: store, phone: phone ?? FakePhone()),
      ),
    );
    await pumpAndSettle();
  }

  /// Closes the app, so the next [open] starts it again.
  Future<void> quit() => pumpWidget(const SizedBox());

  /// Taps a text, an icon or anything found, and waits.
  Future<void> go(Object what) async {
    final found = switch (what) {
      final String s => find.text(s),
      final IconData i => find.byIcon(i),
      _ => what as Finder,
    };
    // Long lists only build what is near the screen, so scroll like a person.
    for (var i = 0; i < 20 && found.evaluate().isEmpty; i++) {
      await drag(
        find.byType(Scrollable).hitTestable().last,
        const Offset(0, -400),
      );
      await pumpAndSettle();
    }
    await ensureVisible(found.last);
    await pumpAndSettle();
    await tap(found.last);
    await pumpAndSettle();
  }

  Future<void> fill(String label, String text) async {
    await enterText(find.widgetWithText(TextField, label), text);
    await pumpAndSettle();
  }

  Future<void> planner() => go(Icons.calendar_month_outlined);
  Future<void> activity() => go(Icons.swap_horiz);
  Future<void> home() => go(Icons.home_outlined);

  /// Draws something at each width, in light and dark, with large text.
  /// Checks what is on screen: labels for screen readers, buttons that are
  /// large enough, and text that stands out.
  Future<void> accessible(String why) async {
    final reader = ensureSemantics();
    await pumpAndSettle();
    for (final rule in [
      labeledTapTargetGuideline,
      androidTapTargetGuideline,
      textContrastGuideline,
    ]) {
      final result = await rule.evaluate(this);
      expect(result.passed, isTrue, reason: '$why: ${result.reason}');
    }
    reader.dispose();
  }

  Future<void> everySize(
    RecordStore Function() store,
    Future<void> Function() steps,
  ) async {
    for (final mode in Brightness.values) {
      for (final width in [320.0, 390.0, 430.0]) {
        await open(store(), width: width, text: 1.6, mode: mode);
        await steps();
        expect(takeException(), isNull, reason: '$mode $width');
        await accessible('$mode $width');
        await quit();
      }
    }
  }
}
