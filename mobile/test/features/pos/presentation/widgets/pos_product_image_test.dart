import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/features/pos/presentation/widgets/pos_product_image.dart';

void main() {
  testWidgets('Uses the stored product image path', (tester) async {
    const imagePath = 'test_images/product.png';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: PosProductImage(imagePath: imagePath),
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));

    expect(image.image, isA<FileImage>());
    expect((image.image as FileImage).file.path, imagePath);
  });

  testWidgets('Displays fallback when image path is null', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: PosProductImage(imagePath: null),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('Displays fallback when image path is empty', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: PosProductImage(imagePath: '  '),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
