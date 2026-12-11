import Lean.Data.Json
import Std.Time

namespace ControlApi
open Lean
open Std.Time

def str (v : String) : Json := toJson v
def obj := Json.mkObj
def field (v : Json) (key : String) : Json := v.getObjValD key
def text (v : Json) (key : String) : String := ((field v key).getStr?).toOption.getD ""
def array (v : Json) (key : String) : Array Json := ((field v key).getArr?).toOption.getD #[]
def goSpace (c : Char) : Bool :=
  let n := c.toNat
  (9 ≤ n && n ≤ 13) || [32,133,160,5760,8192,8193,8194,8195,8196,
    8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288].contains n

def trim (v : String) : String :=
  String.ofList ((v.toList.dropWhile goSpace).reverse.dropWhile goSpace).reverse

def timestamp (value : String) : Except String Std.Time.DateTime := do
  match value.splitOn "." with
  | [base,rest] =>
    let digits := rest.toList.takeWhile Char.isDigit
    if digits.isEmpty then throw "invalid before timestamp"
    let fraction := String.ofList ((digits ++ List.replicate 9 '0').take 9)
    let zone := (rest.drop digits.length).toString
    let fmt : Std.Time.GenericFormat .any := datespec("uuuu-MM-dd'T'HH:mm:ss.SSSSSSSSSXXX")
    fmt.parse (base ++ "." ++ fraction ++ zone)
  | [_] => Std.Time.DateTime.fromISO8601String value
  | _ => throw "invalid before timestamp"

def fallback (value default : String) : String := if value == "" then default else value

def success (data : Json) : Json := obj [("success", toJson true), ("data", data)]
def failure (message : String) : Json := obj [("success", toJson false), ("error", str message)]

structure Reply where
  status : Nat := 200
  body : Json

structure State where
  threads : Array Json := #[]
  intents : Array Json := #[]
  rooms : Array Json := #[]
  messages : Array Json := #[]

structure Context where
  now : String
  uid : String
  config : Json

 def users : Array Json := #[
  obj [("id", str "user-seeker"), ("username", str "seeker")],
  obj [("id", str "user-grok"), ("username", str "grok.vision")],
  obj [("id", str "user-nano"), ("username", str "nano.sol")],
  obj [("id", str "user-pump"), ("username", str "pump.ops")]]

def user (id : String) : Option Json := users.find? (fun u => text u "id" == id)

def participants (ids : Array String) (admin : String) : Json :=
  toJson (ids.filterMap fun id => (user id).map fun u =>
    obj [("user", u), ("isAdmin", toJson (id == admin))])

def participantIds (room : Json) : Array String :=
  (array room "participants").map (fun p => text (field p "user") "id")

def roomFor (room : Json) (viewer : String) : Json :=
  room.setObjVal! "participants" (participants (participantIds room) viewer)

