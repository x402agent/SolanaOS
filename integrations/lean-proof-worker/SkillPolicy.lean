/-! Candidate policy model for the four LEAN research skills.
    This is not a proof of Markdown, an LLM, or deployed execution.
    Check with the pinned Lean toolchain before reporting any theorem as proved. -/
namespace ClawdSkills

inductive Skill where
  | proofVerification | sandboxCoding | paperTrading | onchainAttestation
  deriving DecidableEq, Repr

inductive Effect where
  | inspect | localProof | sandboxEdit | simulate | unsignedCommitment
  | sign | submit | pay | deploy | disclose
  deriving DecidableEq, Repr

def permits : Skill → Effect → Bool
  | _, .inspect => true
  | .proofVerification, .localProof => true
  | .sandboxCoding, .localProof => true
  | .sandboxCoding, .sandboxEdit => true
  | .paperTrading, .simulate => true
  | .onchainAttestation, .unsignedCommitment => true
  | _, _ => false

theorem no_sign (s : Skill) : permits s .sign = false := by
  cases s <;> rfl

theorem no_submit (s : Skill) : permits s .submit = false := by
  cases s <;> rfl

theorem no_pay (s : Skill) : permits s .pay = false := by
  cases s <;> rfl

theorem no_deploy (s : Skill) : permits s .deploy = false := by
  cases s <;> rfl

theorem no_disclose (s : Skill) : permits s .disclose = false := by
  cases s <;> rfl

theorem paper_only (e : Effect) (h : permits .paperTrading e = true) :
    e = .inspect ∨ e = .simulate := by
  cases e <;> simp_all [permits]

theorem sandbox_only (e : Effect) (h : permits .sandboxCoding e = true) :
    e = .inspect ∨ e = .localProof ∨ e = .sandboxEdit := by
  cases e <;> simp_all [permits]

theorem attestation_unsigned_only (e : Effect)
    (h : permits .onchainAttestation e = true) :
    e = .inspect ∨ e = .unsignedCommitment := by
  cases e <;> simp_all [permits]

theorem proof_local_only (e : Effect)
    (h : permits .proofVerification e = true) :
    e = .inspect ∨ e = .localProof := by
  cases e <;> simp_all [permits]

#print axioms no_sign
#print axioms no_submit
#print axioms no_pay
#print axioms no_deploy
#print axioms no_disclose
#print axioms paper_only
#print axioms sandbox_only
#print axioms attestation_unsigned_only
#print axioms proof_local_only

end ClawdSkills
