import Std

namespace SolanaOS.ToolPolicy

inductive Action where
  | allow | deny | ask
  deriving Repr, BEq, DecidableEq

structure Profile where
  allow : List String := []
  deny : List String := []
  ask : List String := []
  deriving Repr

/-- ECMAScript TrimString whitespace, including BOM but excluding U+0085. -/
def jsSpace (c : Char) : Bool :=
  let n := c.toNat
  [9,10,11,12,13,32,160,5760,8192,8193,8194,8195,8196,8197,8198,
    8199,8200,8201,8202,8232,8233,8239,8287,12288,65279].contains n

def trim (s : String) : String :=
  String.mk ((s.toList.dropWhile jsSpace).reverse.dropWhile jsSpace).reverse

def defaultGroups : List (String × List String) := [
  ("chat", ["chat.send", "chat.history", "chat.abort", "chat.subscribe"]),
  ("sessions", ["sessions.list"]),
  ("gateway", ["health", "config.get", "agent.request", "node.event"]),
  ("device", ["device.status", "device.info", "device.permissions", "device.health",
    "camera.list", "camera.snap", "camera.clip", "location.get", "sms.send",
    "notifications.list", "notifications.actions", "system.notify", "photos.latest",
    "contacts.search", "contacts.add", "calendar.events", "calendar.add",
    "motion.activity", "motion.pedometer"])]

/-- Insertion order and one-level expansion match the TypeScript Set algorithm. -/
def expandToolGroups (tools : List String)
    (groups : List (String × List String) := defaultGroups) : List String :=
  tools.foldl (fun expanded tool =>
    let tool := trim tool
    if tool == "" then expanded else
      let key := if tool.startsWith "group:" then tool.drop 6 else tool
      let members := match groups.find? (fun group => group.1 == key) with
        | some group => group.2
        | none => [tool]
      members.foldl (fun acc member => if acc.contains member then acc else acc ++ [member]) expanded) []

def resolveExpanded (tool : String) (allow deny ask : List String) : Action :=
  if deny.contains tool then .deny
  else if ask.contains tool then .ask
  else if allow.contains tool then .allow
  else .allow

def resolve (tool : String) (profiles : List Profile := []) : Action :=
  resolveExpanded (trim tool)
    (profiles.flatMap (fun p => expandToolGroups p.allow))
    (profiles.flatMap (fun p => expandToolGroups p.deny))
    (profiles.flatMap (fun p => expandToolGroups p.ask))

theorem deny_precedence (tool : String) (allow deny ask : List String)
    (h : tool ∈ deny) : resolveExpanded tool allow deny ask = .deny := by
  simp [resolveExpanded, h]

theorem ask_precedence (tool : String) (allow deny ask : List String)
    (hd : tool ∉ deny) (ha : tool ∈ ask) :
    resolveExpanded tool allow deny ask = .ask := by
  simp [resolveExpanded, hd, ha]

end SolanaOS.ToolPolicy
