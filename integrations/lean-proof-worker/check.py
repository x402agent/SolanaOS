"""Check only the reviewed public fixture; no arbitrary proof input."""
import hashlib
import json
import subprocess
from pathlib import Path

source = Path("SkillPolicy.lean")
expected = {
    "ClawdSkills." + name for name in (
        "no_sign", "no_submit", "no_pay", "no_deploy", "no_disclose",
        "paper_only", "sandbox_only", "attestation_unsigned_only", "proof_local_only"
    )
}
subprocess.run(["lean", "+leanprover/lean4:v4.34.0", "-DwarningAsError=true", str(source)], check=True)
subprocess.run(["lean-prover", "verify", str(source), "--json", "verdict.json"], check=True)
v = json.loads(Path("verdict.json").read_text())
if (v.get("verified") is not True or v.get("build_ok") is not True
    or not str(v.get("lean_version", "")).startswith("Lean 4.34.0")
    or not expected.issubset({row["name"] for row in v.get("table", [])})
    or any(v.get(k) for k in ("source_holes", "sorry_warnings", "with_sorry", "native", "user_axioms"))):
    raise SystemExit("Unexpected verifier verdict; refusing to produce evidence")
report = {
    "schema": "clawd.skill-policy-kernel-check.v1",
    "scope": "fixed policy model only",
    "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
    "source_git_blob": "2ebc76f278100b30c6beb7cd115874b5d3d160b7",
    "prover_revision": "63d558844e5f57e4d5025a7ac86c385dc4fddf12",
    "kernel_check": "passed",
    "required_theorems": sorted(expected),
    "verdict": v,
    "runtime_refinement": "not_checked",
    "attestation": "not_submitted",
    "certifies_skill": False,
    "authorizes_execution": False
}
Path("report.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report), flush=True)
