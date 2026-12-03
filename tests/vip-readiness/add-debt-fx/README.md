# New debt FX cutover gate (synthetic only)

Source: detached USER PR #71 head `7992290a48172d0a929a380882ea9e794234c588`. This is a tree/source verification, not a claim about the currently installed IPA or hosted schema.

- New debt is a direct monetary entry; the screen takes IQD or USD, computes discount and quote, uses the IQD result for projected balance/approval and writes amount and remaining tagged `IQD`. USD is optional receipt metadata (`amount_usd`, `dollar_rate`). The create service independently verifies policy with the same passed amount before creation.
- The baseline form only rejects empty USD rate text. Nonempty invalid rate, zero, negative or NaN can fall back to the unchanged nominal USD amount in the IQD total; the baseline fixture repeats the fallback expression and uses synthetic money. Empty also falls back in arithmetic but is blocked by the normal form. Positive infinity instead propagates into arithmetic; it is not nominal fallback.
- Proposed patch validates and normalizes new screen entries before policy, receipt upload, or write. It preserves existing IQD discount rounding and retains USD metadata only for USD. Do not interpret this as server-side validation of all possible writers or historical edit support. No old row was changed.
- Latest source balance definition `20261001210404_fix_effective_balance_general_payments_fallback.sql`: when official IQD totals are present it uses that minus unmirrored general payments; otherwise it uses the sum of positive, undeleted non-USD remaining minus all general payments, with a floor of zero. The disposable rehearsal loads that exact function and stubs helpers using synthetic values. Explicit historic USD remains a distinct ledger lane rather than being converted into policy IQD. A wrongly IQD-tagged amount does enter the local policy balance.
- Independent cutover still needs proof of equivalent local ledgers/general payments, official balance reconciliation and historical USD FX provenance. Check server-side enforcement for all other writers, historical edit behavior, runtime RPC response and real UI flow. The client balance parser also coerces malformed values to zero; its remediation is out of this patch's scope. No rate bounds beyond finite positive were inferred without a policy. No migration, live status, audit of past debts or data reconciliation is claimed.

Run from an isolated checkout:

```sh
dart tests/vip-readiness/add-debt-fx/rehearse_new_debt_amount.dart
VIP_TEST_POSTGRES_BIN=/absolute/path/to/bin VIP_TEST_PG_MODULE=/absolute/path/to/pg \
  node tests/vip-readiness/add-debt-fx/rehearse_effective_balance.mjs
```

Verified: 24 pure Dart assertions and 4 PostgreSQL 17.12 assertions; screen/helper analysis completed without warnings or errors (pre-existing SDK deprecation info for the Flutter material import). No hosted access or writes, deploy, release, merge, or IPA build.
