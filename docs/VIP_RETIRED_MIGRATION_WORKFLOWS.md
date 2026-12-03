# Retired VIP project-to-project migration jobs

The previous preflight, rehearsal and restore workflows are retained as manual notice-only stubs. They fail without checking out code, reading credentials, scheduling jobs, contacting any database, restoring rows or publishing artifacts. Their previous versions remain in Git history; do not rerun old jobs or dispatch this workflow at a historical ref. Live workflow and secret settings are outside this change.

A future encrypted recovery procedure must use an independently verified destination and must never contact the retired project or restore against production without authorization. These stubs do not change the FINAL database or the production customer portal. Run `python -m unittest discover -s scripts -p test_retired_migration_workflows.py -v` to validate.

The protected manual app rollback now pins its explicit Edge deployment destination to FINAL rather than accepting a project-ref secret. This pin does not certify the network behavior of historical app or Edge artifacts. Do not promote any artifact that has not independently been verified as FINAL-only.
