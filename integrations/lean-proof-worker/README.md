# Fixed LEAN proof worker

This isolated worker runs the reviewed public SkillPolicy.lean fixture at build time with Lean 4.34.0 and the pinned CLAWD lean-prover verifier. It requires all nine named theorems, rejects native evaluation, holes and unauthorized axioms, and emits a model-only report. No user input, external model, wallet, proof submission, secrets or public endpoint is needed. The worker is not an arbitrary proof server and does not certify the skill or release Guardian. The toolchain installer is fetched upstream at build time; reproducible supply-chain pinning remains a separate hardening step. Deployment success and report contents must be checked before claiming kernel success.

Railway root: /integrations/lean-proof-worker; Dockerfile: Dockerfile; health: /health; private report: /report. Keep public domains disabled.

The worker is a minimal Lake project with a committed lean-toolchain file and explicit ELAN_TOOLCHAIN. The checker refuses mismatched fixture bytes, toolchain identifiers and reported kernel versions. Both direct Lean and the CLAWD verifier must pass; a stable-version verdict cannot substitute.
