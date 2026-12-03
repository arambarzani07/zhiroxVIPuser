/// Financial values for a new debt. IQD is the ledger unit; USD and its
/// exchange rate are receipt metadata. Not a historical debt converter.
typedef NewDebtAmount = ({
  double subtotalIqd,
  double totalIqd,
  double totalUsd,
  double discountPercent,
  double dollarRate,
});

enum NewDebtAmountError implements Exception { invalidFx, invalidAmount }

NewDebtAmount calculateNewDebtAmount({
  required double amount,
  required String currency,
  required String rateText,
  required double discount,
}) {
  if (!amount.isFinite ||
      amount <= 0 ||
      !discount.isFinite ||
      (currency != 'IQD' && currency != 'USD')) {
    throw NewDebtAmountError.invalidAmount;
  }
  final isUsd = currency == 'USD';
  final rate = isUsd ? double.tryParse(rateText.trim()) : 0.0;
  if (rate == null || !rate.isFinite || (isUsd && rate <= 0)) {
    throw NewDebtAmountError.invalidFx;
  }
  final subtotal = isUsd ? amount * rate : amount;
  final percent = discount.clamp(0.0, 100.0).toDouble();
  // Preserve the existing receipt rule: discount in IQD to two decimals.
  final discountCents = (subtotal * percent / 100) * 100;
  if (!subtotal.isFinite || !discountCents.isFinite) {
    throw NewDebtAmountError.invalidAmount;
  }
  final total = subtotal - discountCents.roundToDouble() / 100;
  if (!total.isFinite || total <= 0) throw NewDebtAmountError.invalidAmount;
  return (
    subtotalIqd: subtotal,
    totalIqd: total,
    totalUsd: isUsd ? amount * (1 - percent / 100) : 0,
    discountPercent: percent,
    dollarRate: rate,
  );
}
