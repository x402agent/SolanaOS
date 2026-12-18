# SolanaOS Lean migration

This is the beginning of the repository-wide rewrite requested from PR #86
(head `c9d477f5ae98d39ad279b0a94b927bf971e2e011`). It adds executable Lean
alongside the current runtime. The original Go, TypeScript, Rust, Swift, and
web entry points still run the application; they have not been replaced.

## Prerequisites

Use Python 3.10+, Git, a Go compiler (CI pins 1.25.7), Rust 1.100.1 for the
Percolator comparisons, and elan with `~/.elan/bin` on PATH. Lean native builds
need its supported C compiler/linker. Rust's `bin` directory must also be on
PATH. The native HTTP service additionally uses `curl` for outbound HTTPS.
Lean 4.15 and 4.36 toolchains are pinned in their respective `lean-toolchain`
files; elan downloads them on first use. Install Rust with rustup if absent:

```sh
rustup toolchain install 1.100.1 --profile minimal
```

The examples below start in the repository's `lean/` directory. From the
repository root, the complete foundational workflow is `python3 lean/smoke.py`.
Use `python3 lean/smoke.py --services` after building the Go control API reference
to include the new [native control API](services/README.md).

## Build and check

Install elan and put `~/.elan/bin` on PATH, then from this directory:

```sh
lake build solanaosLean tests parity riskOracle
lake exe solanaosLean
lake exe solanaosLean route default telegram example-peer
lake exe tests
python3 tests/parity.py
python3 tests/cli.py
python3 tests/percolator.py
python3 integrations.py verify
python3 inventory.py
```

The differential check needs a Go compiler (1.23+). CI pins Go 1.25.7, preserving
the dependency PR's toolchain requirement. It compares all session-key helpers
against the actual `pkg/routing/routing.go` source for 512 input triples,
including colon-containing fields and Go-specific Unicode whitespace.

The migration CLI also exposes `state-read`, `state-set-channel`, and
`state-set-chat` for an explicitly provided existing state JSON file. Use a copy
for migration evaluation; updates atomically replace that path. `sbpf-demo`
executes a two-instruction modeled program locally.

