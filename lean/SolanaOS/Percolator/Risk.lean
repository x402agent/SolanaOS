import SolanaOS.Percolator

namespace SolanaOS.Percolator.Risk

/-! Executable port of the read-only risk calculations in Percolator v11.26.
`Market` and `Account` are projections of the Rust structs, not slab/ABI layouts.
Inputs originate in the Rust u128/i128/u64 domains; the projections deliberately
use exact Nat/Int math and preserve checked overflow at arithmetic boundaries.
No settlement, trade execution, or account persistence is implied. -/

structure Account where
  capital : Nat := 0
  pnl : Int := 0
  reservedPnl : Nat := 0
  feeCredits : Int := 0
  positionBasisQ : Int := 0
  adlABasis : Nat := 1000000
  adlEpochSnap : Nat := 0
  deriving Repr

inductive SideMode where
  | normal | drainOnly | resetPending
  deriving Repr, BEq, DecidableEq

structure Market where
  vault : Nat := 0
  insurance : Nat := 0
  capitalTotal : Nat := 0
  maturedPnlTotal : Nat := 0
  adlMultLong : Nat := 1000000
  adlMultShort : Nat := 1000000
  epochLong : Nat := 0
  epochShort : Nat := 0
  oiLong : Nat := 0
  oiShort : Nat := 0
  modeLong : SideMode := .normal
  modeShort : SideMode := .normal
  maintenanceBps : Nat := 500
  initialBps : Nat := 1000
  minMaintenance : Nat := 1
  minInitial : Nat := 2
  deriving Repr

def maxI128 : Int := 2^127 - 1
def minI128 : Int := -(2^127)

def projectI128 (value : Int) : Int :=
  if value < minI128 then minI128 + 1 else min maxI128 value

def feeDebt (credits : Int) : Nat := (-credits).toNat

def releasedPos (account : Account) : Nat := account.pnl.toNat - account.reservedPnl

def haircutRatio (m : Market) : Nat × Nat :=
  if m.maturedPnlTotal == 0 then (1, 1) else
    let senior := m.capitalTotal + m.insurance
    let residual := if senior < 2^128 then m.vault - senior else 0
    (min residual m.maturedPnlTotal, m.maturedPnlTotal)

def effectiveMaturedPnl (m : Market) (a : Account) : Nat :=
  let (num, den) := haircutRatio m
  if den == 0 then releasedPos a else releasedPos a * num / den

def equityMaintenanceWide (a : Account) : Int :=
  (a.capital : Int) + a.pnl - (feeDebt a.feeCredits : Int)

def equityMaintenanceRaw (a : Account) : Int := projectI128 (equityMaintenanceWide a)

def equityMaintenanceNet (a : Account) : Int := max 0 (equityMaintenanceRaw a)

def equityInitialRaw (m : Market) (a : Account) : Int :=
  projectI128 ((a.capital : Int) + min a.pnl 0 + (effectiveMaturedPnl m a : Int) -
    (feeDebt a.feeCredits : Int))

def equityInitialNet (m : Market) (a : Account) : Int := max 0 (equityInitialRaw m a)

def effectivePosition (m : Market) (a : Account) : Except String Int := do
  if a.positionBasisQ == 0 then return 0
  let epoch := if a.positionBasisQ > 0 then m.epochLong else m.epochShort
  if a.adlEpochSnap != epoch || a.adlABasis == 0 then return 0
  let mult := if a.positionBasisQ > 0 then m.adlMultLong else m.adlMultShort
  let product ← checkedWord 128 (a.positionBasisQ.natAbs * mult)
  let effectiveAbs := product / a.adlABasis
  if effectiveAbs > maxI128.toNat then throw "overflow"
  return if a.positionBasisQ < 0 then -(effectiveAbs : Int) else (effectiveAbs : Int)

def notional (position : Int) (oraclePrice : Nat) : Except String Nat := do
  let product ← checkedWord 128 (position.natAbs * oraclePrice)
  return product / 1000000

def marginRequirement (position : Int) (price bps floor : Nat) : Except String Int := do
  let not ← notional position price
  let product ← checkedWord 128 (not * bps)
  let proportional := product / 10000
  return min maxI128 (max proportional floor : Nat)

def aboveMaintenance (m : Market) (a : Account) (price : Nat) : Except String Bool := do
  let position ← effectivePosition m a
  let eq := equityMaintenanceNet a
  if position == 0 then return eq > 0
  let required ← marginRequirement position price m.maintenanceBps m.minMaintenance
  return eq > required

def aboveInitial (m : Market) (a : Account) (price : Nat) : Except String Bool := do
  let position ← effectivePosition m a
  let eq := equityInitialRaw m a
  if position == 0 then return eq ≥ 0
  let required ← marginRequirement position price m.initialBps m.minInitial
  return eq ≥ required

def checkConservation (m : Market) : Bool :=
  let senior := m.capitalTotal + m.insurance
  senior < 2^128 && m.vault ≥ senior

def oiLongComponent (position : Int) : Nat := position.toNat

def oiShortComponent (position : Int) : Nat := (-position).toNat

private def updateSideOi (before oldA oldB newA newB : Nat) : Except String Nat := do
  if oldA > before then throw "CorruptState"
  let remaining := before - oldA
  if oldB > remaining then throw "CorruptState"
  let first := remaining - oldB + newA
  if first ≥ 2^128 then throw "Overflow"
  let result := first + newB
  if result ≥ 2^128 then throw "Overflow"
  return result

def bilateralOiAfter (m : Market) (oldA newA oldB newB : Int) : Except String (Nat × Nat) := do
  let long ← updateSideOi m.oiLong (oiLongComponent oldA) (oiLongComponent oldB)
    (oiLongComponent newA) (oiLongComponent newB)
  let short ← updateSideOi m.oiShort (oiShortComponent oldA) (oiShortComponent oldB)
    (oiShortComponent newA) (oiShortComponent newB)
  return (long, short)

def checkSideModeForTrade (m : Market) (oldA newA oldB newB : Int) : Except String Unit := do
  let (long, short) ← bilateralOiAfter m oldA newA oldB newB
  if (m.modeLong != .normal && long > m.oiLong) ||
      (m.modeShort != .normal && short > m.oiShort) then throw "SideBlocked"

/-- Haircut numerator cannot exceed its denominator, including empty-market sentinel. -/
theorem haircut_bounded (m : Market) : (haircutRatio m).1 ≤ (haircutRatio m).2 := by
  unfold haircutRatio
  split
  · exact Nat.le_refl 1
  · exact Nat.min_le_right _ _

theorem maintenance_net_nonnegative (a : Account) : 0 ≤ equityMaintenanceNet a :=
  by unfold equityMaintenanceNet; omega

theorem initial_net_nonnegative (m : Market) (a : Account) : 0 ≤ equityInitialNet m a :=
  by unfold equityInitialNet; omega

theorem no_positive_pnl_released (a : Account) (h : a.pnl ≤ 0) : releasedPos a = 0 := by
  unfold releasedPos
  omega

end SolanaOS.Percolator.Risk
