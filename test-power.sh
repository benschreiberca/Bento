#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build/power
swiftc -swift-version 5 -parse-as-library Suite/BentoPower/Policy.swift Suite/Tests/BentoPowerTests.swift -o .build/power/test-policy
.build/power/test-policy
swiftc -swift-version 5 -parse-as-library Suite/BentoPower/{Policy,AwakePolicy}.swift Suite/Tests/KeepAwakeTests.swift -o .build/power/test-awake
.build/power/test-awake
python3 -B Linux/test_power.py
if [[ $# -gt 0 ]]; then
  apps=("$1")
  variants=("${2:-universal}")
else
  apps=(.build/power/BentoPower.app .build/power/arm64/BentoPower.app)
  variants=(universal arm64)
fi
for (( i=1; i<=${#apps}; ++i )); do
  app="$apps[$i]"
  codesign --verify --deep --strict --all-architectures "$app"
  python3 Suite/Tests/check-power-architecture.py "$app" "$variants[$i]"
  if [[ "$variants[$i]" == arm64 && "$(uname -m)" != arm64 && "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != 1 ]]; then
    echo "Skipping Apple silicon runtime check on Intel"
    continue
  fi
python3 - "$app" <<'PY'
from pathlib import Path
import json,subprocess,sys
app=Path(sys.argv[1])/"Contents"
assert all((app/"Resources"/"Linux"/f).read_bytes()==(Path("Linux")/f).read_bytes() for f in ("README.md","bentopower.py"))
bridge=app/"MacOS"/"bentopower-mcp"
req=[("initialize",{"protocolVersion":"2025-11-25"}),("tools/list",{}),("tools/call",{"name":"bentopower_set","arguments":{}})]
msg="".join(json.dumps({"jsonrpc":"2.0","id":i,"method":method,"params":args})+"\n" for i,(method,args) in enumerate(req))
results=[json.loads(line) for line in subprocess.check_output([str(bridge)],input=msg,text=True,timeout=10).splitlines()]
assert results[0]["result"]["serverInfo"]=={"name":"BentoPower","version":json.loads(Path("BentoVersions.json").read_text())["BentoPower"]}
tools=results[1]["result"]["tools"]
assert {t["name"] for t in tools}=={"bentopower_status","bentopower_profiles"}
assert all(t["annotations"]["readOnlyHint"] for t in tools)
assert "error" in results[2]
print("PASS two read-only MCP tools, unsupported actions rejected, and bundled Linux files")
PY
done
