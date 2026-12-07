import Std

namespace SolanaOS.Auth

/-- Expiry is an epoch-relative integer; none represents Go's zero time.
    Callers supply the current time, isolating the clock from token logic. -/
structure Token where
  provider : String
  accessToken : String
  expiresAt : Option Int := none
  scopes : List String := []
  deriving BEq

def Token.isExpired (token : Token) (now : Int) : Bool :=
  match token.expiresAt with
  | none => false
  | some expiry => now > expiry

/-- Immutable keyed store. Persistence, locking, and OAuth remain host effects. -/
abbrev Store := List (String × Token)

def get (store : Store) (provider : String) : Option Token :=
  (store.find? (fun entry => entry.1 == provider)).map Prod.snd

def set (store : Store) (provider : String) (token : Token) : Store :=
  (provider, { token with provider }) :: store.filter (fun entry => entry.1 != provider)

def delete (store : Store) (provider : String) : Store :=
  store.filter (fun entry => entry.1 != provider)

def getValid (store : Store) (provider : String) (now : Int) : Option Token := do
  let token ← get store provider
  if token.isExpired now then none else some token

def providers (store : Store) : List String := store.map Prod.fst

theorem get_after_set (store : Store) (provider : String) (token : Token) :
    get (set store provider token) provider = some { token with provider } := by
  simp [get, set]

theorem no_expiry_valid (token : Token) (h : token.expiresAt = none) (now : Int) :
    token.isExpired now = false := by
  simp [Token.isExpired, h]

theorem equal_expiry_valid (token : Token) (expiry : Int)
    (h : token.expiresAt = some expiry) : token.isExpired expiry = false := by
  simp [Token.isExpired, h]

end SolanaOS.Auth
