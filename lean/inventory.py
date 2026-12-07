"""Report every tracked implementation file; partial ports stay explicitly partial."""
import json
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
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
    rows = []
    for name in sorted(filter(None, tracked)):
        if Path(name).suffix not in EXTENSIONS or name.startswith("lean/"):
            continue
        status, replacement = PORTS.get(name, ("pending", None))
        rows.append({"source": name, "status": status, "replacement": replacement})
    report = {
        "base_revision": subprocess.check_output(["git", "rev-parse", "pr-86"], cwd=ROOT, text=True).strip(),
        "scope": "entire repository, including bundled implementations and user interfaces",
        "note": "File accounting, not functional or proof coverage. Original runtime remains active.",
        "counts": dict(Counter(row["status"] for row in rows)),
        "sources": rows,
    }
    (ROOT / "lean/migration-inventory.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report["counts"], sort_keys=True))


if __name__ == "__main__":
    main()
