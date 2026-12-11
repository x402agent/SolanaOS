"""Operator-only dual-verifier smoke test for the reviewed public fixture.

No request-controlled source, destination, local execution, wallet or payment.
Run inside the isolated worker after check.py has produced report.json.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import urllib.request
import urllib.error

ROOT = Path(__file__).resolve().parent
ORIGIN = "https://prover.clawdcompute.us"
SOURCE_SHA = "75965e85c17cd14d00eced8521e78d9ca721b19bfdea23fcbda0a199eb39b35e"
NAMES = {"ClawdSkills." + n for n in (
    "no_sign", "no_submit", "no_pay", "no_deploy", "no_disclose",
    "paper_only", "sandbox_only", "attestation_unsigned_only", "proof_local_only")}
ALLOWED_AXIOMS = {"propext", "Classical.choice", "Quot.sound"}
MAX_RESPONSE = 512 * 1024

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None

def require(ok, message):
    if not ok:
        raise ValueError(message)

def canonical_hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                     ensure_ascii=True, allow_nan=False).encode()).hexdigest()

def validate(verdict, version):
    require(isinstance(verdict, dict), "invalid verdict")
    require(verdict.get("verified") is True and verdict.get("build_ok") is True,
            "kernel verdict not successful")
    require(verdict.get("lean_version") == "Lean " + version and
            verdict.get("toolchain") == "leanprover/lean4:v" + version,
            "unexpected verifier toolchain")
    for name in ("source_holes", "sorry_warnings"):
        require(type(verdict.get(name)) is int and verdict[name] == 0, "proof holes or missing counts")
    for name in ("native", "user_axioms", "with_sorry", "errors"):
        require(verdict.get(name) == [], "disallowed or missing audit field")
    axioms = verdict.get("axioms")
    require(isinstance(axioms, dict) and set(axioms) <= ALLOWED_AXIOMS, "unexpected axioms")
    table = verdict.get("table")
    require(isinstance(table, list), "missing theorem table")
    statements = {}
    for row in table:
        require(isinstance(row, dict), "malformed theorem row")
        if row.get("name") in NAMES:
            name = row["name"]
            require(name not in statements, "duplicate required theorem")
            require(isinstance(row.get("axioms"), list) and set(row["axioms"]) <= ALLOWED_AXIOMS,
                    "unexpected theorem axioms")
            require(isinstance(row.get("type"), str) and bool(row["type"].strip()),
                    "missing theorem statement")
            statements[name] = " ".join(row["type"].split())
    require(set(statements) == NAMES, "missing required theorem")
    return statements

def request_hosted(source, key):
    require(re.fullmatch(r"lpw_[0-9a-f]{64}", key or "") is not None,
            "dedicated operator prover key required")
    req = urllib.request.Request(ORIGIN + "/v1/verify", method="POST",
        data=json.dumps({"source": source, "original": source, "project": "core",
                         "allow_native": False, "stream": False}).encode(),
        headers={"Authorization": "Bearer " + key, "Content-Type": "application/json",
                 "Accept": "application/json"})
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    try:
        with opener.open(req, timeout=90) as response:
            require(response.status == 200 and response.headers.get_content_type() == "application/json",
                    "unexpected gateway response")
            raw = response.read(MAX_RESPONSE + 1)
            require(len(raw) <= MAX_RESPONSE, "oversized gateway response")
    except urllib.error.HTTPError as exc:
        raise ValueError("gateway HTTP " + str(exc.code)) from None
    except (urllib.error.URLError, TimeoutError):
        raise ValueError("gateway connection failed") from None
    return json.loads(raw)

def combine(source, local, hosted):
    require(hashlib.sha256(source).hexdigest() == SOURCE_SHA, "fixture hash mismatch")
    require(local.get("schema") == "clawd.skill-policy-kernel-check.v1" and
            local.get("source_sha256") == SOURCE_SHA and local.get("kernel_check") == "passed" and
            local.get("certifies_skill") is False and local.get("authorizes_execution") is False,
            "local report mismatch")
    left = validate(local.get("verdict"), "4.34.0")
    require(hosted.get("type") == "result" and hosted.get("kind") == "verify" and
            hosted.get("auth_via") == "access_key", "not an authenticated verification result")
    right = validate(hosted, "4.36.0")
    require(left == right, "required theorem statements differ")
    require(type(hosted.get("statements_checked")) is int and hosted["statements_checked"] >= len(NAMES)
            and hosted.get("statements_changed") == [] and hosted.get("statements_missing") == [],
            "hosted statement comparison failed")
    return {"schema": "solanaos.dual-verifier-observation.v1", "source_sha256": SOURCE_SHA,
            "scope": "fixed policy model only", "local_kernel": "4.34.0",
            "hosted_kernel": "4.36.0", "required_theorems": sorted(NAMES),
            "local_report_sha256": canonical_hash(local), "hosted_result_sha256": canonical_hash(hosted),
            "statement_comparison": "matched", "runtime_refinement": "not_checked",
            "attestation": "not_submitted", "certifies_skill": False, "authorizes_execution": False}

def main():
    try:
        source = (ROOT / "SkillPolicy.lean").read_bytes()
        require(hashlib.sha256(source).hexdigest() == SOURCE_SHA, "fixture hash mismatch")
        local = json.loads((ROOT / "report.json").read_text())
        require(local.get("source_sha256") == SOURCE_SHA and local.get("kernel_check") == "passed",
                "local report mismatch")
        validate(local.get("verdict"), "4.34.0")
        hosted = request_hosted(source.decode("utf-8"), os.environ.get("CLAWD_PROVER_ACCESS_KEY"))
        print(json.dumps(combine(source, local, hosted), indent=2))
    except (ValueError, OSError, TypeError, KeyError) as exc:
        # Never print upstream bodies, credentials or tracebacks.
        if isinstance(exc, ValueError) and type(exc) is ValueError:
            # Error messages from require() are fixed; JSON/Unicode exceptions are subclasses.
            print("Verification stopped: " + str(exc), file=__import__("sys").stderr)
        else:
            print("Verification stopped: invalid or unavailable evidence", file=__import__("sys").stderr)
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
