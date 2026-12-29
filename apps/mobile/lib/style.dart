import 'package:material_ui/material_ui.dart';

const teal = Color(0xff006b60),
    ink = Color(0xff102c30),
    mint = Color(0xffcdfae3);
const mist = Color(0xfff6f9f7), muted = Color(0xff516865);
const space = SizedBox(height: 16);
ThemeData theme(Brightness b) {
  final dark = b == Brightness.dark;
  final colors = ColorScheme.fromSeed(seedColor: teal, brightness: b).copyWith(
    primary: dark ? const Color(0xff74e4c4) : teal,
    onPrimary: dark ? ink : Colors.white,
    surface: dark ? const Color(0xff183537) : Colors.white,
    onSurface: dark ? const Color(0xffebfaf5) : ink,
    onSurfaceVariant: dark ? const Color(0xffbfd1cb) : muted,
    outlineVariant: dark ? const Color(0xff2c4c4b) : const Color(0xffe0eae6),
    error: dark ? const Color(0xffffafa5) : const Color(0xffaf3933),
  );
  const bold = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
  final button = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(17),
  );
  bool on(Set<WidgetState> s) => s.contains(WidgetState.selected);
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: dark ? const Color(0xff0d2426) : mist,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 55),
        shape: button,
        backgroundColor: teal,
        foregroundColor: Colors.white,
        textStyle: bold,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 55),
        shape: button,
        backgroundColor: colors.surface,
        side: BorderSide(color: colors.outlineVariant),
        textStyle: bold,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: const Color(0xffcef8e4),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: on(s) ? teal : colors.onSurfaceVariant),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: on(s) ? colors.primary : colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

Widget heading(String title, {double size = 22}) => Text(
  title,
  style: TextStyle(
    fontSize: size,
    letterSpacing: size * -.04,
    fontWeight: FontWeight.w800,
    height: 1.2,
  ),
);
Widget note(BuildContext context, String text, {double size = 14}) => Text(
  text,
  style: TextStyle(
    fontSize: size,
    height: 1.42,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);

/// A field whose label moves above it when it is too long to fit inside, such as
/// with large text on a small phone.
class Labelled extends StatelessWidget {
  final String label;

  /// The width its icons take.
  final double icons;

  /// Builds the field with the label inside it, or with none.
  final Widget Function(String? label) field;
  const Labelled(this.label, this.field, {this.icons = 0, super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = Theme.of(context).textTheme.bodyLarge!;
      final text = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      // The field has 16 of padding and a border on both sides.
      final fits = text.width <= box.maxWidth - 40 - icons;
      text.dispose();
      if (fits) return field(label);
      return MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            note(context, label),
            const SizedBox(height: 6),
            field(null),
          ],
        ),
      );
    },
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 32,
        height: 34,
        child: Stack(
          children: [
            for (final bottom in [false, true])
              Positioned(
                left: 0,
                top: bottom ? 15 : 1,
                child: Container(
                  width: bottom ? 31 : 27,
                  height: 18,
                  decoration: BoxDecoration(
                    color: bottom ? teal : const Color(0xff48d6a8),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(left: 6),
                    width: bottom ? 16 : 14,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(width: 9),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: heading('Budgetmates', size: 22),
        ),
      ),
    ],
  );
}

class Horizon extends StatelessWidget {
  final Widget? child;
  const Horizon({this.child, super.key});
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(27),
      boxShadow: [
        if (child != null)
          const BoxShadow(
            color: Color(0x1a064e42),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(27),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/horizon.png',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
            ),
          ),
          if (child != null)
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xe0003d3f),
                      Color(0x80003d3f),
                      Color(0x00003d3f),
                    ],
                    stops: [.12, .49, .77],
                  ),
                ),
              ),
            ),
          child ??
              SizedBox(
                width: double.infinity,
                height: (MediaQuery.sizeOf(context).height * .36).clamp(
                  195,
                  338,
                ),
              ),
        ],
      ),
    ),
  );
}

/// The title of a sheet, with the button that closes it.
Widget sheetTitle(BuildContext c, String title) => Row(
  children: [
    Expanded(child: Semantics(header: true, child: heading(title, size: 21))),
    const SizedBox(width: 10),
    circleButton(c, 'Close', Icons.close_rounded, () => Navigator.maybePop(c)),
  ],
);
Widget circleButton(
  BuildContext c,
  String label,
  IconData icon,
  VoidCallback onTap, {
  int count = 0,
}) => IconButton(
  tooltip: count == 0 ? label : '$label, $count new',
  onPressed: onTap,
  style: IconButton.styleFrom(
    backgroundColor: Theme.of(c).colorScheme.surface,
    foregroundColor: Theme.of(c).colorScheme.onSurface,
    fixedSize: const Size(44, 44),
  ),
  icon: Badge(
    isLabelVisible: count > 0,
    label: Text(count > 9 ? '9+' : '$count'),
    child: Icon(icon),
  ),
);

Widget panel(BuildContext c, List<Widget> children) => Material(
  color: Theme.of(c).colorScheme.surface,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(22),
    side: BorderSide(color: Theme.of(c).colorScheme.outlineVariant),
  ),
  clipBehavior: Clip.antiAlias,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  ),
);
Widget badge(IconData icon, {int color = 0}) => Container(
  padding: const EdgeInsets.all(11),
  decoration: BoxDecoration(
    color: const [
      Color(0xffd2f7e7),
      Color(0xffffe6d7),
      Color(0xffede7ff),
      Color(0xfffff0c8),
    ][color],
    borderRadius: BorderRadius.circular(16),
  ),
  child: Icon(
    icon,
    color: const [
      teal,
      Color(0xffa84622),
      Color(0xff6041a4),
      Color(0xff85560d),
    ][color],
  ),
);
Widget line(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(flex: 3, child: Text(label)),
      const SizedBox(width: 12),
      Flexible(
        flex: 2,
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    ],
  ),
);
