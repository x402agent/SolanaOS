import ControlApi.Actions
import Std.Http.Server
import Std.Http.Data.Body.Full
import Std.Time

open Std Http Async ControlApi Lean
open Std.Time

private def stamp : IO String := do
  let fmt : Std.Time.GenericFormat .any := datespec("uuuu-MM-dd'T'HH:mm:ss.SSSSSSSSSXXX")
  return fmt.format (← Std.Time.DateTime.nowAt "UTC")

private def uuid : IO String := do
  let bytes ← IO.FS.withFile "/dev/urandom" .read (fun file => file.read 16)
  let mut result := ""
  for i in [:16] do
    if [4,6,8,10].contains i then result := result ++ "-"
    let byte := bytes[i]!.toNat
    let byte := if i == 6 then byte % 16 + 64 else if i == 8 then byte % 64 + 128 else byte
    result := result.push ("0123456789abcdef".toList[byte/16]!)
    result := result.push ("0123456789abcdef".toList[byte%16]!)
  return result

/-- Scientific notation keeps large JSON numbers in the binary64 client domain. -/
private partial def encodeJson : Json → String
  | .num n =>
    let digits := toString n.mantissa.natAbs
    let exponent : Int := (digits.length : Int) - 1 - (n.exponent : Int)
    if n.mantissa != 0 && (exponent ≥ 21 || exponent < -6) then
      let fraction := (String.ofList (digits.toList.drop 1)).trimAsciiEnd.toString
      let fraction := String.ofList (fraction.toList.reverse.dropWhile (· == '0')).reverse
      let coefficient := String.ofList (digits.toList.take 1) ++ if fraction.isEmpty then "" else "." ++ fraction
      (if n.mantissa < 0 then "-" else "") ++ coefficient ++ "e" ++
        (if exponent ≥ 0 then "+" else "") ++ toString exponent
    else Json.compress (.num n)
  | .arr values => "[" ++ String.intercalate "," (values.toList.map encodeJson) ++ "]"
  | .obj fields => "{" ++ String.intercalate "," (fields.toList.map fun (key,value) =>
      (Json.str key).compress ++ ":" ++ encodeJson value) ++ "}"
  | value => value.compress

private def respond (reply : Reply) : ContextAsync (Response Body.Any) := do
  let body ← Body.Full.ofString (encodeJson reply.body)
  let status := (Status.ofCode none reply.status.toUInt16).getD .internalServerError
  return Response.withStatus status |>.header! "Content-Type" "application/json" |>.body (Body.Any.ofBody body)

private def methods : List String → List String
  | ["health"] | ["api","control","status"] | ["api","control","intents"]
  | ["api","control","openrouter","config"] | ["api","control","chat","users"]
  | ["api","control","chat","users",_,"rooms"] | ["api","control","chat","rooms",_,"messages"] => ["GET", "HEAD"]
  | ["api","control","threads"] => ["GET", "HEAD", "POST"]
  | ["api","control","chat","direct"] | ["api","control","chat","group"]
  | ["api","control","chat","messages"] | ["api","control","trade","quote"]
  | ["api","control","trade","stage"] | ["api","control","pumpfun","launch"]
  | ["api","control","pumpfun","buy"] | ["api","control","pumpfun","sell"]
  | ["api","control","tokenmill","market"] | ["api","control","openrouter","vision"] => ["POST"]
  | ["api","control","chat","messages",_] => ["DELETE", "PUT"]
  | _ => []

private def routeError (status : Status) (message allow : String) : ContextAsync (Response Body.Any) := do
  let body ← Body.Full.ofString (message ++ "\n")
  let builder := Response.withStatus status |>.header! "Content-Type" "text/plain; charset=utf-8"
    |>.header! "X-Content-Type-Options" "nosniff"
  let builder := if allow.isEmpty then builder else builder.header! "Allow" allow
  return builder.body (Body.Any.ofBody body)

