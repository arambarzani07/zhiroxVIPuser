# VIP User approval inbox: disposable rehearsal only

Do not apply this SQL to any hosted database. This is an isolated candidate on the
reviewed employee-credit fixture lineage, with invented tenants and customer data.
It does not replace the cutover or reconcile the other operations-center RPCs.

- The current Flutter service calls `get_credit_approval_inbox(p_limit: 150)` and
  expects a JSON array. The widget uses only `id`, `customer_id`, `customer_name`,
  `debt_amount`, `required_approvals`, `approved_count` and `status`; no phone,
  reasons, requester identities, or stored projections are returned by the fixture.
- Only an active, approved tenant administrator or an employee with the
  authoritative `can_set_debt_limit` permission can call the inbox. An employee
  with only a request permission, a profile-only grant, or an explicit denial
  is not a reviewer. The RPC is read-only and SECURITY INVOKER. It preserves
  existing fixture RLS and table ACLs and independently checks request and
  customer tenant IDs. Deployed ACLs, names, and all other consumers require
  verification before promotion.
- The widget shows actions only for `status == 'pending'`. A pending row at or
  beyond 24 hours is presented as `expired`. A two-review request from the caller
  is `awaiting_other_reviewer` and a prior reviewer sees `already_reviewed`.
  These are display states, not persisted writes; the decision RPC remains
  authoritative. Status labels may require localization before release.
- Actionable rows are sorted first, then creation time descending, then ID
  descending as a stable tie-break. Default/null limit is 100, bounded to 1–300.

Run with PostgreSQL 17 and Node's `pg` available locally:

```sh
VIP_TEST_POSTGRES_BIN=/absolute/path/to/bin \
VIP_TEST_PG_MODULE=/absolute/path/to/node_modules/pg \
node tests/vip-readiness/credit-inbox/rehearse_credit_inbox.mjs
```

With an absolute `VIP_TEST_POSTGREST_BIN`, this also runs the real loopback
PostgREST RPC for anonymous, authorized and denied synthetic callers. No
remote DSN is read or accepted. The temporary cluster and credentials are
discarded. Verified: six SQL groups and one HTTP group on PostgreSQL 17.12
and PostgREST 16.6. Separately re-run the original employee-credit suite for
the existing rollback, credit authorization and consumption contract.
