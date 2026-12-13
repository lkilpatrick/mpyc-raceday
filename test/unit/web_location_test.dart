import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/main_web.dart' show initialWebLocation;

void main() {
  String location(String path) =>
      initialWebLocation(Uri.parse('https://club.example/$path'));

  test('keeps admin routes and replay names across the access gate', () {
    expect(location('#/reports'), '/reports');
    expect(
      location('#/race-replay/42?name=Winter%20Race'),
      '/race-replay/42?name=Winter%20Race',
    );
  });

  test(
    'does not pass credentials, reset links or external URLs to GoRouter',
    () {
      for (final path in [
        '',
        '#/',
        '#access_token=sample',
        '#//example.com',
        '#https://example.com',
        '?reset=1#/reports',
        '?recovery=1#/members',
      ]) {
        expect(location(path), '/dashboard', reason: path);
      }
    },
  );
}
