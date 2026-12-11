import SolanaOS.Percolator.Risk

open SolanaOS.Percolator.Risk

private def mode (n : Nat) : SideMode :=
  if n == 0 then .normal else if n == 1 then .drainOnly else .resetPending

private def result [ToString α] : Except String α → String
  | .ok value => toString value
  | .error message => "error:" ++ message

private def row (s : String) : Except String String := do
  let words := (s.trim.splitOn " ").filter (· != "")
  if words.length != 28 then throw "expected 28 fields"
  let fields ← words.mapM fun word => match word.toInt? with
    | some value => Except.ok value
    | none => Except.error "invalid integer"
  let n := fun i => (fields[i]!).toNat
  let z := fun i => fields[i]!
  let m : Market := ⟨n 0, n 1, n 2, n 3, n 4, n 5, n 6, n 7, n 8, n 9,
    mode (n 10), mode (n 11), n 12, n 13, n 14, n 15⟩
  let a : Account := ⟨n 16, z 17, n 18, z 19, z 20, n 21, n 22⟩
  let h := haircutRatio m
  let oi := bilateralOiAfter m (z 24) (z 25) (z 26) (z 27)
  let oiResult := match oi with
    | .ok (long, short) => s!"{long},{short}"
    | .error error => "error:" ++ error
  let gate := match checkSideModeForTrade m (z 24) (z 25) (z 26) (z 27) with
    | .ok _ => "ok"
    | .error error => "error:" ++ error
  return String.intercalate " " [toString h.1, toString h.2, toString (releasedPos a),
    toString (effectiveMaturedPnl m a),
    toString (equityMaintenanceRaw a), toString (equityMaintenanceNet a),
    toString (equityInitialRaw m a), toString (equityInitialNet m a),
    result (effectivePosition m a), result (aboveMaintenance m a (n 23)),
    result (aboveInitial m a (n 23)), toString (checkConservation m), oiResult, gate]

def main : IO UInt32 := do
  let stdin ← IO.getStdin
  let stdout ← IO.getStdout
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    match row line with
    | .ok output => stdout.putStrLn output
    | .error message =>
      IO.eprintln message
      return 1
  return 0
