import Lean

namespace SolanaOS.State

structure AgentState where
  lastChannel : String := ""
  lastChatID : String := ""
  deriving Repr, BEq, DecidableEq

def AgentState.toJson (s : AgentState) : Lean.Json :=
  Lean.Json.mkObj [("last_channel", Lean.toJson s.lastChannel),
    ("last_chat_id", Lean.toJson s.lastChatID)]

/-- Missing fields preserve the existing value, matching unmarshalling into
    an existing Go struct. Malformed fields fail explicitly. -/
def AgentState.fromJson (json : Lean.Json) (initial : AgentState := {}) : Except String AgentState := do
  let _ ← json.getObj?
  let channel ← match json.getObjValD "last_channel" with
    | .null => pure initial.lastChannel
    | value => value.getStr?
  let chat ← match json.getObjValD "last_chat_id" with
    | .null => pure initial.lastChatID
    | value => value.getStr?
  return ⟨channel, chat⟩

def AgentState.setLastChannel (s : AgentState) (channel : String) : AgentState :=
  { s with lastChannel := channel }

def AgentState.setLastChatID (s : AgentState) (chatID : String) : AgentState :=
  { s with lastChatID := chatID }

/-- Serialized single-writer adapter. Concurrent processes require a host lock.
    Rename gives atomic replacement on the same filesystem, not fsync durability. -/
def save (path : System.FilePath) (state : AgentState) : IO Unit := do
  let tmp : System.FilePath := path.toString ++ ".tmp"
  IO.FS.writeFile tmp state.toJson.pretty
  IO.FS.rename tmp path

def load (path : System.FilePath) : IO (Except String AgentState) := do
  let contents ← IO.FS.readFile path
  return Lean.Json.parse contents >>= fun json => AgentState.fromJson json

theorem channel_update_preserves_chat (s : AgentState) (channel : String) :
    (s.setLastChannel channel).lastChatID = s.lastChatID := rfl

theorem chat_update_preserves_channel (s : AgentState) (chat : String) :
    (s.setLastChatID chat).lastChannel = s.lastChannel := rfl

theorem updates_commute (s : AgentState) (channel chat : String) :
    (s.setLastChannel channel).setLastChatID chat =
    (s.setLastChatID chat).setLastChannel channel := rfl

end SolanaOS.State
