import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/shared/utils/sail_badge.dart';

void main() {
  test('sail badges show the number, not a dash', () {
    expect(sailBadge('DEMO-22'), '22');
    expect(sailBadge('DEMO-747'), '747');
    expect(sailBadge('USA 12345'), '345');
    expect(sailBadge('101'), '101');
    expect(sailBadge(''), '');
  });
}
