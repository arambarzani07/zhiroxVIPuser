# Portal release and recovery gate

The public legacy database backup is retired; the owner-approved private encrypted recovery workflow is authoritative. Do not add database secrets to this public repository.

Release requires both mobile browser/PDF checks, static release gate, public live smoke, verified staged-production build and owner approval. Live smoke tests the currently assigned domain; it does not certify a different staged build. Keep production aliases unchanged until staged build checks and required deployment checks are configured and verified. Never force-promote a failed build.

The historical SQL files are not a complete clean-install chain. Do not use migration repair on a live database to hide discrepancies, and do not apply the already-applied expiry migration to production. PR #55 remains draft until historical baseline resolution. The separate private recovery snapshot has passed isolated database, ACL, role and migration-history validation; it is not proof of replaying missing historical migrations.

Real push delivery and physical-device testing require an opted-in test recipient on iPhone and Android; do not send tests to real customers. Rollback must use a verified deployment and be rehearsed without changing the live domain unless a controlled production rollback is approved. Browser/PDF checks use synthetic fixtures and do not assert actual push delivery.
