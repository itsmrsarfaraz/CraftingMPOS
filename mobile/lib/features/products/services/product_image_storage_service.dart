import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class ProductImageStorageService {
  ProductImageStorageService({
    ImagePicker? picker,
    Future<Directory> Function()? documentsDirectoryProvider,
  }) : _picker = picker ?? ImagePicker(),
       _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final ImagePicker _picker;
  final Future<Directory> Function() _documentsDirectoryProvider;

  Future<String?> pickAndStore({required ImageSource source}) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 90);

    if (picked == null) return null;

    final documentsDirectory = await _documentsDirectoryProvider();

    final productsDirectory = Directory(
      '${documentsDirectory.path}${Platform.pathSeparator}products',
    );

    if (!await productsDirectory.exists()) {
      await productsDirectory.create(recursive: true);
    }

    final extension = _safeExtension(picked.name);
    final fileName =
        'product_${DateTime.now().microsecondsSinceEpoch}$extension';

    final destination = File(
      '${productsDirectory.path}${Platform.pathSeparator}$fileName',
    );

    await File(picked.path).copy(destination.path);

    return destination.path;
  }

  Future<void> deleteOwnedImage(String? imagePath) async {
    if (imagePath == null || imagePath.trim().isEmpty) return;

    try {
      final documentsDirectory = await _documentsDirectoryProvider();

      final productsDirectory = Directory(
        '${documentsDirectory.path}${Platform.pathSeparator}products',
      );

      if (!await documentsDirectory.exists() ||
          !await productsDirectory.exists()) {
        return;
      }

      final resolvedDocumentsPath = await documentsDirectory
          .resolveSymbolicLinks();

      final resolvedProductsPath = await productsDirectory
          .resolveSymbolicLinks();

      // The products directory itself must remain inside app documents.
      if (!_isWithin(resolvedDocumentsPath, resolvedProductsPath)) {
        return;
      }

      final candidate = File(imagePath);

      if (!await candidate.exists()) return;

      // Resolve the candidate to detect symbolic links pointing outside
      // the owned product-image directory.
      final resolvedCandidatePath = await candidate.resolveSymbolicLinks();

      if (!_isWithin(resolvedProductsPath, resolvedCandidatePath)) {
        return;
      }

      // Delete the original path, not the resolved target. This ensures
      // that an allowed symbolic link is removed rather than its target.
      await candidate.delete();
    } on FileSystemException {
      // Cleanup is best-effort. A filesystem failure must not invalidate
      // a successful product database update.
      return;
    }
  }

  bool _isWithin(String parentPath, String candidatePath) {
    final separator = Platform.pathSeparator;

    var parent = Directory(parentPath).absolute.path;
    var candidate = File(candidatePath).absolute.path;

    if (Platform.isWindows) {
      parent = parent.toLowerCase();
      candidate = candidate.toLowerCase();
    }

    final normalizedParent = parent.endsWith(separator)
        ? parent.substring(0, parent.length - separator.length)
        : parent;

    return candidate.startsWith('$normalizedParent$separator');
  }

  String _safeExtension(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');

    if (dotIndex < 0) return '.jpg';

    final extension = fileName.substring(dotIndex).toLowerCase();

    const allowed = {'.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif'};

    return allowed.contains(extension) ? extension : '.jpg';
  }
}
