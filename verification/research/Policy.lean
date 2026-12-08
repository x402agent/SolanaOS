import Lean
set_option autoImplicit false

namespace SolanaOS.Research

structure Evidence where
  realReplay : Bool
  improved : Bool
  complete : Bool
  allRequiredProved : Bool
  kernelChecked : Bool
  artifactBound : Bool
  deriving Repr

def mayPromote (e : Evidence) : Bool :=
  e.realReplay && e.improved && e.complete && e.allRequiredProved &&
    e.kernelChecked && e.artifactBound

theorem promotion_requires_real_replay (e : Evidence)
    (h : mayPromote e = true) : e.realReplay = true := by
  cases e with
  | mk r i c p k a =>
    cases r <;> simp_all [mayPromote]

theorem promotion_requires_kernel (e : Evidence)
    (h : mayPromote e = true) : e.kernelChecked = true := by
  cases e with
  | mk r i c p k a =>
    cases k <;> simp_all [mayPromote, Bool.and_false]

theorem promotion_requires_binding (e : Evidence)
    (h : mayPromote e = true) : e.artifactBound = true := by
  cases e with
  | mk r i c p k a =>
    cases a <;> simp_all [mayPromote]

theorem promotion_requires_complete (e : Evidence)
    (h : mayPromote e = true) : e.complete = true := by
  cases e with
  | mk r i c p k a =>
    cases c <;> simp_all [mayPromote, Bool.and_false]

end SolanaOS.Research

#print axioms SolanaOS.Research.promotion_requires_real_replay
#print axioms SolanaOS.Research.promotion_requires_kernel
#print axioms SolanaOS.Research.promotion_requires_binding
#print axioms SolanaOS.Research.promotion_requires_complete
