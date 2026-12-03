# ZHIROX VIP: FINAL-only cutover gate

The sole approved runtime Supabase project is `ryzgbajgjctmliwhvezo`
(`ZHIROX-VIP-FINAL`, Arambarzani080). This record authorizes no hosted change.
Do not switch endpoints, run production migrations, delete historic ledgers,
disable backups, create IPAs, or bundle this change into a release.

## Verified current state

- The shipped User artifact and User source still select a non-FINAL endpoint.
  Owner's exact source points to FINAL; repo migration history and automation
  remain separate surfaces that can still reference non-FINAL backends.
- The production portal alias points to its existing `main` deployment and the
  static portal configuration targets FINAL. This does not attest to a
  successful live login, customer ledger, or every hosting integration.
- FINAL lacked eleven credit contracts at the read-only catalog check: the
  `customer_advanced_rules`, `credit_approval_requests` and
  `credit_approval_decisions` tables; `evaluate_customer_credit_policy`,
  `request_credit_approval`, `decide_credit_approval`, `consume_credit_approval`,
  and `get_credit_approval_inbox` RPCs; both tenant/policy guard helpers; and the
  approved-debt trigger. In total 25 named RPCs used by the advanced customer
  service were not found by public function name. Don't count the 25 as
  additional to the eleven without accounting for overlaps.
- The deployed effective balance helper still prefers a target-local imported
  projection and excludes USD from its IQD calculation. This is not proof of a
  live network connection. Test source-independent IQD and USD totals, partial
  and general payments, valid FX, and consistent credit decisions. Existing
  outbound-sync, financial-state, and receipt/notification triggers must be
  mapped rather than switched off as a group.

## USER draft evidence (not released)

- The USER draft pins the application and customer-push web/Edge source to
  FINAL. App consumers cannot access a previously initialized singleton for
  a different project. The SDK scopes saved auth to the project hostname;
  these source changes do not import account data or move legacy sessions.
- A deployed FINAL Edge function slug does not prove an end-to-end flow with a
  migrated customer or token. Check push, manifest, setup and customer access
  in an approved rehearsal. The USER draft closes the dormant external Daftar
  compatibility routes without processing credentials or sending requests. It
  retires the legacy-only external backup and the manual advanced-customer
  deployment workflows; the retained stubs cannot connect or create backups.
  Existing backups are not deleted.
- The Hikvision gateway runtime, stored device endpoints and production
  preflight remain separate blockers. A compatible hosted FINAL Hikvision
  gateway was not verified, so this draft does not retarget or disable it.
  Historical migrations still need separate review. Do not release until
  the missing financial contracts and account/balance continuity are verified.

## Protection and ordering

1. Identify the exact authorized legacy project and custodian before an
   export. Freeze a consistent watermark or have a reviewed transition plan
   for writes arriving after the snapshot. Produce an encrypted backup in an
   approved restricted location with separately managed keys. Verify
   integrity and restore in a disposable environment without sending any
   stored customer data or hashes to chat, GitHub, or build logs.
2. Reconcile source, restored backup, and FINAL using aggregate counts,
   identity and membership coverage (including Auth UUIDs and tenant role
   links), foreign-key relationships, deterministic per-tenant balances in
   each currency with the same rounding rules, debt/payment/receipt linkage,
   storage counts, and scheduled/event offsets. Reconcile the delta at the
   watermark. Do not carry over session credentials without a reviewed
   compatibility and revocation plan.
3. Prepare forward-only SQL in isolation. The fixture scripts are not a
   migration and old migrations are not a bootstrap for FINAL. Verify exact
   RPC signatures, responses, roles, grants, consent, inbox expiry, and
   transactions with synthetic users. Let no historical migration re-enable
   an outgoing or a scheduled dependency on another database.
4. Verify the exact origins, key-to-project pairing, CI values (names and
   target fingerprints only), stored scheduler/worker routes, and rollback
   configuration. A FINAL-only rollback uses a verified FINAL snapshot and
   version; it must not fall back to legacy. Run User, Owner, and portal end
   to end against a separate allowed rehearsal with legacy connectivity
   unavailable. Audit that in-flight clients and retries cannot split writes.
5. Present evidence and receive the applicable approval before changing hosted
   systems, active endpoints, or releases. Keep the encrypted legacy backup
   and retain the old database; permanent deletion requires separate direct
   authorization after migration is proven.

## Tracked-source guard

`python scripts/check_legacy_database_refs.py` is strict: it fails if the
selected snapshot contains any detected forbidden reference, including in
tracked migration history. In a review PR, CI compares against the exact
base commit and rejects any new/moved/changed occurrence while cleanup is in
progress. A passing PR check is **not** evidence that cutover is permitted.
The scanner prints paths and counts, not matched lines or key values.
It cannot see untracked hosting secrets, deployed binaries, DNS, hidden
scheduler configuration, or dynamically assembled endpoints. Check those
at the release gate. Preserve historical evidence privately; do not rewrite
Git history or destroy data to make the strict check pass.
