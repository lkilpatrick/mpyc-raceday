import 'dart:typed_data';

/// Object storage for photos and attachments (checklists, maintenance,
/// incidents). Paths are relative to a bucket and start with the club id.
abstract interface class FileStorage {
  Future<String> upload(
    String bucket,
    String path,
    Uint8List bytes, {
    String? contentType,
  });
  Future<Uri> signedUrl(
    String bucket,
    String path, {
    Duration expiresIn = const Duration(hours: 1),
  });
  Future<void> delete(String bucket, String path);
}
