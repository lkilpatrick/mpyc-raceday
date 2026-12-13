import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/clock.dart';

void main() {
  test(
    'refreshAtMidnight rebuilds the provider when the date changes',
    () async {
      var builds = 0;
      // 50 ms before midnight on the first build, mid-afternoon after that.
      final provider = Provider<int>((ref) {
        final now = builds == 0
            ? DateTime(2026, 12, 13).subtract(const Duration(milliseconds: 50))
            : DateTime(2026, 12, 13, 15);
        refreshAtMidnight(ref, now: () => now);
        return ++builds;
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final sub = container.listen(provider, (_, _) {}, fireImmediately: true);
      expect(sub.read(), 1);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(sub.read(), 2);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(sub.read(), 2);
    },
  );
}
