import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:crafting_mpos/core/database/app_database.dart';
import 'package:crafting_mpos/features/pos/models/checkout_models.dart';
import 'package:crafting_mpos/features/pos/services/checkout_service.dart';

void main() {
  late AppDatabase database;
  late CheckoutService service;

  const businessId = 'business-001';
  const branchId = 'branch-001';
  const userId = 'user-001';
  const productId = 'product-001';
  const variantId = 'variant-001';

  final now = DateTime.utc(2026, 12, 17);

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    service = CheckoutService(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> createFixture({
    bool trackStock = true,
    int initialStock = 5000,
    bool assignCashier = true,
  }) async {
    await database.createBusinessSettings(
      BusinessSettingsCompanion.insert(
        id: businessId,
        businessName: 'Test Business',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await database.createUser(
      UsersCompanion.insert(
        id: userId,
        businessId: businessId,
        username: 'cashier',
        displayName: 'Test Cashier',
        passwordHash: 'test-password-hash',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await database.createBranch(
      BranchesCompanion.insert(
        id: branchId,
        businessId: businessId,
        name: 'Main Branch',
        code: 'MAIN',
        createdAt: now,
        updatedAt: now,
      ),
    );

    if (assignCashier) {
      await database
          .into(database.userBranches)
          .insert(
            UserBranchesCompanion.insert(
              userId: userId,
              branchId: branchId,
              createdAt: now,
            ),
          );
    }

    await database
        .into(database.products)
        .insert(
          ProductsCompanion.insert(
            id: productId,
            businessId: businessId,
            name: 'Test Product',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await database
        .into(database.productVariants)
        .insert(
          ProductVariantsCompanion.insert(
            id: variantId,
            businessId: businessId,
            productId: productId,
            name: 'Default',
            sku: const Value('TEST-SKU'),
            costPrice: 10000,
            sellingPrice: 15000,
            trackStock: Value(trackStock),
            createdAt: now,
            updatedAt: now,
          ),
        );

    if (initialStock > 0) {
      await database
          .into(database.branchStocks)
          .insert(
            BranchStocksCompanion.insert(
              id: 'stock-001',
              businessId: businessId,
              branchId: branchId,
              variantId: variantId,
              quantityMilliunits: Value(initialStock),
              updatedAt: now,
            ),
          );
    }
  }

  CheckoutRequest request({
    int quantity = 2000,
    List<CheckoutPaymentRequest>? payments,
  }) {
    return CheckoutRequest(
      businessId: businessId,
      branchId: branchId,
      cashierUserId: userId,
      lines: [
        CheckoutLineRequest(variantId: variantId, quantityMilliunits: quantity),
      ],
      payments:
          payments ??
          const [
            CheckoutPaymentRequest(
              method: CheckoutPaymentMethod.cash,
              amountPaisa: 30000,
            ),
          ],
    );
  }

  Future<int> getStock() async {
    final stock =
        await (database.select(database.branchStocks)..where(
              (table) =>
                  table.businessId.equals(businessId) &
                  table.branchId.equals(branchId) &
                  table.variantId.equals(variantId),
            ))
            .getSingleOrNull();

    return stock?.quantityMilliunits ?? 0;
  }

  group('CheckoutService', () {
    test('Successful checkout saves sale and deducts stock', () async {
      await createFixture();

      final result = await service.checkout(request());

      expect(result.saleId, isNotEmpty);
      expect(result.receiptNumber, startsWith('RCP-'));
      expect(result.subtotalPaisa, 30000);
      expect(result.grandTotalPaisa, 30000);
      expect(result.amountPaidPaisa, 30000);
      expect(result.changePaisa, 0);
      expect(result.itemCount, 1);

      final sales = await database.select(database.sales).get();
      final items = await database.select(database.saleItems).get();
      final payments = await database.select(database.salePayments).get();
      final movements = await database.select(database.stockMovements).get();

      expect(sales, hasLength(1));
      expect(items, hasLength(1));
      expect(payments, hasLength(1));
      expect(movements, hasLength(1));

      expect(items.single.productName, 'Test Product');
      expect(items.single.variantName, 'Default');
      expect(items.single.sku, 'TEST-SKU');
      expect(items.single.unitPricePaisa, 15000);
      expect(items.single.quantityMilliunits, 2000);

      expect(movements.single.movementType, 'sale');
      expect(movements.single.quantityDeltaMilliunits, -2000);
      expect(movements.single.referenceId, result.saleId);

      expect(await getStock(), 3000);
    });

    test('Split payment calculates cash change correctly', () async {
      await createFixture();

      final result = await service.checkout(
        request(
          payments: const [
            CheckoutPaymentRequest(
              method: CheckoutPaymentMethod.cash,
              amountPaisa: 20000,
            ),
            CheckoutPaymentRequest(
              method: CheckoutPaymentMethod.card,
              amountPaisa: 15000,
              referenceNumber: 'CARD-REF-001',
            ),
          ],
        ),
      );

      expect(result.grandTotalPaisa, 30000);
      expect(result.amountPaidPaisa, 35000);
      expect(result.changePaisa, 5000);

      final payments = await database.select(database.salePayments).get();

      expect(payments, hasLength(2));
      expect(
        payments.fold<int>(0, (total, payment) => total + payment.amountPaisa),
        35000,
      );
    });

    test('Insufficient stock rolls back the complete checkout', () async {
      await createFixture(initialStock: 1000);

      await expectLater(
        service.checkout(request(quantity: 2000)),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.saleItems).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await database.select(database.stockMovements).get(), isEmpty);

      expect(await getStock(), 1000);
    });

    test('Cashier without branch assignment is rejected', () async {
      await createFixture(assignCashier: false);

      await expectLater(
        service.checkout(request()),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test(
      'Untracked product does not deduct stock or create movement',
      () async {
        await createFixture(trackStock: false, initialStock: 0);

        final result = await service.checkout(request());

        expect(result.grandTotalPaisa, 30000);
        expect(await getStock(), 0);

        expect(await database.select(database.stockMovements).get(), isEmpty);
        expect(await database.select(database.sales).get(), hasLength(1));
      },
    );

    test(
      'Calculates line discount, sale discount, and tax correctly',
      () async {
        await createFixture();

        final result = await service.checkout(
          CheckoutRequest(
            businessId: businessId,
            branchId: branchId,
            cashierUserId: userId,
            lines: const [
              CheckoutLineRequest(
                variantId: variantId,
                quantityMilliunits: 2000,
                discountPaisa: 2000,
              ),
            ],
            discountPaisa: 3000,
            taxPaisa: 2500,
            payments: const [
              CheckoutPaymentRequest(
                method: CheckoutPaymentMethod.cash,
                amountPaisa: 27500,
              ),
            ],
          ),
        );

        // Gross: 30,000
        // Line discount: 2,000
        // Subtotal: 28,000
        // Sale discount: 3,000
        // Tax: 2,500
        // Grand total: 27,500
        expect(result.subtotalPaisa, 28000);
        expect(result.discountPaisa, 3000);
        expect(result.taxPaisa, 2500);
        expect(result.grandTotalPaisa, 27500);
        expect(result.changePaisa, 0);

        final item = (await database.select(database.saleItems).get()).single;
        expect(item.discountPaisa, 2000);
        expect(item.lineTotalPaisa, 28000);
      },
    );

    test('Rounds fractional-unit line gross half-up', () async {
      await createFixture();

      // 1 milliunit × 500 paisa = 0.5 paisa, rounded half-up to 1.
      await database
          .update(database.productVariants)
          .write(const ProductVariantsCompanion(sellingPrice: Value(500)));

      final result = await service.checkout(
        CheckoutRequest(
          businessId: businessId,
          branchId: branchId,
          cashierUserId: userId,
          lines: const [
            CheckoutLineRequest(variantId: variantId, quantityMilliunits: 1),
          ],
          payments: const [
            CheckoutPaymentRequest(
              method: CheckoutPaymentMethod.cash,
              amountPaisa: 1,
            ),
          ],
        ),
      );

      expect(result.subtotalPaisa, 1);
      expect(result.grandTotalPaisa, 1);
    });

    test('Rejects insufficient payment without saving a sale', () async {
      await createFixture();

      await expectLater(
        service.checkout(
          request(
            payments: const [
              CheckoutPaymentRequest(
                method: CheckoutPaymentMethod.cash,
                amountPaisa: 29999,
              ),
            ],
          ),
        ),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.saleItems).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test('Rejects change greater than cash tender', () async {
      await createFixture();

      await expectLater(
        service.checkout(
          request(
            payments: const [
              CheckoutPaymentRequest(
                method: CheckoutPaymentMethod.card,
                amountPaisa: 35000,
              ),
            ],
          ),
        ),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test('Allows a fully discounted zero-total sale without payment', () async {
      await createFixture();

      final result = await service.checkout(
        CheckoutRequest(
          businessId: businessId,
          branchId: branchId,
          cashierUserId: userId,
          lines: const [
            CheckoutLineRequest(variantId: variantId, quantityMilliunits: 2000),
          ],
          discountPaisa: 30000,
          payments: const [],
        ),
      );

      expect(result.subtotalPaisa, 30000);
      expect(result.discountPaisa, 30000);
      expect(result.grandTotalPaisa, 0);
      expect(result.amountPaidPaisa, 0);
      expect(result.changePaisa, 0);

      expect(await database.select(database.sales).get(), hasLength(1));
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 3000);
    });

    test('Rejects an inactive product', () async {
      await createFixture();

      await database
          .update(database.products)
          .write(const ProductsCompanion(isActive: Value(false)));

      await expectLater(
        service.checkout(request()),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.saleItems).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test('Rejects an inactive product variant', () async {
      await createFixture();

      await database
          .update(database.productVariants)
          .write(const ProductVariantsCompanion(isActive: Value(false)));

      await expectLater(
        service.checkout(request()),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.saleItems).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test('Rejects an inactive product', () async {
      await createFixture();

      await database
          .update(database.products)
          .write(const ProductsCompanion(isActive: Value(false)));

      await expectLater(
        service.checkout(request()),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.saleItems).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test('Rejects an inactive product variant', () async {
      await createFixture();

      await database
          .update(database.productVariants)
          .write(const ProductVariantsCompanion(isActive: Value(false)));

      await expectLater(
        service.checkout(request()),
        throwsA(isA<StateError>()),
      );

      expect(await database.select(database.sales).get(), isEmpty);
      expect(await database.select(database.saleItems).get(), isEmpty);
      expect(await database.select(database.salePayments).get(), isEmpty);
      expect(await getStock(), 5000);
    });

    test('Generates unique receipt numbers for consecutive sales', () async {
      await createFixture();

      final firstResult = await service.checkout(request());

      final secondResult = await service.checkout(
        request(
          payments: const [
            CheckoutPaymentRequest(
              method: CheckoutPaymentMethod.cash,
              amountPaisa: 30000,
            ),
          ],
        ),
      );

      expect(firstResult.receiptNumber, isNotEmpty);
      expect(secondResult.receiptNumber, isNotEmpty);
      expect(secondResult.receiptNumber, isNot(firstResult.receiptNumber));

      final sales = await database.select(database.sales).get();

      expect(sales, hasLength(2));
      expect(sales.map((sale) => sale.receiptNumber).toSet(), hasLength(2));

      expect(await getStock(), 1000);
    });
  });
}
