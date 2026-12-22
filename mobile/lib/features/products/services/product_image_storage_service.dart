import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class ProductImageStorageService {
  ProductImageStorageService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<String?> pickAndStore({required ImageSource source}) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 90);

    if (picked == null) return null;

    final documentsDirectory = await getApplicationDocumentsDirectory();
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

    final documentsDirectory = await getApplicationDocumentsDirectory();
    final productsDirectory = Directory(
      '${documentsDirectory.path}${Platform.pathSeparator}products',
    );

    final ownedDirectoryPath = productsDirectory.absolute.path;
    final candidatePath = File(imagePath).absolute.path;
    final separator = Platform.pathSeparator;

    if (!candidatePath.startsWith('$ownedDirectoryPath$separator')) {
      return;
    }

    final file = File(candidatePath);

    if (await file.exists()) {
      await file.delete();
    }
  }

  String _safeExtension(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');

    if (dotIndex < 0) return '.jpg';

    final extension = fileName.substring(dotIndex).toLowerCase();

    const allowed = {'.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif'};

    return allowed.contains(extension) ? extension : '.jpg';
  }
}
