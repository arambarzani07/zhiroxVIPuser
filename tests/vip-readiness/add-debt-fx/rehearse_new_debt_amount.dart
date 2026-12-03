// ignore_for_file: avoid_relative_lib_imports, avoid_print

import '../../../lib/services/new_debt_amount.dart';

int count = 0;

void expects(bool yes, String label) {
  if (!yes) throw StateError(label);
  print('PASS ${++count} $label');
}

NewDebtAmount quote(
  String currency,
  String rate,
  double amount, [
  double discount = 0,
]) => calculateNewDebtAmount(
  amount: amount,
  currency: currency,
  rateText: rate,
  discount: discount,
);

double originalScreenFormula(double usd, String rateText) {
  final dollarRate = double.tryParse(rateText.trim()) ?? 0;
  return dollarRate > 0 ? usd * dollarRate : usd;
}

bool rejects(FixtureCase fn, NewDebtAmountError error) {
  try {
    fn();
    return false;
  } on NewDebtAmountError catch (actual) {
    return actual == error;
  }
}

typedef FixtureCase = Object? Function();

void main() {
  for (final text in ['', ' ', 'garbage', '0', '-1500', 'NaN']) {
    expects(
      originalScreenFormula(12.5, text) == 12.5,
      'baseline treats nominal USD as IQD for FX=${text.isEmpty ? "<empty>" : text}',
    );
  }
  for (final text in [
    '',
    ' ',
    'garbage',
    '0',
    '-1500',
    'NaN',
    'Infinity',
    '1e999',
  ]) {
    expects(
      rejects(() => quote('USD', text, 12.5), NewDebtAmountError.invalidFx),
      'candidate rejects invalid USD FX=${text.isEmpty ? "<empty>" : text}',
    );
  }
  final usd = quote('USD', ' 1500.25 ', 12.5, 10);
  expects(
    usd.subtotalIqd == 18753.125 &&
        usd.totalIqd == 16877.815 &&
        usd.totalUsd == 11.25 &&
        usd.dollarRate == 1500.25,
    'USD conversion, discount rounding and receipt metadata',
  );
  final iqd = quote('IQD', 'Infinity', 25000, 10);
  expects(
    iqd.totalIqd == 22500 && iqd.dollarRate == 0 && iqd.totalUsd == 0,
    'IQD needs no FX and stale FX is not carried',
  );
  for (final amount in [double.nan, double.infinity, -1.0, 0.0]) {
    expects(
      rejects(() => quote('IQD', '', amount), NewDebtAmountError.invalidAmount),
      'candidate rejects nonpositive or nonfinite amount=$amount',
    );
  }
  expects(
    rejects(() => quote('USD', '1e308', 120), NewDebtAmountError.invalidAmount),
    'invalid conversion overflow',
  );
  expects(
    rejects(() => quote('IQD', '', 120, 100), NewDebtAmountError.invalidAmount),
    'full discount cannot create zero debt',
  );
  expects(
    rejects(() => quote('EUR', '1500', 120), NewDebtAmountError.invalidAmount),
    'unsupported currency rejected',
  );
  expects(
    rejects(
      () => quote('IQD', '', 120, double.nan),
      NewDebtAmountError.invalidAmount,
    ),
    'nonfinite discount rejected',
  );
  print('AMOUNT CHECKS PASSED: $count');
}
