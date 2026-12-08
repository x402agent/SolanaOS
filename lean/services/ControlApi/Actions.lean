import ControlApi.Core
import Std.Http.Data.URI

namespace ControlApi
open Lean

def number (body : Json) (key : String) : Float :=
  ((field body key).getNum?).toOption.map JsonNumber.toFloat |>.getD 0

def numericJson (body : Json) (key : String) : Json :=
  match field body key with
  | .num value =>
    if key == "slippageBps" then .num value else Id.run do
    let amount := value.toFloat
    let bits := amount.toBits.toNat
    let exponent := bits / 2^52 % 2048
    if exponent ≥ 1075 && exponent < 2047 then
      let mantissa := bits % 2^52 + 2^52
      toJson (mantissa * 2^(exponent-1075))
    else .num value
  | _ => toJson (0 : Nat)

/-- Format the exact IEEE-754 value with Go fmt's four-place ties-to-even rounding. -/
def fixed4 (value : Float) : String :=
  let bits := value.toBits.toNat
  let exponent := bits / 2^52 % 2048
  let mantissa := bits % 2^52 + if exponent == 0 then 0 else 2^52
  let shift : Int := (if exponent == 0 then 1 else exponent : Nat) - (1075 : Int)
  let numerator := mantissa * 10000 * 2^(max shift 0).toNat
  let denominator := 2^(-min shift 0).toNat
  let quotient := numerator / denominator
  let remainder := numerator % denominator
  let ticks := quotient + if remainder * 2 > denominator ||
    (remainder * 2 == denominator && quotient % 2 == 1) then 1 else 0
  let fraction := toString (ticks % 10000)
  s!"{ticks / 10000}." ++ String.ofList (List.replicate (4-fraction.length) '0') ++ fraction

def handleStage (state : State) (ctx : Context) (path : List String) (body : Json) :
    Except String (State × Reply) := do
  match path with
  | ["api","control","trade","stage"] =>
    decode body [("fromToken","string"),("toToken","string"),("amount","number"),("slippageBps","integer")]
    let amount := number body "amount"
    need (amount > 0 && !(trim (text body "fromToken")).isEmpty && !(trim (text body "toToken")).isEmpty)
      "fromToken, toToken, and amount are required"
    return stage state ctx "trade"
      s!"Stage {fixed4 amount} {(text body "fromToken").toUpper} -> {(text body "toToken").toUpper}"
      (obj [("fromToken",str (text body "fromToken")),("toToken",str (text body "toToken")),
        ("amount",numericJson body "amount"),("slippageBps",numericJson body "slippageBps")])
  | ["api","control","pumpfun","launch"] =>
    decode body [("name","string"),("symbol","string"),("description","string"),("amountSol","number")]
    let amount := number body "amountSol"
    let symbol := (text body "symbol").toUpper
    need (!(trim (text body "name")).isEmpty && !(trim symbol).isEmpty && amount > 0)
      "name, symbol, and amountSol are required"
    return stage state ctx "pumpfun-launch" s!"Launch {text body "name"} ({symbol}) with {fixed4 amount} SOL"
      (obj [("name",str (text body "name")),("symbol",str symbol),
        ("description",str (text body "description")),("amountSol",numericJson body "amountSol")])
  | ["api","control","pumpfun",verb] =>
    need (verb == "buy" || verb == "sell") "route not found"
    decode body [("tokenAddress","string"),("amountSol","number")]
    let amount := number body "amountSol"
    need (!(trim (text body "tokenAddress")).isEmpty && amount > 0) "tokenAddress and amountSol are required"
    let title := if verb == "buy" then "Buy" else "Sell"
    return stage state ctx ("pumpfun-"++verb) s!"{title} {fixed4 amount} SOL of {text body "tokenAddress"}"
      (obj [("tokenAddress",str (text body "tokenAddress")),("amountSol",numericJson body "amountSol")])
  | ["api","control","tokenmill","market"] =>
    decode body [("name","string"),("curvePreset","string"),("seedSol","number")]
    let amount := number body "seedSol"
    need (!(trim (text body "name")).isEmpty && !(trim (text body "curvePreset")).isEmpty && amount > 0)
      "name, curvePreset, and seedSol are required"
    return stage state ctx "tokenmill-market" s!"Create Token Mill market {text body "name"} with {text body "curvePreset"} curve"
      (obj [("name",str (text body "name")),("curvePreset",str (text body "curvePreset")),("seedSol",numericJson body "seedSol")])
  | _ => throw "route not found"

private def quoted (s : String) : String :=
  let escaped := s.replace "\\" "\\\\" |>.replace "\"" "\\\"" |>.replace "\n" "\\n" |>.replace "\r" "\\r" |>.replace "\t" "\\t"
  "\"" ++ escaped ++ "\""

