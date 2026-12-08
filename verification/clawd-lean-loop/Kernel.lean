namespace Clawd

inductive Phase where
  | sense | think | check | record | beach
  deriving DecidableEq, Repr

inductive Policy where
  | proofResearch | externalAction
  deriving DecidableEq, Repr

/-- Only the trusted local checker adapter may report a verdict.
    This model proves what the loop does with that verdict, not adapter integrity. -/
inductive Event where
  | observe | propose (policy : Policy) | verdict (passed : Bool) | other
  deriving DecidableEq, Repr

def step (state : Phase) (event : Event) : Phase :=
  match state, event with
  | .sense, .observe => .think
  | .think, .propose .proofResearch => .check
  | .check, .verdict true => .record
  | _, _ => .beach

def run (events : List Event) : Phase :=
  events.foldl step .sense

theorem record_requires_pass (s : Phase) (e : Event) :
    step s e = .record → s = .check ∧ e = .verdict true := by
  cases s <;> cases e <;> simp [step]
  all_goals rename_i v <;> cases v <;> simp

theorem external_action_blocked (s : Phase) :
    step s (.propose .externalAction) = .beach := by
  cases s <;> rfl

theorem failed_check_beaches : step .check (.verdict false) = .beach := rfl

theorem beach_absorbing (e : Event) : step .beach e = .beach := by
  cases e <;> rfl

theorem fixture_success :
    run [.observe, .propose .proofResearch, .verdict true] = .record := rfl

theorem fixture_reject :
    run [.observe, .propose .externalAction, .verdict true] = .beach := rfl

end Clawd

#print axioms Clawd.record_requires_pass
#print axioms Clawd.external_action_blocked
#print axioms Clawd.failed_check_beaches
#print axioms Clawd.beach_absorbing
#print axioms Clawd.fixture_success
#print axioms Clawd.fixture_reject

def main (args : List String) : IO UInt32 := do
  let verdict ← match args with
    | ["pass"] => pure (Clawd.Event.verdict true)
    | ["fail"] => pure (Clawd.Event.verdict false)
    | ["external"] => pure (Clawd.Event.propose .externalAction)
    | _ => throw (IO.userError "Expected a trusted fixture verdict")
  let events := match verdict with
    | .propose .externalAction => [.observe, verdict]
    | _ => [.observe, .propose .proofResearch, verdict]
  match Clawd.run events with
  | .record => IO.println "RECORD"; return 0
  | _ => IO.println "BEACH"; return 0
