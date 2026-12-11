// Certification admission stage 0: no independent verifier or finalized
// attestation reader is installed. Never trust artifact-supplied status.
export function assessAdmission(_candidate) {
  return {
    admitted: false,
    reasons: ["independent_verifier_unavailable", "finalized_attestation_verifier_unavailable"]
  };
}

// Keep the research catalog separate. No input may grant certification.
export function certifiedCatalog(candidates) {
  if (!Array.isArray(candidates)) throw new TypeError("Expected candidate array");
  const items = candidates.filter(candidate => assessAdmission(candidate).admitted === true);
  return {
    schema: "clawd.lean-certified-catalog.v1",
    mode: "fail-closed",
    certificationEnabled: false,
    authorizesExecution: false,
    candidateCount: candidates.length,
    certifiedCount: items.length,
    items
  };
}
