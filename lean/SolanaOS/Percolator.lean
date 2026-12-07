import Std

namespace SolanaOS.Percolator

/-- Initial port of the helpers in the bundled Percolator risk engine.
    Natural inputs must be within the source word size. Errors replace Rust
    panics; this is an explicit API change, not a full risk-engine port. -/
def checkedWord (bits value : Nat) : Except String Nat :=
  if value < 2 ^ bits then .ok value else .error "overflow"

abbrev Word128 := Fin (2 ^ 128)

def addU128 (a b : Word128) : Except String Nat :=
  checkedWord 128 (a.val + b.val)

def subU128 (a b : Word128) : Except String Nat :=
  if b.val ≤ a.val then .ok (a.val - b.val) else .error "underflow"

def mulU128 (a b : Word128) : Except String Nat :=
  checkedWord 128 (a.val * b.val)

inductive Side where
  | long | short
  deriving Repr, BEq, DecidableEq

def sideOf (position : Int) : Option Side :=
  if position == 0 then none else if position > 0 then some .long else some .short

def oppositeSide : Side → Side
  | .long => .short
  | .short => .long

def clampPositive (position : Int) : Nat := position.toNat

/-- Checked U256 mul/div with an unbounded exact intermediate. -/
def mulDiv (ceil : Bool) (a b d : Nat) : Except String Nat := do
  let _ ← checkedWord 256 a
  let _ ← checkedWord 256 b
  let _ ← checkedWord 256 d
  if d == 0 then .error "zero denominator" else
    let q := a * b / d
    checkedWord 256 (q + if ceil && a * b % d != 0 then 1 else 0)

theorem opposite_involution (s : Side) : oppositeSide (oppositeSide s) = s := by
  cases s <;> rfl

theorem checkedWord_bound {bits value : Nat} (h : checkedWord bits value = .ok value) :
    value < 2 ^ bits := by
  unfold checkedWord at h
  split at h
  · assumption
  · contradiction

/-- Exact quotient/remainder conservation, not whole-engine conservation. -/
theorem product_decomposition (a b d : Nat) :
    a * b % d + d * (a * b / d) = a * b := Nat.mod_add_div _ _

end SolanaOS.Percolator
