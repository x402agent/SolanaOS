# SolanaOS verified research migration

SolanaOS is the canonical runtime, not the claim that the current Go daemon is verified. Clawd AutoResearch is the research and memory workload; Aristotle Agent is the verification service. Retain upstream model-training references and licenses.

## Phase 1

- Synthetic Go backtests are explicitly labeled and cannot promote or persist a strategy through the existing acceptance path.
- `verification/research/Policy.lean` specifies a small promotion predicate. Check it with the pinned Lean toolchain; it is not yet connected to Go and proves no market performance or runtime correctness.
- Read Aristotle project/record verdicts with service authentication. Only COMPLETE with the exact required properties PROVED is eligible for independent recheck, never sufficient to authorize promotion.
- Keep paid submissions behind Aristotle's existing prepare/confirm and credit cap workflow.

## Phase 2 release gates

1. Real deterministic replay with immutable data, costs, baseline and candidate hashes.
2. Reviewed exact property manifest and source/binary binding; no empty or unexpected property set.
3. Independent Lean kernel check, no holes or unapproved axioms. Pin compiler, dependencies and proof artifacts.
4. Implement trusted receipt validation and connect it to policy execution. Bind each receipt to the exact candidate, replay and property manifest.
5. Differentially test the executable policy against Lean; reject stale, partial, missing, malformed and synthetic evidence.
6. Integrate the wiki as a read-only workload before any privileged operations. Keep signing and spending disabled by default. Preserve original attribution and audit license boundaries.

No production rollout or paid proof submissions are authorized by this change. No assertion of full OS verification.

## Read-only Aristotle CLI

From the repository root:

    ARISTOTLE_URL=https://your-trusted-aristotle-origin go run ./cmd/research-evidence -record <record-id> -required conservation

Provide ARISTOTLE_SERVICE_SECRET via your local secret environment, never on the command line. Exit 0 means eligible for an independent recheck, 2 means ineligible, 1 means request/configuration failure. Promotion is always false. Required property names must come from a reviewed manifest, not the response. The command is independent of the daemon; daemon wiring remains a release gate.

    go test ./cmd/research-evidence
    cd verification/research && lean Policy.lean

## Clawd Lean research loop (4.36.0)

The original uploaded bundle lives in [verification/clawd-lean-loop](../verification/clawd-lean-loop/README.md). Its seven files are preserved byte-for-byte, including the supplied verification log (historical evidence, not fresh CI). The proof-only state machine is sense → think → check → record, or beach on denial; beach is absorbing. It complements the separate 4.15.0 promotion predicate, not a replacement for that toolchain or a verified Go daemon.

From the repo root: `python3 verification/clawd-lean-loop/check_replay.py`. It checks the pinned version, kernel source, and exact expected outcomes of the three reviewed fixtures. No arbitrary Lean input, paid jobs, signing, or network writes. The wrapper is a regression test, not a security boundary. Future integration: reviewed queue → Aristotle candidate → isolated Lean checker → artifact-bound receipt → wiki. Keep fixture receipts separate from production evidence. A RECORD receipt never authorizes trading or strategy promotion.
