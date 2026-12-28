import 'package:material_ui/material_ui.dart';

const teal = Color(0xff006b60),
    ink = Color(0xff102c30),
    mint = Color(0xffcefae3);
const mist = Color(0xfff5f8f6), muted = Color(0xff536769);
const space = SizedBox(height: 16);
ThemeData theme(Brightness b) {
  final dark = b == Brightness.dark;
  final colors = ColorScheme.fromSeed(seedColor: teal, brightness: b).copyWith(
    primary: dark ? mint : teal,
    onPrimary: dark ? ink : Colors.white,
    surface: dark ? const Color(0xff143136) : Colors.white,
    onSurface: dark ? Colors.white : ink,
    onSurfaceVariant: dark ? const Color(0xffbdd2cd) : muted,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: dark ? const Color(0xff091e21) : mist,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
  );
}

Widget heading(String title, {double size = 22}) => Text(
  title,
  style: TextStyle(
    fontSize: size,
    letterSpacing: -.7,
    fontWeight: FontWeight.w800,
    height: 1.2,
  ),
);
Widget note(BuildContext context, String text) => Text(
  text,
  style: TextStyle(
    fontSize: 14,
    height: 1.42,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);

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
                  width: bottom ? 31 : 26,
                  height: 18,
                  decoration: BoxDecoration(
                    color: bottom ? teal : const Color(0xff48d6a8),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(5),
                      right: Radius.circular(16),
                    ),
                  ),
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(left: 7),
                    width: 10,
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
      Flexible(child: heading('Budgetmates', size: 20)),
    ],
  );
}

class Horizon extends StatelessWidget {
  final Widget? child;
  const Horizon({this.child, super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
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
                  colors: [Color(0xdb003a3b), Color(0x00003a3b)],
                  stops: [.31, .9],
                ),
              ),
            ),
          ),
        child ?? const AspectRatio(aspectRatio: 1.34),
      ],
    ),
  );
}

Widget panel(BuildContext c, List<Widget> children) => Material(
  color: Theme.of(c).colorScheme.surface,
  borderRadius: BorderRadius.circular(21),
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
      mint,
      Color(0xffffe4d4),
      Color(0xffede7ff),
      Color(0xffffefc9),
    ][color],
    borderRadius: BorderRadius.circular(16),
  ),
  child: Icon(
    icon,
    color: const [
      teal,
      Color(0xff9a451d),
      Color(0xff6345a5),
      Color(0xff85560d),
    ][color],
  ),
);
Widget line(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    children: [
      Expanded(child: Text(label)),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    ],
  ),
);
