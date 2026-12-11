import Lean
import SolanaOS.Routing
open SolanaOS.Routing

def main : IO Unit := do
  let values := ["", " ", "a", " a ", "a:b", "\u0085", "\u00a0", "\u2007"]
  for a in values do
    for b in values do
      for c in values do
        let key := buildSessionKey a b c
        let p := parseSessionKey key
        let pair := parseAgentSessionKey key
        let row := [key, buildAgentMainSessionKey a, p.agentID, p.kind, p.label,
          buildSessionKeyParts ⟨a,b,c⟩, pair.1, pair.2, formatSessionKey key,
          if isSubagentSessionKey key then "true" else "false"]
        IO.println (Lean.toJson row).compress
