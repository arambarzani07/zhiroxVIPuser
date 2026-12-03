# VIP User credit cutover: review gates (not a deployment script)

## Saw what was live
The released User and `user-source` are configured for an older backend.
The approved VIP-FINAL project was reviewed read-only and did not pass
`credit_policy_metadata_gate.sql`: 8 missing objects out of 12 structural checks.
This does not authorize a phase change, production migration, new IPA, business
row export, or a switch of the app endpoint.

## One contract for approval and posting
- Use the target's authorized tenant identity helpers and same-tenant customer
  contract. Preserve existing role and RLS boundaries. Check grants before
  installing any public RPC. Do not weaken controls to accommodate a test.
- User already requests `get_customer_effective_balance` before projecting a new
  IQD amount. Historically the insert guard calculated total raw debt remaining
  instead. The balances may diverge when a general payment is allocated only in
  effective balance, when a source balance is authoritative, or when distinct
  currencies are represented. Approval and insert must use the same canonical
  amount and currency semantics. The write guard must compute the balance from
  the database, not trust a projection sent by a client. Do not use a zero or
  raw-sum fallback if the canonical balance is unavailable.
- Approval must still bind to the same tenant, customer, amount, projection,
  required approval count, and validity window. Preserve the row lock and consume
  it in the debt insert transaction. Rollback must restore availability if the
  insert itself fails. Verify retries and concurrent submission, not just a
  single click. Do not replace the server-side credit guard with UI checks.
- Keep receipt attachments and payments separate from this change. Verify that
  any failed debt write leaves no unintended receipt attachment; test payment
  retries, effective balances, IQD/USD, and independent tenant visibility
  separately before calling the app ready.

## Promotion order
1. Disposable PostgreSQL with reviewed definitions and synthetic records only.
2. Compare the target's catalog against the explicit forward-only dependency
   plan. Reconcile constraints, grants, function configuration, and needed
   references. No wholesale replay of the older migration.
3. Verify repeatable encrypted restore, representative API contract, and app
   behavior in an isolated authorized environment. Keep a rollback and
   transaction-reconciliation plan. Do not infer customer/auth migration has
   already happened.
4. Owner approves the exact target changes separately. Do not merge a branch that
   automatically builds an IPA and do not publish during this rehearsal.

## Separate review of the approval lifecycle
The legacy request and decision functions use invoker permissions. Inspect both
the requester's insertion gate and the reviewer's ability to complete the
authorized transaction under RLS. Do not grant broad table update access just
to make an approval complete. Any redesigned server-only action must check
actor, role, permission, tenant, reviewer eligibility, required review count,
and permissible state transition, with distinct reviewers where required, and
preserve an audit record and rollback behavior. Add fixture cases for rejection,
expiry, cross-tenant isolation, self-review denial, and duplicate votes.
