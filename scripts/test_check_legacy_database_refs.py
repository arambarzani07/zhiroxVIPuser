import base64
import contextlib
from io import StringIO
import json
from pathlib import Path
import tempfile
from unittest.mock import patch
import unittest
import subprocess

import check_legacy_database_refs as scan


class LegacyDatabaseRefs(unittest.TestCase):
    REF = b"zzzzzzzzzzzzzzzzzzzz"

    def setUp(self):
        self.denied = {scan.sha(self.REF)}

    def test_host_and_standalone_project_variable(self):
        raw = b"https://" + self.REF + b".supabase.co\nREF=" + self.REF
        self.assertEqual(scan.reasons(raw, self.denied), {"project-ref": 2})

    def test_public_key_claim_detected_without_logging_secret(self):
        payload = base64.urlsafe_b64encode(json.dumps({"ref": self.REF.decode()}).encode()).rstrip(b"=")
        token = b"eyJmbG9vciI6MX0." + payload + b".syntheticsignature1"
        self.assertEqual(scan.reasons(token, self.denied), {"legacy-key-ref": 1})

    def test_active_ref_malformed_key_and_example_are_not_flagged(self):
        raw = b"https://" + scan.FINAL_REF + b".supabase.co eyJh.e30.syntheticsignature1"
        self.assertFalse(scan.reasons(raw, self.denied))

    def test_new_external_supabase_origin_rejected_case_insensitively(self):
        host = b"https://" + (b"A" * 20) + b".functions.supabase.co"
        self.assertEqual(scan.reasons(host, self.denied), {"non-final-supabase-host": 1})

    def test_same_path_changed_line_counts_as_new_and_output_is_redacted(self):
        with tempfile.TemporaryDirectory() as ws:
            def run(*args):
                return subprocess.check_output(["git", "-C", ws, *args])
            run("init", "-q")
            p = Path(ws, "runtime.env")
            p.write_bytes(b"API_URL=https://" + self.REF + b".supabase.co")
            run("add", ".")
            first = run("write-tree").strip().decode()
            p.write_bytes(b"FALLBACK_URL=https://" + self.REF + b".supabase.co")
            run("add", ".")
            second = run("write-tree").strip().decode()
            reasons = scan.reasons
            with patch.object(scan, "git", run), patch.object(scan, "DENY", self.denied), \
                 patch.object(scan, "reasons", side_effect=lambda x: reasons(x, self.denied)):
                changed = scan.scan(second) - scan.scan(first)
                self.assertEqual(sum(changed.values()), 1)
                with contextlib.redirect_stdout(StringIO()) as out:
                    scan.path_report(changed)
            self.assertIn("runtime.env", out.getvalue())
            self.assertNotIn(self.REF.decode(), out.getvalue())


if __name__ == "__main__":
    unittest.main()
