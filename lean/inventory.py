"""Report every tracked implementation file; partial ports stay explicitly partial."""
import json
import argparse
from collections import Counter
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
EXTENSIONS = {".go", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".rs",
              ".swift", ".lean", ".py", ".sh", ".c", ".h", ".cpp", ".svelte",
              ".vue", ".html", ".css", ".sql"}
PORTS = {
    "pkg/routing/routing.go": ("ported-with-domain-limits", "lean/SolanaOS/Routing.lean"),
    "pkg/auth/auth.go": ("partial-pure-logic", "lean/SolanaOS/Auth.lean"),
    "pkg/state/state.go": ("partial-single-writer", "lean/SolanaOS/State.lean"),
    "pkg/commands/commands.go": ("partial-registry-and-metadata", "lean/SolanaOS/Commands.lean"),
    "src/agents/tool-policy-shared.ts": ("partial-policy-resolution", "lean/SolanaOS/ToolPolicy.lean"),
    "skills/qedgen/examples/rust/percolator/src/percolator.rs":
        ("partial-risk-calculations", "lean/SolanaOS/Percolator/Risk.lean"),
    "skills/qedgen/examples/rust/percolator/src/wide_math.rs":
        ("partial-checked-mul-div", "lean/SolanaOS/Percolator.lean"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail on inventory drift without writing")
    args = parser.parse_args()
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
    rows = []
    for name in sorted(filter(None, tracked)):
        if Path(name).suffix not in EXTENSIONS or name.startswith("lean/"):
            continue
        status, replacement = PORTS.get(name, ("pending", None))
        if name == "cmd/solanaos-control-api/main.go" or name.startswith("pkg/controlapi/") and not name.endswith("_test.go"):
            status, replacement = "native-service-port-with-limits", "lean/services/"
        rows.append({"source": name, "status": status, "replacement": replacement})
    report = {
        "base_revision": "c9d477f5ae98d39ad279b0a94b927bf971e2e011",
        "scope": "entire repository, including bundled implementations and user interfaces",
        "note": "File accounting, not functional or proof coverage. Original runtime remains active.",
        "counts": dict(Counter(row["status"] for row in rows)),
        "sources": rows,
    }
    target = ROOT / "lean/migration-inventory.json"
    contents = json.dumps(report, indent=2) + "\n"
    if args.check:
        if target.read_text() != contents:
            raise SystemExit("Inventory differs; run python3 inventory.py to refresh it")
    else:
        target.write_text(contents)
    print(json.dumps(report["counts"], sort_keys=True))


if __name__ == "__main__":
    main()
