import copy
import unittest
from pathlib import Path
from unittest.mock import patch
import hosted_check as h

def verdict(version):
    return {"verified": True, "build_ok": True, "lean_version": "Lean " + version,
            "toolchain": "leanprover/lean4:v" + version, "source_holes": 0,
            "sorry_warnings": 0, "native": [], "user_axioms": [], "with_sorry": [],
            "errors": [], "axioms": {"propext": 9},
            "table": [{"name": n, "type": "test-only statement " + n, "axioms": ["propext"]}
                      for n in sorted(h.NAMES)]}

class BridgeTests(unittest.TestCase):
    def setUp(self):
        self.source = (Path(__file__).parent / "SkillPolicy.lean").read_bytes()
        self.local = {"schema": "clawd.skill-policy-kernel-check.v1", "source_sha256": h.SOURCE_SHA,
                      "kernel_check": "passed", "certifies_skill": False, "authorizes_execution": False,
                      "verdict": verdict("4.34.0")}
        self.remote = {**verdict("4.36.0"), "type": "result", "kind": "verify",
                       "auth_via": "access_key", "statements_checked": 9,
                       "statements_changed": [], "statements_missing": []}
    def test_synthetic_match_stays_unsigned(self):
        r = h.combine(self.source, self.local, self.remote)
        self.assertEqual(r["attestation"], "not_submitted")
        self.assertFalse(r["certifies_skill"])
        self.assertFalse(r["authorizes_execution"])
    def test_mutations_rejected(self):
        for key, value in (("auth_via", "wallet"), ("verified", False),
                           ("source_holes", 1), ("native", ["x"]), ("user_axioms", ["x"]),
                           ("lean_version", "Lean 4.34.0"), ("statements_checked", 0),
                           ("statements_changed", ["x"]), ("table", []), ("errors", None)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                h.combine(self.source, self.local, {**self.remote, key: value})
    def test_statement_change_rejected(self):
        remote = copy.deepcopy(self.remote)
        remote["table"][0]["type"] = "True"
        with self.assertRaises(ValueError):
            h.combine(self.source, self.local, remote)
    def test_modified_fixture_rejected(self):
        with self.assertRaises(ValueError):
            h.combine(self.source + b"\n", self.local, self.remote)
    def test_missing_key_no_network(self):
        with patch("urllib.request.build_opener") as opener, self.assertRaises(ValueError):
            h.request_hosted("fixture", "")
        opener.assert_not_called()
    def test_redirect_refused(self):
        self.assertIsNone(h.NoRedirect().redirect_request(None, None, 302, "", {}, "https://example.org"))

if __name__ == "__main__":
    unittest.main()
