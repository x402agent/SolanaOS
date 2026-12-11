import SolanaOS

private def readState (path : System.FilePath) : IO SolanaOS.State.AgentState := do
  match ← SolanaOS.State.load path with
  | .ok state => return state
  | .error error => throw (IO.userError error)

def main (args : List String) : IO UInt32 := do
  match args with
  | ["commands"] =>
    IO.println (Lean.toJson (SolanaOS.Commands.builtins.map SolanaOS.Commands.Definition.toJson)).pretty
  | ["route", agent, channel, peer] =>
    IO.println (SolanaOS.Routing.buildSessionKey agent channel peer)
  | ["state-read", path] =>
    IO.println (← readState path).toJson.pretty
  | ["state-set-channel", path, channel] =>
    let state ← readState path
    SolanaOS.State.save path (state.setLastChannel channel)
  | ["state-set-chat", path, chat] =>
    let state ← readState path
    SolanaOS.State.save path (state.setLastChatID chat)
  | ["sbpf-demo"] =>
    IO.println (repr (SolanaOS.SBPFModel.run #[.mov64 .r0 (.imm 42), .exit] 2))
  | [] | ["--help"] =>
    IO.println "SolanaOS Lean migration CLI\n  commands\n  route <agent> <channel> <peer>\n  state-read <existing-json-file>\n  state-set-channel <existing-json-file> <channel>\n  state-set-chat <existing-json-file> <chat-id>\n  sbpf-demo"
  | _ =>
    IO.eprintln "Unknown command; use --help"
    return 1
  return 0
