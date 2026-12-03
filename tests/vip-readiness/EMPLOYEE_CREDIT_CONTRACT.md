# VIP User employee-credit review contract

This is a fixture and integration contract, not an instruction to apply SQL to
a hosted database. Review the exact target catalog, grants, and roles before
any separately approved forward migration. The approved target currently lacks
the credit workflow objects, so no hosted execution has been verified.

## Verified dependencies, catalog only
- Target profiles expose boolean `active`, `approved`, `can_add_debts` and
  `can_set_debt_limit`. No profile rows were read. The permission flags also
  exist on the RLS-enabled employee permissions table.
- The current tenant and role helpers exist. Source `20260911133708_enforce_operational_access_and_audit_privileges.sql`
  checks active/approved and subscription status for ordinary tenant actors.
  System-owner exceptions and real tenant membership still need separate review.
  The authoritative
  `private.employee_has_permission(text)` helper exists, is executable by the
  authenticated role, and is not executable by the anonymous role.
- The User source definition in
  `20260930102700_fix_employee_permissions_prefix_detection.sql` checks an
  employee-permission row where **both** the actor and tenant match.
  It does not fall back to a permissive profile flag. A missing permission,
  missing record, or explicit false must deny. The deployed helper body was
  not tested against real accounts.
- Existing User screens and services call named request/decision RPCs. Both
  legacy consumption call paths run only after successful debt creation;
  the insert transaction remains authoritative.

## Acceptance criteria in isolated fixtures
| Action | Requirement |
| --- | --- |
| Request | Current, active, approved admin or employee with authoritative add-debt permission; same tenant/customer; eligible amount and current server-owned projection. |
| Decide | Current, active, approved admin or employee with authoritative debt-limit permission; same tenant; pending request less than 24h old; approval requires a fresh server projection matching the request. Rejection remains available for a changed projection inside the window. |
| One reviewer | Preserve existing one-stage administrator convention. |
| Two reviewers | Two different authorized actors; requester cannot use self-review. A repeated vote is not an extra approval; rejection does not activate credit. |
| Approval writes | No broad authenticated writes to approval tables. Review narrowly scoped owner/grants before any release. Do not widen RLS to make a fixture pass. |
| Post debt | The database guard alone consumes the matching approval atomically with posting. No approval is lost when posting rolls back. |
| Legacy follow-up | Same-tenant acknowledgment can report consumption only after posting; it cannot mutate or pre-consume credit. |

Application smoke tests against an isolated authorized backend are still needed,
including legacy UI error handling, inbox visibility, and the exact real API
contract. No public privileges, production rows, or current User endpoint were
changed in this stage.

## Reproduce
With PostgreSQL 17 server binaries and a local Node `pg` install, set absolute
`VIP_TEST_POSTGRES_BIN` and `VIP_TEST_PG_MODULE`, then run:
`node tests/vip-readiness/employee-credit/rehearse_employee_credit.mjs`.
It reads the adjacent `credit-rehearsal` fixtures, creates an authenticated
temporary loopback cluster, and never reads a production URL. PostgreSQL 17.12:
16 SQL scenario groups passed, including scoped writer isolation, two concurrent local connections, exact 24h cutoff, changed balance between reviews, and unavailable balance. The tests invoke named SQL parameters; this part is not a PostgREST transport test. Any real promotion requires reconciliation against the target catalog and privileges. The cutoff uses the same transaction clock as the
legacy evaluator and debt guard. At exactly 24h the decision is denied
without adding a vote; neither the evaluator nor the guard accepts the
expired approval. A newly available canonical balance can be reviewed again.


## User HTTP client contract
The debt form and approval inbox share a typed credit RPC client. With the
repository-pinned Supabase Dart SDK and mocked HTTP, the tests verify both POST
paths and exact named JSON keys, a UUID request result, valid decision states,
and short Sorani messages for known server errors. Unknown or malformed
responses are reported as unconfirmed, never as success; failed or unconfirmed
writes are not retried automatically. The tests do not connect to PostgREST,
Supabase Auth, or production, and do not establish runtime database behavior.
Run `flutter test test/credit_approval_rpc_test.dart` to reproduce.

## Disposable PostgREST contract
Set `VIP_TEST_POSTGREST_BIN` to an absolute path to a verified PostgREST
binary before running the PostgreSQL rehearsal above. Without this variable
only the 16 SQL scenario groups run. With PostgreSQL 17.12 and PostgREST
16.6, all 19 groups passed: 16 SQL and three real HTTP groups. The server
binds only to loopback and uses an ephemeral signing secret, synthetic JWT
identities, and a dedicated unprivileged DB login. HTTP coverage includes
anonymous denial, tenant isolation, named request/decision bodies, two votes,
debt insertion and acknowledgment, expiry, and changed balance. This is
not the hosted API endpoint, hosted sign-in, or physical iPhone verification.


## Scoped fixture owner
The two request/review helpers run under a separate, non-login role with no
RLS bypass and no membership for API users. The role can write only the
approved request fields and new review votes; it cannot change a stored
projection or consume an approval. Scenarios also verify that the role sees
no rows without an active actor and only the current synthetic tenant with
one. The debt guard and identity helpers are not transferred to this role.
This fixture requires separate reconciliation and approval before any
equivalent hosted change.
