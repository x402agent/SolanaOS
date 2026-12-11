import QEDGen.Solana.SBPF.Execute

namespace SolanaOS.SBPFModel

open QEDGen.Solana.SBPF

inductive Outcome where
  | exited (code : Nat)
  | exhausted
  deriving Repr, BEq

/-- Fuel-bounded entry point over the bundled instruction model. Exhaustion
    is distinct from exit(0). This does not load ELF or implement the SVM
    transaction processor, account locks, signatures, or validator consensus. -/
def run (program : Program) (fuel : Nat) : Outcome :=
  let state := execute program (initState Memory.INPUT_START (fun _ => 0)) fuel
  match state.exitCode with
  | some code => .exited code
  | none => .exhausted

theorem zero_fuel (program : Program) : run program 0 = .exhausted := by
  rfl

/-- A halted modeled machine cannot resume, for any remaining fuel. -/
theorem halt_stable (program : Program) (s : State) (fuel code : Nat)
    (h : s.exitCode = some code) : execute program s fuel = s :=
  execute_halted program s fuel code h

end SolanaOS.SBPFModel
