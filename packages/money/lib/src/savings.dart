/// What is still missing from a savings target.
int fundingGap(int target, int saved) => target > saved ? target - saved : 0;

/// How many contributions reach the target. Null when nothing is being saved.
int? periodsNeeded(int gap, int each) {
  if (gap <= 0) return 0;
  return each <= 0 ? null : (gap + each - 1) ~/ each;
}

/// Contributions that add up exactly to [gap], with a smaller last one.
List<int> contributions(int gap, int periods) {
  if (gap < 0 || periods < 1) throw ArgumentError('Check the gap and periods');
  final each = (gap + periods - 1) ~/ periods;
  var rest = gap;
  return List.generate(periods, (_) {
    final now = rest < each ? rest : each;
    rest -= now;
    return now;
  });
}
