"""Assert obsolete workflows cannot connect to a database or publish artifacts."""

from pathlib import Path
import re
import unittest


WORKFLOWS = Path(__file__).resolve().parents[1] / ".github" / "workflows"


class RetiredUserWorkflows(unittest.TestCase):
    def test_retirement_has_only_manual_failure_without_secrets_or_network(self):
        for path in ("external-db-backup.yml", "deploy-advanced-customer-suite.yml"):
            with self.subTest(path=path):
                content = (WORKFLOWS / path).read_text()
                self.assertRegex(
                    content,
                    re.compile(
                        r"\Aname: [^\n]+\non:\n  workflow_dispatch:\npermissions: \{\}\n"
                        r"jobs:\n  retired:\n    runs-on: ubuntu-24\.04\n    timeout-minutes: 2\n"
                        r"    steps:\n      - name: [^\n]+\n        shell: bash\n        run: \|\n"
                        r"          echo '::error::[^'\n]+'\n          exit 1\n\Z"
                    ),
                )


if __name__ == "__main__":
    unittest.main()
