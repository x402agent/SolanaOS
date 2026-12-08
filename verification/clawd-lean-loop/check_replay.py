"""Regression check for the reviewed bundled fixtures; not a production verifier."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
LEAN = os.environ.get("LEAN_BIN", "lean")

def run(*args):
    return subprocess.run(args, cwd=ROOT, capture_output=True,
                          text=True, timeout=90, check=True).stdout

def main():
    version = run(LEAN, "--version")
    if "version 4.36.0," not in version:
        raise SystemExit("Expected Lean 4.36.0")
    print(run(LEAN, "-DwarningAsError=true", "Kernel.lean"), end="")
    for scenario, state, code, fixture in (
        ("accept", "RECORD", 0, "Passing.lean"),
        ("reject", "BEACH", 1, "Failing.lean"),
        ("external", "BEACH", None, None),
    ):
        r = json.loads(run(sys.executable, "replay.py", scenario))
        if (r.get("scenario") != scenario or r.get("target") != "bundled-fixture"
                or r.get("state") != state or r.get("chain_written") is not False):
            raise SystemExit(f"Unexpected receipt for {scenario}")
        if fixture:
            digest = hashlib.sha256((ROOT / "fixtures" / fixture).read_bytes()).hexdigest()
            if r.get("checker_exit") != code or r.get("sha256") != digest:
                raise SystemExit(f"Unexpected checker result for {scenario}")
        elif "checker_exit" in r or "sha256" in r:
            raise SystemExit("External action must not check a fixture")
        print(f"{scenario}: {state}")
    print("Three fixture scenarios passed; no execution authorization.")

if __name__ == "__main__":
    main()
