import SolanaOS

open SolanaOS.Routing SolanaOS.Percolator

instance : BEq (Except String Nat) where
  beq a b := match a, b with
    | .ok x, .ok y => x == y
    | .error x, .error y => x == y
    | _, _ => false

def check (name : String) (ok : Bool) : IO Unit :=
  unless ok do throw (IO.userError name)

def main : IO Unit := do
  check "preserve nonempty original whitespace" (buildSessionKey " a " "" "p" == " a :p")
  check "Go Unicode whitespace" (buildSessionKey "\u00a0" "\u0085" "\u2007" == "main")
  check "empty main key" (buildAgentMainSessionKey " " == "default:main")
  check "two components retain Go interpretation"
    (parseSessionKey "chat:main" == ⟨"chat", "chat", "main"⟩)
  check "colon label" (parseSessionKey "a:k:x:y" == ⟨"a", "k", "x:y"⟩)
  check "first colon only" (parseAgentSessionKey " a:x:y " == ("a", "x:y"))
  check "format" (formatSessionKey "a:k:x:y" == "a/k/x:y")
  check "subagent" (isSubagentSessionKey "a:main" && !isSubagentSessionKey "default:main")
  let r : Router := { fallback := "fallback", rules :=
    [{ agentID := "ignored", peerID := "p" },
     { agentID := "first", channel := "c" }, { agentID := "second", channel := "c" }] }
  check "first channel wins" ((r.resolve {channel := "c", peer := "p"}).agentID == "first")
  check "peer rule ignored" ((r.resolve {peer := "p"}).agentID == "fallback")
  check "floor" (mulDiv false 7 5 3 == .ok 11)
  check "ceil" (mulDiv true 7 5 3 == .ok 12)
  check "division by zero" (mulDiv false 7 5 0 == .error "zero denominator")
  check "overflow" (mulDiv false (2^256-1) 2 1 == .error "overflow")
  check "word bounds" (checkedWord 128 (2^128) == .error "overflow")
  check "underflow" (subU128 0 1 == .error "underflow")
  check "side" (sideOf (-1) == some .short && sideOf 0 == none)
  check "sBPF exit" (SolanaOS.SBPFModel.run #[.mov64 .r0 (.imm 42), .exit] 2 == .exited 42)
  check "sBPF exhaustion" (SolanaOS.SBPFModel.run #[.exit] 0 == .exhausted)
  let token : SolanaOS.Auth.Token := ⟨"old", "test-placeholder", some 100, []⟩
  check "expiry strictly after" (!token.isExpired 100 && token.isExpired 101)
  let store := SolanaOS.Auth.set [] "provider" token
  check "set overrides provider" ((SolanaOS.Auth.get store "provider").map (·.provider) == some "provider")
  check "get expired token" ((SolanaOS.Auth.getValid store "provider" 101).isNone)
  check "delete token" ((SolanaOS.Auth.get (SolanaOS.Auth.delete store "provider") "provider").isNone)
  let state : SolanaOS.State.AgentState := ⟨"telegram", "123"⟩
  check "state JSON roundtrip" (match SolanaOS.State.AgentState.fromJson state.toJson with
    | .ok decoded => decoded == state | .error _ => false)
  check "state missing fields" (match SolanaOS.State.AgentState.fromJson (Lean.Json.mkObj []) state with
    | .ok decoded => decoded == state | .error _ => false)
  check "state malformed field" (match SolanaOS.State.AgentState.fromJson
    (Lean.Json.mkObj [("last_channel", Lean.toJson (42 : Nat))]) with
    | .ok _ => false | .error _ => true)
  check "deny before ask" (SolanaOS.ToolPolicy.resolve " chat.send "
    [{ allow := ["chat"], ask := ["chat.send"], deny := ["group:chat"] }] == .deny)
  check "ask before allow" (SolanaOS.ToolPolicy.resolve "chat.send"
    [{ allow := ["chat"], ask := ["chat.send"] }] == .ask)
  check "unknown tool allowed" (SolanaOS.ToolPolicy.resolve "unlisted" == .allow)
  check "JS trim differs from Go" (SolanaOS.ToolPolicy.trim "\u0085" == "\u0085" &&
    SolanaOS.ToolPolicy.trim "\uFEFF" == "")
  check "group insertion order" (SolanaOS.ToolPolicy.expandToolGroups [" a ", "a", "", "group:custom"]
    [("custom", ["a", "b"])] == ["a", "b"])
  let commands := SolanaOS.Commands.create SolanaOS.Commands.builtins
  check "builtin alias" ((SolanaOS.Commands.get commands "h").map (·.name) == some "help")
  check "unique command list" ((SolanaOS.Commands.list commands).length == 52)
  let commands := SolanaOS.Commands.register commands
    { name := "help", description := "replacement", aliases := ["start"] }
  check "alias collision replaces existing command" ((SolanaOS.Commands.get commands "start").map
    (·.description) == some "replacement")
  check "unregistered old alias remains" ((SolanaOS.Commands.get commands "h").map
    (·.description) == some "Show the clean command map")
  check "unknown command absent" ((SolanaOS.Commands.get commands "unknown").isNone)
  IO.println "36 regression checks passed"
