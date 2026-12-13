/// Up to three characters of a sail number for the round badge: "DEMO-22"
/// shows "22", not "-22".
String sailBadge(String sailNumber) {
  final parts = sailNumber.split(RegExp(r'[^A-Za-z0-9]+'))
    ..removeWhere((p) => p.isEmpty);
  final tail = parts.isEmpty ? sailNumber : parts.last;
  return tail.length > 3 ? tail.substring(tail.length - 3) : tail;
}
