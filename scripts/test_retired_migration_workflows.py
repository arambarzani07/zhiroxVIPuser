from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]
LABELS = ('preflight', 'rehearsal', 'restore')
WORKFLOW_BODY = """on:
  workflow_dispatch:
permissions: {}
jobs:
  retired:
    runs-on: ubuntu-24.04
    timeout-minutes: 2
    steps:
      - name: Reject obsolete database migration
        shell: bash
        run: |
          echo 'Retired: this workflow must not connect to the former database. No database operation performed.' >&2
          exit 1
"""


def verify_retired_workflow(label, workflow):
    # Keep this notice-only route literal so adding a trigger, action, secret,
    # permission, job or command can never pass as an unchanged retirement stub.
    expected = f'name: VIP retired migration {label}\n' + WORKFLOW_BODY
    if workflow != expected:
        raise AssertionError(f'{label}: retired workflow must remain notice-only')
    script = workflow.split('        run: |\n', 1)[1]
    result = subprocess.run(['bash', '-s'], input=script, capture_output=True, text=True, check=False)
    if result.returncode != 1 or 'No database operation performed.' not in result.stderr:
        raise AssertionError(f'{label}: retired workflow must deny execution')


class RetiredMigrationWorkflows(unittest.TestCase):
    def test_notice_only_for_all_retired_workflows(self):
        for label in LABELS:
            with self.subTest(workflow=label):
                file = ROOT / '.github' / 'workflows' / f'vip-migration-{label}.yml'
                verify_retired_workflow(label, file.read_text(encoding='utf-8'))

    def test_reactivation_is_rejected_before_execution(self):
        for change in ('  push:\n', '          echo unexpected\n'):
            with self.subTest(change=change):
                with self.assertRaises(AssertionError):
                    verify_retired_workflow('preflight', 'name: VIP retired migration preflight\n' + WORKFLOW_BODY + change)

    def test_rollback_edge_deploy_is_pinned_to_final(self):
        workflow = (ROOT / '.github' / 'workflows' / 'manual-rollback.yml').read_text(encoding='utf-8')
        self.assertNotIn('secrets.SUPABASE_PROJECT_REF', workflow)
        self.assertEqual(workflow.count('SUPABASE_PROJECT_REF:'), 1)
        self.assertIn('          SUPABASE_PROJECT_REF: ryzgbajgjctmliwhvezo\n', workflow)
        self.assertEqual(workflow.count('--project-ref'), 1)
        self.assertIn('--project-ref "$SUPABASE_PROJECT_REF"', workflow)


if __name__ == '__main__':
    unittest.main()