/-- TLS is delegated to curl; no shell, secrets in argv, signing or broadcasting. -/
def remoteJson (url : String) (headers : List String) (payload : Option Json) (seconds : Nat) : IO (Except String Json) := do
  let mut config := s!"silent\nshow-error\nmax-time = {seconds}\nurl = {quoted url}\nwrite-out = \"\\n%\{http_code}\"\n"
  for header in headers do config := config ++ "header = " ++ quoted header ++ "\n"
  if let some data := payload then
    config := config ++ "request = \"POST\"\nheader = \"Content-Type: application/json\"\ndata-binary = " ++ quoted data.compress ++ "\n"
  let output ← IO.Process.output {cmd := "curl", args := #["--disable", "--config", "-"]} (some config)
  if output.exitCode != 0 then return .error (trim output.stderr)
  let lines := output.stdout.splitOn "\n"
  let code := lines.getLast!.toNat?.getD 0
  let body := String.intercalate "\n" (lines.dropLast)
  if code < 200 || code ≥ 300 then return .error ("upstream-status:" ++ trim body)
  return do
    let json ← Json.parse body
    match json with
    | .obj _ | .null => pure json
    | _ => throw "upstream response must be a JSON object"

def env (name fallbackValue : String) : IO String := do
  let value := trim ((← IO.getEnv name).getD "")
  return if value.isEmpty then fallbackValue else value

def config : IO Json := do
  return obj [("enabled",toJson (!(← env "OPENROUTER_API_KEY" "").isEmpty)),
    ("model",str (← env "OPENROUTER_MODEL" "minimax/minimax-m2.7")),
    ("grokModel",str (← env "OPENROUTER_GROK_MODEL" "x-ai/grok-4.20-beta"))]

def validBase64 (input : String) : Bool := Id.run do
  let chars := input.toList.filter fun c => c != '\r' && c != '\n'
  if chars.length % 4 != 0 then return false
  let data := chars.takeWhile (· != '=')
  let padding := chars.drop data.length
  return padding.length ≤ 2 && padding.all (· == '=') && data.all (fun c => c.isAlphanum && c.toNat < 128 || c == '+' || c == '/')

private def comment (json : Json) : String :=
  let choices := array json "choices"
  let content := field (field (choices[0]?.getD .null) "message") "content"
  match content with
  | .str value => trim value
  | .arr items => String.intercalate "\n" ((items.toList.map (fun item => trim (text item "text"))).filter (· != ""))
  | _ => ""

def vision (body : Json) : IO (Except String Json) := do
  let key ← env "OPENROUTER_API_KEY" ""
  if key.isEmpty then return .error "OPENROUTER_API_KEY is not configured"
  let image := text body "imageBase64"
  if image.isEmpty then return .error "imageBase64 is required"
  if !validBase64 image then return .error "imageBase64 is not valid base64"
  let model ← env "OPENROUTER_GROK_MODEL" "x-ai/grok-4.20-beta"
  let mime := fallback (trim (text body "mimeType")) "image/jpeg"
  let prompt := fallback (trim (text body "prompt")) "Give short live commentary about what is visible and what matters next."
  let payload := obj [("model",str model),("reasoning",obj [("enabled",toJson true)]),
    ("messages",toJson [obj [("role",str "user"),("content",toJson [
      obj [("type",str "text"),("text",str prompt)],
      obj [("type",str "image_url"),("image_url",obj [("url",str ("data:"++mime++";base64,"++image))])]])]])]
  let result ← remoteJson (← env "OPENROUTER_ENDPOINT" "https://openrouter.ai/api/v1/chat/completions")
    ["Authorization: Bearer "++key,"HTTP-Referer: https://tech.solanaos.net","X-Title: SolanaOS Control API"] (some payload) 45
  let result := result.mapError fun error => if error.startsWith "upstream-status:" then
    "openrouter vision failed: " ++ (error.drop 16).toString else error
  return result.map fun json => obj [("model",str model),
    ("comment",str (fallback (comment json) "OpenRouter returned an empty commentary response."))]

def token (value : String) : Except String (String × Nat) :=
  let normalized := (trim value).toUpper
  let known := [("SOL",("So11111111111111111111111111111111111111112",9)),
    ("USDC",("EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v",6)),
    ("JUP",("JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN",6)),
    ("BONK",("DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263",5)),
    ("WIF",("EKpQGSJtjMFqKZCrqM7G7k3VwAq9zq4jYt9mptR8JxyD",6))]
  match known.find? (fun row => row.1 == normalized) with
  | some row => .ok row.2
  | none => if (trim value).length ≥ 32 then .ok (trim value,6)
    else .error s!"unsupported token `{value}`; use a known symbol or mint address"

def quote (body : Json) : IO (Except String Json) := do
  let args : Except String (String × String × Nat × Nat) := do
    let input ← token (text body "fromToken")
    let output ← token (text body "toToken")
    let amount := number body "amount"
    need (amount > 0) "amount must be greater than zero"
    let scaled := amount * Float.ofNat (10^input.2)
    need (scaled.isFinite && scaled < 9223372036854775808) "amount exceeds supported atomic range"
    let atomic := (scaled + 0.5).toUInt64.toNat
    let slip := number body "slippageBps"
    return (input.1,output.1,atomic,if slip ≤ 0 then 50 else slip.toUInt64.toNat)
  match args with
  | .error error => return .error error
  | .ok (input,output,amount,slip) =>
    let params := Std.Http.URI.Query.empty |>.insert "inputMint" input |>.insert "outputMint" output
      |>.insert "amount" (toString amount) |>.insert "slippageBps" (toString slip) |>.insert "swapMode" "ExactIn"
    let url := (← env "JUPITER_QUOTE_ENDPOINT" "https://lite-api.jup.ag/swap/v1/quote") ++ toString params
    match ← remoteJson url ["Accept: application/json"] none 15 with
    | .error error => return .error (if error.startsWith "upstream-status:" then
        "jupiter quote failed: " ++ (error.drop 16).toString else error)
    | .ok raw =>
      let mut fields := [("provider",str "jupiter"),("inputMint",str input),("outputMint",str output),
        ("inAmount",str (text raw "inAmount")),("outAmount",str (text raw "outAmount")),("raw",raw)]
      for key in ["otherAmountThreshold","swapMode","priceImpactPct"] do
        if text raw key != "" then fields := fields ++ [(key,field raw key)]
      if !(array raw "routePlan").isEmpty then fields := fields ++ [("routeCount",toJson (array raw "routePlan").size)]
      return .ok (obj fields)

end ControlApi
