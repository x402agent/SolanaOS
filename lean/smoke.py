"""Run the documented local Lean workflow; write logs and a machine-readable report."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, help="existing pinned integration checkouts")
    parser.add_argument("--upstream", action="store_true", help="also fetch pins and build the client and sBPF compiler")
    parser.add_argument("--services", action="store_true", help="also build and test native Lean services")
    parser.add_argument("--go-binary", type=Path, default=ROOT.parent / "build/solanaos-control-api",
                        help="Go reference binary for service compatibility tests")
    args = parser.parse_args()
    cache = ["--cache", str(args.cache.resolve())] if args.cache else []
    py = sys.executable
    steps = [
        ("build", ["lake", "build", "solanaosLean", "tests", "parity", "riskOracle"]),
        ("help", ["lake", "exe", "solanaosLean"]),
        ("route", ["lake", "exe", "solanaosLean", "route", "default", "telegram", "example-peer"]),
        ("commands", ["lake", "exe", "solanaosLean", "commands"]),
        ("sbpf", ["lake", "exe", "solanaosLean", "sbpf-demo"]),
        ("regression", ["lake", "exe", "tests"]),
        ("routing-parity", [py, "tests/parity.py"]),
        ("cli-and-state", [py, "tests/cli.py"]),
        ("risk-parity", [py, "tests/percolator.py"]),
        ("proof-audits", [py, "integrations.py", "verify", *cache]),
        ("inventory", [py, "inventory.py", "--check"]),
    ]
    if args.services:
        steps += [("native-build", ["lake", "build"]),
                  ("native-compatibility", [py, "tests/control_api.py", "--go-binary", str(args.go_binary.resolve())]),
                  ("native-providers", [py, "tests/upstream.py"])]
    if args.upstream:
        steps += [(name, [py, "integrations.py", name, *cache]) for name in ["fetch", "client", "svm"]]
    logs = ROOT / ".lake/smoke"
    logs.mkdir(parents=True, exist_ok=True)
    results = []
    for name, command in steps:
        print(f"Running {name}...", flush=True)
        log = logs / (name + ".log")
        with log.open("w") as output:
            try:
                step_cwd = ROOT / "services" if name.startswith("native-") else ROOT
                result = subprocess.run(command, cwd=step_cwd, stdout=output, stderr=subprocess.STDOUT)
                code = result.returncode
            except OSError as error:
                output.write(str(error))
                code = 127
        results.append({"name": name, "command": command, "exit_code": code, "log": str(log)})
        print(f"{'PASS' if code == 0 else 'FAIL'} {name}", flush=True)
        # Build failures invalidate every executable-based test.
        if name == "build" and code:
            break
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    dirty = bool(subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT, text=True))
    report = {"revision": revision, "working_tree_dirty": dirty,
              "passed": all(row["exit_code"] == 0 for row in results), "steps": results}
    (logs / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print(f"Report: {logs / 'report.json'}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
