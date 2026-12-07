import Lake
open Lake DSL

package solanaos

require qedgenSupport from "../skills/qedgen/lean_solana"

@[default_target]
lean_lib SolanaOS

lean_exe solanaosLean where
  root := `Main

lean_exe tests where
  root := `Tests

lean_exe parity where
  root := `Parity

lean_exe riskOracle where
  root := `RiskOracle
