# VIP User debt-credit structural release gate

Scope: arambarzani07/zhiroxVIPuser User PR #71 (head 420906c), main snapshot 2ed27a; source contract from `supabase/migrations/20260929073000_advanced_customer_collection_suite.sql`. The SQL file is a **catalog-only SELECT**, not a migration. It does not read business rows, invoke application functions, write, or use a project URL. This package was run only on its disposable local fixtures, not either hosted database.

`blocked` means stop this debt-release gate and inspect `details`; non-execution or a catalog error also blocks. `metadata_ready` means only that objects and structural restrictions match the asserted catalog contract. It does not mean a database, app, or build is ready. Specifically the query checks exact named RPC arguments and result types, invoker/definer settings where relevant, pinned function search_path, role execution privileges, RLS enabled on the necessary tables, and an active row-level BEFORE INSERT trigger bound to the expected function.

Local test: provide native PostgreSQL 17 binaries through `VIP_TEST_POSTGRES_BIN` and the absolute path to local Node pg 8.22.0 through `VIP_TEST_PG_MODULE`, then run `node test_credit_policy_metadata.mjs`. It creates a random credential and disposable localhost-only cluster, never uses DATABASE_URL, and removes the cluster on exit. The fixture files are intentionally inert and **must never be installed to a live project**.

This check cannot prove the actual RPC body, tenant RLS policy behavior, API exposure or schema cache, admin/employee role lifecycle, or the atomic debt+approval lifecycle. Before readiness, obtain an approved isolated reconciliation plan based on the target's own schema; review all dependent roles, tables and rows, run permitted-user / foreign-tenant-denied / frozen and over-limit / duplicate and concurrent approval / unpaid-debt and existing-payment regression tests on synthetic data, then smoke-test both apps on a real device. Do not apply the old migration wholesale or work around a missing credit preflight by skipping it.

## Isolated encrypted backup and restore
Run `bash tests/vip-readiness/native_backup_fixture.sh` with `VIP_PG_SERVER_BIN`
and `VIP_PG_CLIENT_BIN` pointing to local PostgreSQL 17 binaries and Python
`cryptography` available. It uses temporary random credentials, a loopback-only
server, fabricated ledger rows, and the existing repository backup utilities.
It ignores inherited PG connection settings and any backup key. PostgreSQL
17.12 rehearsal: 10 assertions passed, including wrong-key/tamper rejection,
per-tenant and guest visibility, and separate IQD/USD totals after restore.
This is not evidence of a current production backup or a production restore.

## Readiness boundary
The released User and current `user-source` are still configured for a different
backend than the approved VIP-FINAL target. The target's live catalog was reviewed
read-only separately. Required credit preflight and approval/guard metadata were
missing; the synthetic target fixture is expected to block. Do not swap the
endpoint or skip credit policy to turn this gate green. Payment and receipt
metadata presence does not validate financial correctness or tenant isolation.
