import 'dart:convert';

import 'package:budgetmates/data/records.dart';
import 'package:budgetmates/main.dart';
import 'package:budgetmates/style.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// One white dot, in place of a photo.
final dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

/// The field with this label inside it, or above it when it is too long.
Finder fieldOf(String label) => find.byElementPredicate((e) {
  if (e.widget is! TextField) return false;
  final labelled = e.findAncestorWidgetOfExactType<Labelled>();
  return (labelled?.label ?? (e.widget as TextField).decoration?.labelText) ==
      label;
});

Finder get photos => find.bySemanticsLabel(RegExp(r'^Receipt photo \d'));

/// Uses the app as a person would.
extension Driver on WidgetTester {
  Future<void> open(
    RecordStore store, {
    FakePhone? phone,
    double width = 390,
    double height = 3200,
    double text = 1,
    Brightness mode = Brightness.light,
  }) async {
    view.physicalSize = Size(width, height);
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
    await tap(await reach(found));
    await pumpAndSettle();
  }

  /// Scrolls to the last match on the open page or sheet, not the ones behind.
  Future<Finder> reach(Finder any) async {
    final over = find.byWidgetPredicate((w) => w is BottomSheet || w is Dialog);
    final found = over.evaluate().isEmpty
        ? any
        : find.descendant(of: over.last, matching: any);
    // Long lists only build what is near the screen, so scroll like a person:
    // down, then back up.
    for (var i = 0; i < 40 && found.evaluate().isEmpty; i++) {
      await drag(
        find.byType(Scrollable).hitTestable().last,
        Offset(0, i < 20 ? -400 : 400),
      );
      await pumpAndSettle();
    }
    await ensureVisible(found.last);
    await pumpAndSettle();
    labelsFit();
    return found.last;
  }

  Future<void> fill(String label, String text) async {
    await enterText(await reach(fieldOf(label)), text);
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
      // Text half hidden by an edge cannot be measured. It is measured in full
      // on the tall screens.
      if (view.physicalSize.height > 1000) textContrastGuideline,
    ]) {
      final result = await rule.evaluate(this);
      expect(result.passed, isTrue, reason: '$why: ${result.reason}');
    }
    labelsFit();
    reader.dispose();
  }

  /// No label or hint of a field ends in dots.
  void labelsFit() {
    for (final field in find.byType(InputDecorator).evaluate()) {
      final label = find.descendant(
        of: find.byElementPredicate((e) => e == field),
        matching: find.byType(RichText),
      );
      for (final e in label.evaluate()) {
        final text = e.renderObject! as RenderParagraph;
        if (text.overflow != TextOverflow.ellipsis) continue;
        // The font of the tests is much wider than the one of a phone.
        final real = TextPainter(
          text: TextSpan(
            text: text.text.toPlainText(),
            style: text.text.style?.copyWith(fontFamily: 'Phone'),
          ),
          textDirection: TextDirection.ltr,
          textScaler: text.textScaler,
          // Without a number of lines, it is shortened on the first.
          maxLines: text.maxLines ?? 1,
        )..layout(maxWidth: text.constraints.maxWidth);
        expect(
          real.didExceedMaxLines,
          isFalse,
          reason: '"${text.text.toPlainText()}" is cut off',
        );
        real.dispose();
      }
    }
  }

  Future<void> everySize(
    RecordStore Function() store,
    Future<void> Function() steps,
  ) async {
    for (final mode in Brightness.values) {
      // Tall, to see everything at once, and as short as a small phone.
      for (final (width, height) in [
        (320.0, 3200.0),
        (320.0, 640.0),
        (390.0, 3200.0),
        (430.0, 3200.0),
      ]) {
        final size = '$mode $width x $height';
        await open(
          store(),
          width: width,
          height: height,
          text: 1.6,
          mode: mode,
        );
        await steps();
        expect(takeException(), isNull, reason: size);
        await accessible(size);
        await quit();
      }
    }
  }
}
