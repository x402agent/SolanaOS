"""Compare the Lean port with the original Go package (512 input triples)."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
go_main = r'''
package main
import ("encoding/json"; "os"; r "oracle/routing"; "strconv")
func main() {
  enc := json.NewEncoder(os.Stdout)
  values := []string{"", " ", "a", " a ", "a:b", "\u0085", "\u00a0", "\u2007"}
  for _, a := range values { for _, b := range values { for _, c := range values {
    key := r.BuildSessionKey(a,b,c); p := r.ParseSessionKey(key)
    x,y := r.ParseAgentSessionKey(key)
    enc.Encode([]string{key,r.BuildAgentMainSessionKey(a),p.AgentID,p.Kind,p.Label,
      r.BuildSessionKeyParts(r.SessionKeyParts{AgentID:a,Kind:b,Label:c}),x,y,
      r.FormatSessionKey(key),strconv.FormatBool(r.IsSubagentSessionKey(key))})
  } } }
}
'''
with tempfile.TemporaryDirectory(prefix="solanaos-routing-") as d:
    tmp = Path(d)
    (tmp / "routing").mkdir()
    (tmp / "go.mod").write_text("module oracle\n\ngo 1.23\n")
    (tmp / "routing/routing.go").write_bytes((root / "pkg/routing/routing.go").read_bytes())
    (tmp / "main.go").write_text(go_main)
    expected = subprocess.check_output(["go", "run", "."], cwd=tmp,
        env={**os.environ, "GOTOOLCHAIN": "local"}, text=True)
actual = subprocess.check_output(["lake", "exe", "parity"], cwd=root / "lean", text=True)
expected = [json.loads(row) for row in expected.splitlines()]
actual = [json.loads(row) for row in actual.splitlines()]
assert actual == expected, "Lean/Go routing behavior differs"
print(f"{len(actual)} Go/Lean differential cases passed")