Local validation: the core build, 36 regression checks and 512 routing
differential cases passed in the earlier validation run. All eight foundational
modules pass the pinned `lean-prover` audit without holes. See the
[December 18 macOS results](#december-18-2026-macos-milestone) for the
latest observed CLI, API and pinned integration results.

## What has been ported

| Source | Lean implementation | Coverage and limits |
|---|---|---|
| `pkg/routing/routing.go` | `SolanaOS/Routing.lean` | All exported operations; immutable router updates; channel preservation and empty-router fallback proofs. Regression checks cover first channel wins and ignored peer rules. Go arbitrary invalid UTF-8 byte strings are outside Lean String's domain. |
| `skills/qedgen/examples/rust/percolator/src/percolator.rs` | `SolanaOS/Percolator.lean`, `SolanaOS/Percolator/Risk.lean` | Arithmetic helpers plus read-only haircut, released/matured PnL, equity, effective positions, margins, conservation checks, bilateral OI and side-mode gating. Errors replace Rust panics. Inputs assume source word domains; the projected structs are not the complete engine or ABI. |
| Percolator `src/wide_math.rs` | `SolanaOS/Percolator.lean` | Checked U256 floor/ceiling mul-div with exact intermediate; rejects invalid word inputs and zero denominator. Not the U256 limb implementation or full risk engine. |
| Bundled QEDGen sBPF semantics | `SolanaOS/SBPFModel.lean` | Fuel-bounded execution wrapper with explicit exhaustion. Preserves bundled model assumptions: no real memory-region protection; not an ELF loader or transaction processor. |
| `pkg/auth/auth.go` | `SolanaOS/Auth.lean` | Immutable token store and expiry decisions, including equality at expiry. Clock, persistence, mutexes, and OAuth are not migrated. |
| `pkg/state/state.go` | `SolanaOS/State.lean` | State updates, compatible JSON field names, load/save via temporary-file rename. Single-writer only; host locking, default paths and file modes remain to migrate. Parse errors are explicit. |
| `src/agents/tool-policy-shared.ts` | `SolanaOS/ToolPolicy.lean` | Default/custom group expansion and allow/deny/ask resolution with ECMAScript whitespace. Tool-name lowercasing/normalization remains pending. |
| `pkg/commands/commands.go` | `SolanaOS/Commands.lean` | Registry lookup, registration, alias collisions, deduplicated listing and all 52 builtin metadata definitions. Handlers use a Lean IO boundary; Go context cancellation and externally mutable definition pointers are not migrated. Listing order is deterministic. |

Authored properties: route channel preservation, empty-router fallback, opposite
side involution, successful checked-word bound, quotient/remainder decomposition,
zero-fuel exhaustion, and halted-machine stability. `lean-prover` also audits
compiler-generated declarations. Counts in its output are not counts of authored
business invariants. Proofs are kernel checked relative to the pinned toolchain
and reported axioms; they do not establish equivalence of compiled binaries.

The additional modules prove token set/get behavior and expiry boundaries,
independence of channel/chat state updates, and deny/ask precedence. The test
executable runs 36 regression checks. `migration-inventory.json` accounts for
every tracked implementation file by path; partial implementations stay marked
partial. Regenerate it after new ports. Its file counts are not proof coverage.

## Requested integrations

`integrations.lock.json` pins the user's three upstream repositories by commit.
`integrations.py` clones into `.lake/integrations`, checks revision, origin,
tracked-file cleanliness and toolchain, and runs explicit local build actions.
Existing mismatched checkouts fail without resetting the user's work. An
alternate cache can be supplied with `--cache /absolute/path`.

```sh
python3 integrations.py fetch   # fetch and validate all three pinned sources
python3 integrations.py verify  # lean-prover kernel/axiom audits of new modules
python3 integrations.py svm     # build upstream compiler + Counter, emit local certified ELF
python3 integrations.py client  # build upstream lsc executable only
```

* [lean-svm](https://github.com/Solizardking/lean-svm): native Lean-to-sBPF compiler,
  Lean 4.36. The `svm` action compiles the upstream Counter as an integration
  smoke test; it does not compile the SolanaOS runtime or Percolator engine.
* [lean-prover](https://github.com/Solizardking/lean-prover): local verifier and
  optional prover. The integration uses only verification, no model service.
  Modules are audited individually because its whole-project discovery expects
  the newer Lake `lib/lean` layout, while Lake 4.15 emits `lib`.
* [lean-solana-client](https://github.com/Solizardking/lean-solana-client): Lean 4.36
  client and native backend. Building `lsc` is the initial integration boundary;
  no SolanaOS RPC adapter or end-to-end client replacement is implemented yet.

The 4.15 runtime/model project and 4.36 upstream builds remain separate processes.
No cross-version `.olean` imports are attempted. No command deploys programs,
funds accounts, starts a validator, signs or broadcasts transactions.

## Repository-wide migration sequence

| Stage | Repository areas | Required completion evidence |
|---|---|---|
| 1: deterministic foundations (started) | routing, auth policy, state, config, commands, tool policy | Per-module executable ports, source parity, documented input domains, checked invariants |
| 2: Percolator | account allocation, collateral, positions, fees, funding, oracle gates, liquidation, ADL, settlement, wide arithmetic | Rust differential vectors, all error/overflow paths, conservation and solvency statements tied to executable transitions |
| 3: client boundary | `pkg/solana`, `blockchain`, `onchain`, `x402`, `storage` | lean-solana-client adapters, serialization/signature vectors, RPC parity, offline failures, explicit effect isolation |
| 4: on-chain compilation | extracted pure Percolator transitions and account validation | lean-svm-compatible bounded representation, certified compilation, independent LiteSVM execution against Rust vectors |
| 5: runtime services | `pkg/agent`, providers/llm, gateway/controlapi, channels, tools, sessions/memory, cron, bus, daemon, hardware, trading, remaining Go packages and `cmd` | Equivalent APIs, durable-state migration/rollback, concurrency and restart tests, workload parity |
| 6: surfaces and distribution | `src`, `ui`, `web`, `mcp-server`, workers/services, extension, bots, npm/installers, WatchApp, scripts, docs, CI/release | Explicit browser/native host boundaries, preserved API contracts, packaging and user acceptance checks |

Lean cannot directly replace browser DOM or native UI hosts without a target or
bridge. Move their pure logic and protocol handling first, then choose the
smallest host adapter. Bundled verification skills and third-party source need
separate provenance/license review before copying or modifying them.

Before retiring any original implementation, require differential evidence,
failure-path tests, reviewed invariants, and a working replacement entry point.
The remaining stages are work to do, not a claim of a completed rewrite.

## Second increment: risk and commands

The risk suite passes 713 cases and compiles the bundled Rust library with `rustc` in a temporary
directory and compares 14 outputs per case against the Lean executable. It
appends only two visibility shims for private OI/gating methods. Seeded cases
include equality boundaries, stale epochs, zero multipliers, senior-sum
overflow, signed equity projection, native u128 intermediate overflow,
haircuts, corrupt OI and blocked-side errors. Rust panic-style arithmetic errors
map to Lean error results. Rust 1.100.1 is used in CI; no Cargo dependencies are
downloaded for this suite. These are differential tests, not equivalence proofs.

The new risk theorems establish bounded haircut numerators, nonnegative net
equity, and no released positive PnL from a nonpositive local PnL. They do not
prove engine-wide solvency. `lake exe solanaosLean commands` exposes the command
metadata; CLI tests compare it with all original Go builtin definitions.
The new modules pass the pinned verifier without holes; the risk module's
reported axioms include `propext` and `Quot.sound`. The verifier now recursively
audits nested modules instead of skipping them.

## Native control API increment

The first Go service now has a native Lean alternative in `services/`, pinned to
Lean 4.36. It implements all 21 control API route registrations using Lean's
standard HTTP server. Run `make build-control-api-lean` from the repository root
to produce `build/solanaos-control-api-lean`. See [its README](services/README.md)
for API coverage, the 58-case HTTP comparison, local provider/concurrency tests,
and explicit compatibility limits. The other Go binaries remain pending.

## Reproducible smoke report

```sh
python3 smoke.py
python3 smoke.py --services
```

The second command expects `build/solanaos-control-api`, built from the original
Go source, as its comparison reference. An alternate reference can be passed
with `--go-binary /absolute/path`. Integration checkouts default to the ignored
`.lake/integrations/` directory; `--cache /absolute/path` reuses existing pinned
checkouts. Each step writes a log and exit status under `.lake/smoke/`; the final
`report.json` is successful only if every selected step passes. Independent
upstream compiler builds can be selected with `--upstream` and may be resource
intensive. The December 18 results were collected as separate checks, not as
one invocation of that combined command.

The inventory checker now uses the recorded PR commit instead of relying on a
local `pr-86` Git ref, so it works in a fresh clone. `python3 inventory.py --check`
checks coverage metadata without modifying tracked files.

## December 18, 2026 macOS milestone

| Check | Observed result |
|---|---|
| Lean 4.15 CLI and tests | Help, routing, commands, sBPF model, regression, routing parity, CLI/state and risk parity passed after a clean rebuild with Apple's linker. |
| Lean proof audits | The smoke audit passed; State had 9 audited theorems and ToolPolicy had 12, both with no proof holes and with documented assumptions. |
| Generated migration inventory | Passed independently after regenerating the tracked inventory. |
| Native Lean 4.36 control API | Local health endpoint responded; all 58 Go/Lean HTTP compatibility cases passed. |
| Pinned lean-svm (`d1a0bb6`) | 172 build jobs passed. The 1,264-byte sBPF v3 Counter ELF received lowering, optimization and refinement certificates. |
| Pinned Lean Solana Client (`719b8da`) | All 26 build jobs passed for the `lsc` integration. |

The Counter is an upstream sample, not the SolanaOS runtime or Percolator
engine. These checks neither replace the Go daemon nor attest deployed code.

## Smoke-test results (2026-12-08, historical)

| Check | Observed result |
|---|---|
| `python3 smoke.py --services` | All 14 selected steps pass: foundational build/CLI/tests, eight proof audits, inventory, native service build and HTTP/provider tests |
| Native service compatibility | 58 Go/Lean HTTP comparisons, local upstream fixtures, and 60 concurrent staged writes pass |
| Existing Go binary builds | `solanaos`, `agent-wallet`, `gateway-api`, and `solanaos-control-api` built with Go 1.25.7 |
| MCP package-local install/build | `npm ci --prefix mcp-server --workspaces=false` and the corresponding `npm run build` pass |
| Existing `make build-mcp` | Fails on the duplicate `solanaos-cli` workspace names; the root README documents the package-local workaround |
| Existing UI production build | Passes with `npm ci --prefix ui --workspaces=false && npm run build --prefix ui --workspaces=false` after adding `src/shared/text/reasoning-tags.ts` |
| Pinned `lean-solana-client` | `lsc` builds; this does not establish validator readiness |
| Pinned `lean-svm` Counter compilation | Not validated: initial proof compilation exhausted available memory; a constrained retry failed to create a thread. No Counter ELF is reported as verified |

The legacy autonomous-daemon, credential setup, trading, deployment and hardware
examples are operator workflows, not part of the local smoke runner. The full
Go race suite was interrupted and is not reported as passing. The smoke result
is scoped to the listed checks; it does not claim the entire pre-existing app
or every platform is working.
