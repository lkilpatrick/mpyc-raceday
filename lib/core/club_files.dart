import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart' show FileStorage;

import 'backend_providers.dart';

/// Uploads a file for the current club and returns its stored reference,
/// `bucket/<club_id>/<folder>/<timestamp>_<name>`. Save that reference in
/// the row; show it with `StoredImage` or `storedFileUrlProvider`.
Future<String> uploadClubFile(
  WidgetRef ref, {
  required String folder,
  required String name,
  required Uint8List bytes,
  String bucket = 'attachments',
  String? contentType,
}) async {
  final club = await ref.read(currentClubProvider.future);
  if (club == null) throw StateError('Not signed in to a club');
  return uploadClubFileWith(
    ref.read(fileStorageProvider),
    club.id,
    folder: folder,
    name: name,
    bytes: bytes,
    bucket: bucket,
    contentType: contentType,
  );
}

/// [uploadClubFile] for code that already has the storage and club id.
Future<String> uploadClubFileWith(
  FileStorage storage,
  String clubId, {
  required String folder,
  required String name,
  required Uint8List bytes,
  String bucket = 'attachments',
  String? contentType,
}) async {
  final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final path = '$clubId/$folder/${DateTime.now().millisecondsSinceEpoch}_$safe';
  await storage.upload(
    bucket,
    path,
    bytes,
    contentType: contentType ?? _guess(safe),
  );
  return '$bucket/$path';
}

String? _guess(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.heic')) return 'image/heic';
  if (n.endsWith('.pdf')) return 'application/pdf';
  return null;
}
