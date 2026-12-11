"""Exercise the compiled CLI against a temporary state file."""
import json
import re
from pathlib import Path
import subprocess
import tempfile

binary = Path(__file__).resolve().parents[1] / ".lake/build/bin/solanaosLean"


def run(*args, **kwargs):
    return subprocess.run([str(binary), *map(str, args)], check=True,
                          capture_output=True, text=True, **kwargs).stdout


assert run("route", "default", "telegram", "123").strip() == "default:telegram:123"
assert "exited 42" in run("sbpf-demo")
source = (binary.parents[4] / "pkg/commands/commands.go").read_text().split("func BuiltinDefinitions()")[1]
definitions = re.findall(r'\{Name: "([^"]*)", Description: "([^"]*)"(?:, Aliases: \[\]string\{([^}]*)\})?\}', source)
expected = [{"name": name, "description": description, "aliases": re.findall(r'"([^"]*)"', aliases)}
            for name, description, aliases in definitions]
assert len(expected) == 52
assert json.loads(run("commands")) == expected
with tempfile.TemporaryDirectory(prefix="solanaos-state-") as directory:
    state = Path(directory) / "agent_state.json"
    state.write_text('{"last_channel":"old","last_chat_id":"123"}')
    run("state-set-channel", state, "new")
    assert json.loads(run("state-read", state)) == {"last_channel": "new", "last_chat_id": "123"}
    run("state-set-chat", state, "456")
    assert json.loads(state.read_text()) == {"last_channel": "new", "last_chat_id": "456"}
    assert not Path(str(state) + ".tmp").exists()
    malformed = '{"last_channel":42}'
    state.write_text(malformed)
    result = subprocess.run([str(binary), "state-set-channel", str(state), "replacement"],
                            capture_output=True, text=True)
    assert result.returncode != 0
    assert state.read_text() == malformed
print("CLI routing, modeled execution, state persistence and malformed-input checks passed")
