# Clawd Lean Research Loop

A standalone first slice, adapted from the two upstream README architectures.
[Automation](https://github.com/Solizardking/clawd-automation) supplies the sense/think/act/observe lifecycle and beach-on-deny idea.
[Autoresearch Wiki](https://github.com/Solizardking/clawd-autoresearch-wiki) supplies the research scratchpad and dashboard roles.
Here, **sense → think → check → record** replaces the side-effectful act stage. A rejected or disallowed proposal beaches. The shell may molt. The laws may not.

Run with Lean 4.36.0 and Python 3:
- `lean -DwarningAsError=true Kernel.lean`: check the state-machine theorems and print their axiom dependencies.
- `python3 replay.py accept`: check a tiny by-key lookup example, then emit a local RECORD JSON receipt.
- `python3 replay.py reject`: show the Lean rejection, then BEACH.
- `python3 replay.py external`: BEACH without checking a candidate.

Set LEAN_BIN to an absolute path if using a standalone toolchain. Replay only runs reviewed bundled fixtures. It is not a sandbox for arbitrary Lean code. The kernel theorem concerns the transition model given a trusted check result, not the correctness of the Python adapter or production policy enforcement. The toy CPI lookup is not the upstream CPI proof. Nothing uses credentials, market connectors, signing, or on-chain writes.

Next integration seam: a read-only research issue or wiki entry → candidate proof → isolated checking against a pinned specification → immutable receipt with project revision, statement, axiom policy, and proof hash. Start with a human-reviewed queue. Keep failed attempts separate from checked results. Do not feed untrusted arbitrary inputs to an unsandboxed Lean compiler.
