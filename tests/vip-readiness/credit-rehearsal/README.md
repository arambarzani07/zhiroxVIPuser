# Synthetic VIP credit lifecycle rehearsal

**Never run these fixtures against a hosted, existing, or production database.**
The runner always makes an authenticated temporary PostgreSQL 17 cluster bound
only to local loopback. It does not read database URLs or live records. The
extracted routines come from User source migration
`supabase/migrations/20260929073000_advanced_customer_collection_suite.sql`;
the target-like auth/profile and balances are synthetic substitutes.

From this directory, with local PostgreSQL 17 `initdb` and `postgres` and a local
Node `pg` v8 package, set absolute `VIP_TEST_POSTGRES_BIN` and
`VIP_TEST_PG_MODULE`, then run `node rehearse_legacy_credit.mjs`.

The baseline reproduces three workflow gaps. The *test-only* candidate
changes the canonical balance used by the guard, then tests missing/null
canonical value, same-tenant success, foreign-tenant denial, rollback and
single-use approval. Employee request and two-review authorization still
need a scoped design and tests; do not widen RLS permissions to bypass them.
The runner neither changes the active User endpoint nor supplies a deployable
migration.
