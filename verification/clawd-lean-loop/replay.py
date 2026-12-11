"""Replay bundled, trusted proof fixtures only. No arbitrary Lean source is accepted."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("scenario", choices=["accept", "reject", "external"])
scenario = parser.parse_args().scenario
def lean(*args):
    return subprocess.run([os.environ.get("LEAN_BIN", "lean"), *args], cwd=ROOT,
                          capture_output=True, text=True, timeout=30)

receipt = {"scenario": scenario, "target": "bundled-fixture", "chain_written": False}
if scenario == "external":
    verdict = "external"
else:
    filename = "fixtures/" + ("Passing.lean" if scenario == "accept" else "Failing.lean")
    receipt["sha256"] = hashlib.sha256((ROOT / filename).read_bytes()).hexdigest()
    result = lean("-DwarningAsError=true", filename)
    if result.returncode != 0 and (scenario != "reject" or "rfl" not in result.stdout + result.stderr):
        raise SystemExit("Checker failed unexpectedly; no receipt emitted.")
    verdict = "pass" if result.returncode == 0 else "fail"
    receipt["checker_exit"] = result.returncode
    receipt["checker_output"] = (result.stdout + result.stderr).strip()
policy = lean("--run", "Kernel.lean", verdict)
state = policy.stdout.strip().splitlines()[-1] if policy.stdout.strip() else ""
if policy.returncode != 0 or state not in {"RECORD", "BEACH"}:
    raise SystemExit("Policy failed; no receipt emitted.")
receipt["state"] = state
print(json.dumps(receipt))
