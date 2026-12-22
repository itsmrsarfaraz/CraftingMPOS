import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/features/products/services/product_image_storage_service.dart';

void main() {
  late Directory temporaryDirectory;
  late Directory productsDirectory;
  late ProductImageStorageService storageService;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'crafting_mpos_image_test_',
    );

    productsDirectory = Directory(
      '${temporaryDirectory.path}${Platform.pathSeparator}products',
    );

    await productsDirectory.create();

    storageService = ProductImageStorageService(
      documentsDirectoryProvider: () async => temporaryDirectory,
    );
  });

  tearDown(() async {
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('deletes an image inside the owned products directory', () async {
    final image = File(
      '${productsDirectory.path}${Platform.pathSeparator}product_test.jpg',
    );

    await image.writeAsBytes([1, 2, 3]);

    expect(await image.exists(), isTrue);

    await storageService.deleteOwnedImage(image.path);

    expect(await image.exists(), isFalse);
  });

  test('does not delete a file outside the products directory', () async {
    final externalFile = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}external.jpg',
    );

    await externalFile.writeAsBytes([1, 2, 3]);

    await storageService.deleteOwnedImage(externalFile.path);

    expect(await externalFile.exists(), isTrue);
  });

  test('does not delete a file reached through parent traversal', () async {
    final externalDirectory = Directory(
      '${temporaryDirectory.path}${Platform.pathSeparator}outside',
    );

    await externalDirectory.create();

    final externalFile = File(
      '${externalDirectory.path}${Platform.pathSeparator}important.jpg',
    );

    await externalFile.writeAsBytes([1, 2, 3]);

    final traversalPath =
        '${productsDirectory.path}${Platform.pathSeparator}'
        '..${Platform.pathSeparator}outside'
        '${Platform.pathSeparator}important.jpg';

    await storageService.deleteOwnedImage(traversalPath);

    expect(await externalFile.exists(), isTrue);
  });

  test('does nothing when image path is null or empty', () async {
    await storageService.deleteOwnedImage(null);
    await storageService.deleteOwnedImage('');
    await storageService.deleteOwnedImage('   ');

    expect(await productsDirectory.exists(), isTrue);
  });

  test('does nothing when the image does not exist', () async {
    final missingImage = File(
      '${productsDirectory.path}${Platform.pathSeparator}missing.jpg',
    );

    await storageService.deleteOwnedImage(missingImage.path);

    expect(await missingImage.exists(), isFalse);
  });
}
