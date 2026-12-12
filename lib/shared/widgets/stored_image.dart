import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/race_day_providers.dart';

/// Shows an image from a stored reference: an http(s) URL (older rows) or
/// a private Supabase Storage `bucket/path`, fetched with a signed URL.
class StoredImage extends ConsumerWidget {
  const StoredImage(
    this.stored, {
    super.key,
    this.fit,
    this.width,
    this.height,
    this.errorBuilder,
  });

  final String stored;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(storedFileUrlProvider(stored));
    return url.when(
      data: (u) => u == null
          ? _error(context)
          : Image.network(
              u,
              fit: fit,
              width: width,
              height: height,
              errorBuilder: errorBuilder,
            ),
      loading: () => SizedBox(
        width: width,
        height: height,
        child: const Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, s) => _error(context, e, s),
    );
  }

  Widget _error(BuildContext context, [Object? e, StackTrace? s]) =>
      errorBuilder?.call(context, e ?? 'missing', s) ??
      SizedBox(
        width: width,
        height: height,
        child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
      );
}
