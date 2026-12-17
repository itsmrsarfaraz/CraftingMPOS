enum CheckoutPaymentMethod {
  cash,
  card,
  bank,
  other;

  String get databaseValue => name;
}

/// One product variant in the checkout cart.
///
/// Prices and product details are deliberately not accepted here.
/// Checkout must retrieve authoritative values from the database.
class CheckoutLineRequest {
  const CheckoutLineRequest({
    required this.variantId,
    required this.quantityMilliunits,
    this.discountPaisa = 0,
  });

  final String variantId;
  final int quantityMilliunits;
  final int discountPaisa;
}

/// One payment tender. Multiple tenders support split payments.
class CheckoutPaymentRequest {
  const CheckoutPaymentRequest({
    required this.method,
    required this.amountPaisa,
    this.referenceNumber,
  });

  final CheckoutPaymentMethod method;
  final int amountPaisa;
  final String? referenceNumber;
}

/// Complete request for one checkout operation.
class CheckoutRequest {
  const CheckoutRequest({
    required this.businessId,
    required this.branchId,
    required this.cashierUserId,
    required this.lines,
    required this.payments,
    this.discountPaisa = 0,
    this.taxPaisa = 0,
  });

  final String businessId;
  final String branchId;
  final String cashierUserId;

  final List<CheckoutLineRequest> lines;
  final List<CheckoutPaymentRequest> payments;

  /// Sale-level discount, in paisa.
  final int discountPaisa;

  /// Sale-level tax, in paisa.
  final int taxPaisa;
}

/// Result returned after a successfully committed checkout.
class CheckoutResult {
  const CheckoutResult({
    required this.saleId,
    required this.receiptNumber,
    required this.subtotalPaisa,
    required this.discountPaisa,
    required this.taxPaisa,
    required this.grandTotalPaisa,
    required this.amountPaidPaisa,
    required this.changePaisa,
    required this.itemCount,
  });

  final String saleId;
  final String receiptNumber;

  final int subtotalPaisa;
  final int discountPaisa;
  final int taxPaisa;
  final int grandTotalPaisa;
  final int amountPaidPaisa;
  final int changePaisa;

  final int itemCount;
}
