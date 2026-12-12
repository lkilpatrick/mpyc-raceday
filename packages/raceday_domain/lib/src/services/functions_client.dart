/// Calls server-side functions (Edge Functions; Cloud Functions before).
abstract interface class FunctionsClient {
  Future<Map<String, Object?>> call(
    String name, [
    Map<String, Object?> body = const {},
  ]);
}