def initial (now : String) (seedUid : String) : State := Id.run do
  let seeded := fun id author headline body kind => obj [
    ("id", str id), ("author", str author), ("headline", str headline), ("body", str body),
    ("kind", str kind), ("stats", str "seeded"), ("createdAt", str now)]
  let message := obj [("id", str ("msg-"++seedUid)), ("chatRoomId", str "chat-global"),
    ("sender", (user "user-grok").get!),
    ("content", str "Global chat is ready for Grok commentary, feed cross-posts, and wallet-aware coordination."),
    ("isDeleted", toJson false), ("createdAt", str now), ("updatedAt", str now)]
  let room := obj [("id", str "chat-global"), ("type", str "global"),
    ("name", str "Global Community"), ("isActive", toJson true),
    ("participants", participants #["user-seeker", "user-grok", "user-nano"] "user-seeker"),
    ("lastMessage", message), ("unreadCount", toJson (0 : Nat)),
    ("createdAt", str now), ("updatedAt", str now)]
  let thread1 := seeded "thread-1" "nano.sol" "Seeker launch watch"
    "Pump.fun, Token Mill, and Grok vision can share one control surface once the app is backed by a single server API." "market"
  let thread2 := seeded "thread-2" "grok.vision" "Vision remains additive"
    "OpenRouter live camera commentary stays available as its own feature and does not get disabled by Solana trading or social surfaces." "quote"
  return { threads := #[thread1, thread2], rooms := #[room], messages := #[message] }

/-- Strict typed fields, including Go's null-to-zero behavior. -/
def decode (body : Json) (schema : List (String × String)) : Except String Unit := do
  let fields ← body.getObj?
  for (key, value) in fields.toList do
    let some (_, kind) := schema.find? (fun entry => entry.1 == key)
      | throw s!"json: unknown field \"{key}\""
    if value == .null then continue
    match kind with
    | "string" => discard value.getStr?
    | "number" =>
      let number ← value.getNum?
      if !number.toFloat.isFinite then throw "number outside float64 range"
    | "integer" =>
      let number ← value.getInt?
      if number < -(2^63 : Int) || number ≥ (2^63 : Int) then throw "integer outside int64 range"
    | "strings" =>
      let values ← value.getArr?
      for item in values do discard item.getStr?
    | "object" => discard value.getObj?
    | _ => throw "invalid schema"

def need (condition : Bool) (message : String) : Except String Unit :=
  if condition then .ok () else .error message

def stage (state : State) (ctx : Context) (kind summary : String) (payload : Json) : State × Reply :=
  let intent := obj [("id", str s!"{kind}-{state.intents.size+1}"), ("kind", str kind),
    ("status", str "staged"), ("summary", str summary), ("payload", payload), ("createdAt", str ctx.now)]
  ({state with intents := #[intent] ++ state.intents}, ⟨202, success intent⟩)

/-- Local chat and thread handlers return errors without modifying state. -/
def handleLocal (state : State) (ctx : Context) (method : String) (path : List String)
    (query : String → String) (body : Json) : Except String (State × Reply) := do
  let okay := fun data => (state, Reply.mk 200 (success data))
  match method, path with
  | "GET", ["health"] => return okay (obj [("status", str "healthy")])
  | "GET", ["api","control","status"] => return okay (obj [
      ("service", str "solanaos-control-api"), ("openRouter",ctx.config),
      ("threadCount",toJson state.threads.size), ("stagedIntentCount",toJson state.intents.size),
      ("features",toJson (["chat.rooms","chat.messages","threads","trade.quote","trade.stage",
        "pumpfun.stage","tokenmill.stage","openrouter.vision"] : List String))])
  | "GET", ["api","control","openrouter","config"] => return okay ctx.config
  | "GET", ["api","control","threads"] => return okay (toJson state.threads)
  | "GET", ["api","control","intents"] => return okay (toJson state.intents)
  | "POST", ["api","control","threads"] =>
    decode body [("author","string"),("headline","string"),("body","string"),("kind","string"),("stats","string")]
    need (!(trim (text body "headline")).isEmpty && !(trim (text body "body")).isEmpty) "headline and body are required"
    let item := obj [("id",str s!"thread-{state.threads.size+1}"),
      ("author",str (fallback (text body "author") "anonymous")),
      ("headline",field body "headline"),("body",field body "body"),
      ("kind",str (fallback (text body "kind") "thread")),
      ("stats",str (fallback (text body "stats") "just now")),("createdAt",str ctx.now)]
    return ({state with threads := #[item] ++ state.threads}, ⟨201,success item⟩)
  | "GET", ["api","control","chat","users"] =>
    let q := (trim (query "query")).toLower
    let result := users.filter fun u => text u "id" != query "excludeUserId" &&
      (q.isEmpty || (text u "username").toLower.contains q)
    let sorted := result.toList.mergeSort (fun a b => text a "username" ≤ text b "username")
    return okay (obj [("users",if sorted.isEmpty then .null else toJson sorted)])
  | "GET", ["api","control","chat","users",id,"rooms"] =>
    need (user id).isSome "user not found"
    let rooms := (state.rooms.filter fun room => (participantIds room).contains id).map fun room =>
      let room := roomFor room id
      let msgs := state.messages.filter (fun m => text m "chatRoomId" == text room "id")
      if let some last := msgs.back? then room.setObjVal! "lastMessage" last else room
    let rooms := rooms.toList.mergeSort (fun a b => text a "updatedAt" ≥ text b "updatedAt")
    return okay (obj [("chats", if rooms.isEmpty then .null else toJson rooms)])
  | "POST", ["api","control","chat","direct"] =>
    decode body [("userId","string"),("otherUserId","string")]
    let id := text body "userId"
    let other := text body "otherUserId"
    need (id != other) "cannot create chat with yourself"
    need (user id).isSome "userId not found"
    need (user other).isSome "otherUserId not found"
    let existing := state.rooms.find? fun room => text room "type" == "direct" &&
      (participantIds room).size == 2 && (participantIds room).contains id && (participantIds room).contains other
    if let some room := existing then
      return okay (obj [("chat",roomFor room id),("chatId",field room "id"),("existed",toJson true)])
    let room := obj [("id",str ("chat-"++ctx.uid)),("type",str "direct"),("isActive",toJson true),
      ("participants",participants #[id,other] id),("unreadCount",toJson (0 : Nat)),
      ("createdAt",str ctx.now),("updatedAt",str ctx.now)]
    return ({state with rooms := #[room] ++ state.rooms}, ⟨200,success (obj [
      ("chat",room),("chatId",field room "id"),("existed",toJson false)])⟩)
  | "POST", ["api","control","chat","group"] =>
    decode body [("name","string"),("userId","string"),("participantIds","strings")]
    let id := text body "userId"
    need (!(trim (text body "name")).isEmpty) "name is required"
    need (user id).isSome "userId not found"
    let mut ids := #[]
    for member in #[str id] ++ array body "participantIds" do
      let member := trim (member.getStr?.toOption.getD "")
      if member.isEmpty || ids.contains member then continue
      need (user member).isSome s!"participant `{member}` not found"
      ids := ids.push member
    let room := obj [("id",str ("chat-"++ctx.uid)),("type",str "group"),("name",field body "name"),
      ("isActive",toJson true),("participants",participants ids id),("unreadCount",toJson (0 : Nat)),
      ("createdAt",str ctx.now),("updatedAt",str ctx.now)]
    return ({state with rooms := #[room] ++ state.rooms}, ⟨201,success (obj [("chat",room),("chatId",field room "id")])⟩)
  | "POST", ["api","control","chat","messages"] =>
    decode body [("chatId","string"),("userId","string"),("content","string"),("imageUrl","string"),("additionalData","object")]
    let id := text body "userId"
    let roomId := text body "chatId"
    let some room := state.rooms.find? (fun r => text r "id" == roomId) | throw "chat not found"
    let some sender := user id | throw "user not found"
    need ((participantIds room).contains id) "user is not a participant in this chat"
    let hasExtra := match (field body "additionalData").getObj? with
      | .ok fields => !fields.isEmpty | .error _ => false
    need (!(trim (text body "content")).isEmpty || !(trim (text body "imageUrl")).isEmpty || hasExtra)
      "message must contain text, imageUrl, or additionalData"
    let mut fields := [("id",str ("msg-"++ctx.uid)),("chatRoomId",str roomId),("sender",sender),
      ("content",str (text body "content")),("isDeleted",toJson false),("createdAt",str ctx.now),("updatedAt",str ctx.now)]
    if text body "imageUrl" != "" then fields := fields ++ [("imageUrl",field body "imageUrl")]
    if hasExtra then fields := fields ++ [("additionalData",field body "additionalData")]
    let message := obj fields
    let rooms := state.rooms.map fun r => if text r "id" == roomId then
      (r.setObjVal! "lastMessage" message).setObjVal! "updatedAt" (str ctx.now) else r
    return ({state with rooms, messages := state.messages.push message}, ⟨201,success (obj [("message",message)])⟩)
  | "GET", ["api","control","chat","rooms",id,"messages"] =>
    need (state.rooms.any fun r => text r "id" == id) "chat not found"
    let limit := (query "limit").toNat?.getD 50
    let limit := if limit == 0 || limit > 200 then 50 else limit
    let before := trim (query "before")
    let before ← if before.isEmpty then pure none else
      match timestamp before with
      | .ok value => pure (some value.toTimestamp)
      | .error _ => throw "invalid before timestamp"
    let messages := state.messages.filter fun m => text m "chatRoomId" == id &&
      match before with
      | none => true
      | some cutoff => match timestamp (text m "createdAt") with
        | .ok value => value.toTimestamp < cutoff
        | .error _ => false
    return okay (obj [("messages",toJson (messages.toList.drop (messages.size-limit)))])
  | "PUT", ["api","control","chat","messages",id]
  | "DELETE", ["api","control","chat","messages",id] =>
    let editing := method == "PUT"
    if editing then decode body [("userId","string"),("content","string")]
    let userId := if editing then text body "userId" else trim (query "userId")
    if editing then need (!(trim userId).isEmpty && !(trim (text body "content")).isEmpty) "userId and content are required"
    else need (!id.isEmpty && !userId.isEmpty) "messageId and userId are required"
    let some message := state.messages.find? (fun m => text m "id" == id) | throw "message not found"
    need (text (field message "sender") "id" == userId)
      (if editing then "message not found or you are not authorized to edit it" else "message not found or you are not authorized to delete it")
    let message := (message.setObjVal! "content" (str (if editing then text body "content" else "[This message has been deleted]"))).setObjVal! "updatedAt" (str ctx.now)
    let message := if editing then message else message.setObjVal! "isDeleted" (toJson true)
    let state := {state with messages := state.messages.map fun m => if text m "id" == id then message else m}
    let data := if editing then obj [("message",message)] else obj [
      ("messageId",str id),("chatId",field message "chatRoomId"),("message",str "Message deleted successfully")]
    return (state,⟨200,success data⟩)
  | _, _ => throw "route not found"

end ControlApi
