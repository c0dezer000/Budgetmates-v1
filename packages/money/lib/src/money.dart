/// Reads a typed peso amount as centavos. Null when it is not a valid amount.
int? parseCentavos(String text) {
  final m = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$').firstMatch(text.trim());
  if (m == null) return null;
  return int.parse(m[1]!) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}

/// Shows centavos as pesos, and hides .00.
String formatPesos(int centavos) {
  final n = centavos.abs(), rest = n % 100;
  final whole = '${n ~/ 100}'.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final cents = rest == 0 ? '' : '.${'$rest'.padLeft(2, '0')}';
  return '${centavos < 0 ? '−' : ''}₱$whole$cents';
}
