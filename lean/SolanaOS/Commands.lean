import Lean

namespace SolanaOS.Commands

abbrev Handler := String → IO (Except String String)

structure Definition where
  name : String
  description : String
  aliases : List String := []
  handler : Option Handler := none

abbrev Registry := List (String × Definition)

def get (registry : Registry) (name : String) : Option Definition :=
  (registry.find? (fun entry => entry.1 == name)).map Prod.snd

private def put (registry : Registry) (key : String) (definition : Definition) : Registry :=
  (key, definition) :: registry.filter (fun entry => entry.1 != key)

def register (registry : Registry) (definition : Definition) : Registry :=
  definition.aliases.foldl (fun acc alias => put acc alias definition)
    (put registry definition.name definition)

def create (builtins : List Definition) : Registry := builtins.foldl register []

theorem canonical_without_aliases (registry : Registry) (d : Definition)
    (h : d.aliases = []) : get (register registry d) d.name = some d := by
  simp [register, h, put, get]

/-- Go map iteration is unspecified; this port chooses deterministic order. -/
def list (registry : Registry) : List Definition :=
  registry.foldl (fun acc entry =>
    if acc.any (fun d => d.name == entry.2.name) then acc else acc ++ [entry.2]) []

/-- Metadata copied from pkg/commands/commands.go; handlers remain host effects. -/
def builtins : List Definition := [
  { name := "start", description := "Welcome and command overview", aliases := [] },
  { name := "help", description := "Show the clean command map", aliases := ["?", "h"] },
  { name := "menu", description := "Show Telegram quick actions", aliases := [] },
  { name := "status", description := "Agent, OODA, and TamaGOchi status", aliases := ["s"] },
  { name := "memory", description := "Show Honcho memory profile and context", aliases := [] },
  { name := "recall", description := "Query long-term memory in natural language", aliases := [] },
  { name := "remember", description := "Save a durable fact to memory", aliases := [] },
  { name := "memory_sessions", description := "Show recent Honcho memory sessions", aliases := [] },
  { name := "honcho_status", description := "Show Honcho queue and bridge status", aliases := [] },
  { name := "honcho_context", description := "Show current Honcho session context", aliases := [] },
  { name := "honcho_conclusions", description := "List Honcho trading conclusions", aliases := [] },
  { name := "dream", description := "Trigger Honcho memory consolidation", aliases := [] },
  { name := "profile", description := "Show your synthesized operator profile", aliases := [] },
  { name := "card", description := "Show your Honcho peer card facts", aliases := [] },
  { name := "wallet", description := "Wallet address and SOL balance", aliases := [] },
  { name := "buy", description := "Buy a Solana token from the wallet", aliases := [] },
  { name := "sell", description := "Sell a Solana token back to SOL", aliases := [] },
  { name := "launch", description := "Pump launch status or action", aliases := ["pump"] },
  { name := "pet", description := "TamaGOchi pet status", aliases := [] },
  { name := "trending", description := "Trending Solana tokens", aliases := [] },
  { name := "scanner", description := "Run pump.fun scanner and send digest", aliases := ["scan", "pumpscan"] },
  { name := "token_help", description := "Show Solana Tracker data commands", aliases := ["solhelp"] },
  { name := "perps", description := "Aster perpetuals snapshot", aliases := ["aster"] },
  { name := "positions", description := "Show open perp positions across venues", aliases := [] },
  { name := "hl", description := "Show Hyperliquid account overview", aliases := [] },
  { name := "hl_positions", description := "Show Hyperliquid positions", aliases := [] },
  { name := "hl_open", description := "Open a Hyperliquid perp position", aliases := [] },
  { name := "hl_close", description := "Close a Hyperliquid perp position", aliases := [] },
  { name := "aster_account", description := "Show Aster account overview", aliases := [] },
  { name := "aster_positions", description := "Show Aster perp positions", aliases := [] },
  { name := "aster_open", description := "Open an Aster perp position", aliases := [] },
  { name := "aster_close", description := "Close an Aster perp position", aliases := [] },
  { name := "trades", description := "Recent trade history", aliases := ["t"] },
  { name := "research", description := "Deep research a token mint", aliases := ["res"] },
  { name := "miner", description := "Bitaxe miner status and control", aliases := ["hashrate", "btc", "mining"] },
  { name := "model", description := "Show or switch active AI backend/model", aliases := [] },
  { name := "apikey", description := "Show or swap OpenRouter API key live", aliases := ["key", "setkey"] },
  { name := "restart", description := "Restart the daemon process", aliases := ["reboot"] },
  { name := "update", description := "Rebuild from source and restart", aliases := ["rebuild"] },
  { name := "mimo", description := "Chat with Xiaomi Mimo reasoning mode", aliases := [] },
  { name := "personality", description := "Set reply style and preferred name", aliases := ["persona"] },
  { name := "github", description := "Create a GitHub repo from a natural-language brief", aliases := [] },
  { name := "skills", description := "Browse installed skills", aliases := [] },
  { name := "new", description := "Reset conversation history", aliases := ["reset"] },
  { name := "sandbox", description := "Manage E2B cloud sandbox", aliases := ["sbx"] },
  { name := "run", description := "Run Python code in sandbox", aliases := ["exec"] },
  { name := "shell", description := "Run shell command in sandbox", aliases := [] },
  { name := "sandbox_kill", description := "Terminate active sandbox", aliases := ["sbx_kill"] },
  { name := "sandbox_list", description := "List all active sandboxes", aliases := ["sbx_list"] },
  { name := "remote", description := "Remote control Mac via Claude Code", aliases := ["remotecontrol", "rc"] },
  { name := "rug", description := "Rug check a token (risk score, holders, security)", aliases := ["rugcheck", "safety"] },
  { name := "scope", description := "Memescope: graduating and graduated tokens", aliases := ["memescope"] }
]

def Definition.toJson (d : Definition) : Lean.Json :=
  Lean.Json.mkObj [("name", Lean.toJson d.name), ("description", Lean.toJson d.description),
    ("aliases", Lean.toJson d.aliases)]

end SolanaOS.Commands
