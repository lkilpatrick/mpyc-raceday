import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_formatters.dart';

void main() {
  test('rotation CSV sorts names, quotes fields and keeps formulas inert', () {
    expect(
      rotationReportCsv({'Reed, "J"': 7, 'Álvarez': 3, '=1+1': 2}),
      'member,duties\r\n"\'=1+1",2\r\n"Reed, ""J""",7\r\n"Álvarez",3',
    );
    expect(rotationReportCsv({}), 'member,duties');
  });
}
