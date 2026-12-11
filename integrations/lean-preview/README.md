# LEAN integration preview

This isolated read-only service exposes the proposed LEAN Agents and SkillHub evidence status. It does not start the SolanaOS daemon, load wallet keys, execute tools, call provers, enable tracing or submit Solana transactions. It links the Guardian, Witness, registry candidate, Son of Anton, Lean Solana client and SkillHub candidate workflows.

Run locally: node integrations/lean-preview/server.mjs. Railway root directory: /integrations/lean-preview, Dockerfile within that directory, health check /health. Do not add credentials. The main SolanaOS runtime integration is pending independently checked proof and authenticated state, with a mandatory effect-boundary gate. The preview makes no live verification claims.
