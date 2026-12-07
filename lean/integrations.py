"""Pinned, local-only integration builds. Never signs, broadcasts, or deploys."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
LOCK = json.loads((ROOT / "integrations.lock.json").read_text())


def run(args, cwd, **kwargs):
    return subprocess.run(args, cwd=cwd, check=True, **kwargs)


def checkout(name, cache):
    pin = LOCK[name]
    path = cache / name
    if not path.exists():
        cache.mkdir(parents=True, exist_ok=True)
        run(["git", "clone", "--no-checkout", "--filter=blob:none", pin["url"], str(path)], ROOT)
        run(["git", "checkout", "--detach", pin["revision"]], path)
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=path, text=True).strip()
    remote = subprocess.check_output(["git", "remote", "get-url", "origin"], cwd=path, text=True).strip()
    dirty = subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=path, text=True)
    if head != pin["revision"] or remote != pin["url"] or dirty:
        raise RuntimeError(f"{path}: expected clean checkout of {pin['url']} at {pin['revision']}")
    if pin["toolchain"] and (path / "lean-toolchain").read_text().strip() != pin["toolchain"]:
        raise RuntimeError(f"{name}: toolchain differs from lock")
    print(f"{name}: {head}", flush=True)
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["fetch", "verify", "svm", "client"])
    parser.add_argument("--cache", type=Path, default=ROOT / ".lake/integrations")
    args = parser.parse_args()
    cache = args.cache.resolve()
    if args.action == "fetch":
        for name in LOCK:
            checkout(name, cache)
    elif args.action == "verify":
        prover = checkout("lean-prover", cache)
        env = {**os.environ, "PYTHONPATH": str(prover)}
        # v4.15 Lake writes lib/*.olean; upstream project discovery expects
        # lib/lean/*.olean. Audit files individually so none are skipped.
        run(["lake", "build"], ROOT)
        reports = ROOT / ".lake/verification"
        reports.mkdir(parents=True, exist_ok=True)
        for source in sorted((ROOT / "SolanaOS").rglob("*.lean")):
            report_name = ".".join(source.relative_to(ROOT).with_suffix("").parts)
            run([sys.executable, "-m", "lean_prover", "verify", str(source),
                 "--json", str(reports / (report_name + ".json"))], ROOT, env=env)
    elif args.action == "svm":
        svm = checkout("lean-svm", cache)
        run(["lake", "build", "lean-svm", "Examples.Counter"], svm)
        out = ROOT / ".lake/artifacts/counter.so"
        out.parent.mkdir(parents=True, exist_ok=True)
        run(["lake", "exe", "lean-svm", "build", "Examples.Counter",
             "Examples.Counter.entrypoint", "-o", str(out), "--certify"], svm)
    else:
        client = checkout("lean-solana-client", cache)
        run(["lake", "build", "lsc"], client)


if __name__ == "__main__":
    main()