private def handle (state : Std.Mutex ControlApi.State) (request : Request Body.Stream) :
    ContextAsync (Response Body.Any) := do
  let method := toString request.line.method
  let method := if method == "HEAD" then "GET" else method
  let path := request.line.uri.path.toDecodedSegments.toList
  let query := fun name => request.line.uri.query.getD name ""
  let allowed := methods path
  if allowed.isEmpty then return ← routeError .notFound "404 page not found" ""
  if !(allowed.contains (toString request.line.method)) then
    return ← routeError .methodNotAllowed "Method Not Allowed" (String.intercalate ", " allowed)
  let mut body := Json.mkObj []
  if ["POST","PUT"].contains method then
    let raw : String ← try request.body.readAll (some 10485760)
      catch _ => return ← respond ⟨413, failure "request body exceeds 10 MiB or could not be read"⟩
    match Json.parse raw with
    | .error error => return ← respond ⟨400, failure error⟩
    | .ok json => body := if json == .null then Json.mkObj [] else json
  let ctx : ControlApi.Context := ⟨← stamp, ← uuid, ← ControlApi.config⟩
  if method == "POST" && (path == ["api","control","openrouter","vision"] || path == ["api","control","trade","quote"]) then
    let isVision := path == ["api","control","openrouter","vision"]
    let schema := if isVision then [("prompt","string"),("imageBase64","string"),("mimeType","string")]
      else [("fromToken","string"),("toToken","string"),("amount","number"),("slippageBps","integer")]
    if let .error error := decode body schema then return ← respond ⟨400,failure error⟩
    let result ← if isVision then vision body else quote body
    match result with
    | .ok data => return ← respond ⟨200,success data⟩
    | .error error => return ← respond ⟨502,failure error⟩
  let reply ← state.atomically do
    let current ← get
    let staged := if method == "POST" then handleStage current ctx path body else .error "route not found"
    let result := match staged with
      | .error "route not found" => handleLocal current ctx method path query body
      | other => other
    match result with
    | .ok (next,reply) => set next; return reply
    | .error error => return Reply.mk (if error == "route not found" then 404 else 400) (failure error)
  respond reply

private def address (value : String) : Except String Net.SocketAddress := do
  let parts := value.splitOn ":"
  let some port := parts.getLast!.toNat? | throw "invalid port"
  if port > 65535 then throw "port must be in 0..65535"
  let host := String.intercalate ":" parts.dropLast
  if host.startsWith "[" && host.endsWith "]" then
    let some ip := Net.IPv6Addr.ofString ((host.drop 1).dropEnd 1).toString | throw "invalid IPv6 address"
    return .v6 ⟨ip,port.toUInt16⟩
  if parts.length != 2 then throw "expected IP-address:port"
  let host := fallback host "0.0.0.0"
  let host := if host == "localhost" then "127.0.0.1" else host
  let some ip := Net.IPv4Addr.ofString host | throw "invalid IPv4 address"
  return .v4 ⟨ip,port.toUInt16⟩

def main (args : List String) : IO UInt32 := do
  if args == ["--help"] || args == ["-h"] then
    IO.println "solanaos-control-api (Lean) [-addr :18789]"
    return 0
  let parsed := match args with
    | [] => Except.ok ":18789"
    | ["-addr",value] | ["--addr",value] => .ok value
    | [arg] => if arg.startsWith "-addr=" then .ok (arg.drop 6).toString
      else if arg.startsWith "--addr=" then .ok (arg.drop 7).toString else .error "unknown option"
    | _ => .error "usage: solanaos-control-api [-addr IP:port]"
  let parsed := parsed >>= address
  let .ok addr := parsed | IO.eprintln (match parsed with | .error error => error | .ok _ => "invalid listen address"); return 2
  let state ← Std.Mutex.new (ControlApi.initial (← stamp) (← uuid))
  Async.block do
    let server ← Server.serve addr (Server.Handler.ofFn (handle state)) { headerTimeout := 10000 }
    IO.eprintln s!"solanaos-control-api (Lean) listening on {addr}"
    server.waitShutdown
  return 0
