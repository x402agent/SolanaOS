# LEAN integration preview

This isolated read-only service exposes the proposed LEAN Agents and SkillHub evidence status. It does not start the SolanaOS daemon, load wallet keys, execute tools, call provers, enable tracing or submit Solana transactions. It links the Guardian, Witness, registry candidate, Son of Anton, Lean Solana client and SkillHub candidate workflows.

Run locally: node integrations/lean-preview/server.mjs. Railway root directory: /integrations/lean-preview, Dockerfile within that directory, health check /health. Do not add credentials. The main SolanaOS runtime integration is pending independently checked proof and authenticated state, with a mandatory effect-boundary gate. The preview makes no live verification claims.

The unified catalog at `/api/lean/catalog` lists version-pinned public component references where available. Missing revision means the artifact is not ready for evidence admission. Existing agents are unassessed; no certification is inherited from identity, integrity anchoring or a provider's self-report. The private skills source is not mirrored in full. This is an integration index, not a vendored copy of the repositories or a complete execution system.

## Certified admission (stage 0)

`/api/lean/certified` is a separate fail-closed view. The admission module denies all candidates until independent kernel checking, artifact binding, runtime refinement review and authenticated finalized chain readback are implemented. No self-reported proof or anchor can admit an item. The research catalog remains discoverable and cannot authorize execution. The Docker build runs the admission regression tests. No positive certification path exists yet.
