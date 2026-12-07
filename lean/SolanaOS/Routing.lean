import Std

namespace SolanaOS.Routing

/-- Go unicode.IsSpace, used by strings.TrimSpace; deliberately not Lean's
    narrower default whitespace predicate. -/
def goSpace (c : Char) : Bool :=
  let n := c.toNat
  (9 ≤ n && n ≤ 13) || [32, 133, 160, 5760, 8192, 8193, 8194, 8195,
    8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288].contains n

def trim (s : String) : String :=
  String.mk ((s.toList.dropWhile goSpace).reverse.dropWhile goSpace).reverse

def buildSessionKey (agent channel peer : String) : String :=
  let parts := [agent, channel, peer].filter (fun s => trim s != "")
  if parts.isEmpty then "main" else String.intercalate ":" parts

def buildAgentMainSessionKey (agent : String) : String :=
  let agent := trim agent
  (if agent == "" then "default" else agent) ++ ":main"

structure SessionKeyParts where
  agentID : String := ""
  kind : String := "chat"
  label : String := "main"
  deriving Repr, BEq, DecidableEq

def parseSessionKey (key : String) : SessionKeyParts :=
  let key := trim key
  if key == "" then {} else
    match key.splitOn ":" with
    | [] => {}
    | [label] => { label }
    | [agentID, label] => { agentID, label }
    | agentID :: kind :: labels => { agentID, kind, label := String.intercalate ":" labels }

def buildSessionKeyParts (p : SessionKeyParts) : String :=
  let kind := if trim p.kind == "" then "chat" else trim p.kind
  let label := if trim p.label == "" then "main" else trim p.label
  if trim p.agentID == "" then kind ++ ":" ++ label
  else p.agentID ++ ":" ++ kind ++ ":" ++ label

def parseAgentSessionKey (key : String) : String × String :=
  let key := trim key
  match key.splitOn ":" with
  | [] => ("", key)
  | [_] => ("", key)
  | agent :: rest => (agent, String.intercalate ":" rest)

def formatSessionKey (key : String) : String :=
  let p := parseSessionKey key
  if p.agentID == "" then p.kind ++ "/" ++ p.label
  else p.agentID ++ "/" ++ p.kind ++ "/" ++ p.label

def isSubagentSessionKey (key : String) : Bool :=
  let p := parseSessionKey key
  p.agentID != "" && p.agentID != "default"

structure RouteInput where
  channel : String := ""
  accountID : String := ""
  peer : String := ""
  parentPeer : String := ""
  guildID : String := ""
  teamID : String := ""
  deriving Repr

structure RouteRule where
  agentID : String := ""
  channel : String := ""
  peerKind : String := ""
  peerID : String := ""
  deriving Repr

structure ResolvedRoute where
  agentID : String
  sessionKey : String
  channel : String
  matchedBy : String
  deriving Repr, BEq

structure Router where
  rules : List RouteRule := []
  fallback : String
  deriving Repr

def Router.addRule (r : Router) (rule : RouteRule) : Router :=
  { r with rules := r.rules ++ [rule] }

/-- Preserve Go's first channel match; peer rules are currently ignored. -/
def Router.resolve (r : Router) (input : RouteInput) : ResolvedRoute :=
  match r.rules.find? (fun rule => rule.channel != "" && rule.channel == input.channel) with
  | some rule => ⟨rule.agentID, buildSessionKey rule.agentID input.channel input.peer,
      input.channel, "channel"⟩
  | none => ⟨r.fallback, buildSessionKey r.fallback input.channel input.peer,
      input.channel, "default"⟩

theorem resolve_preserves_channel (r : Router) (i : RouteInput) :
    (r.resolve i).channel = i.channel := by
  simp only [Router.resolve]
  split <;> rfl

theorem empty_router_fallback (fallback : String) (i : RouteInput) :
    (({ fallback } : Router).resolve i).agentID = fallback := by
  rfl

end SolanaOS.Routing
