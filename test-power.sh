#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build/power
swiftc -swift-version 5 -parse-as-library Suite/BentoPower/Policy.swift Suite/Tests/BentoPowerTests.swift -o .build/power/test-policy
.build/power/test-policy
swiftc -swift-version 5 -parse-as-library Suite/BentoPower/{Policy,AwakePolicy}.swift Suite/Tests/KeepAwakeTests.swift -o .build/power/test-awake
.build/power/test-awake
python3 -B Linux/test_power.py
app="${1:-.build/power/BentoPower.app}"
codesign --verify --deep --strict --all-architectures "$app"
for name in BentoPower bentopower-mcp; do
  file="$app/Contents/MacOS/$name"
  lipo -archs "$file" | grep -E "^(x86_64 arm64|arm64 x86_64)$"
  for cpu in arm64 x86_64; do
    otool -arch "$cpu" -l "$file" | grep -E 'minos 12[.]0$'
  done
done
python3 - "$app" <<'PY'
from pathlib import Path
import json,subprocess,sys
app=Path(sys.argv[1])/"Contents"
assert all((app/"Resources"/"Linux"/f).read_bytes()==(Path("Linux")/f).read_bytes() for f in ("README.md","bentopower.py"))
bridge=app/"MacOS"/"bentopower-mcp"
req=[("initialize",{"protocolVersion":"2025-11-25"}),("tools/list",{}),("tools/call",{"name":"bentopower_set","arguments":{}})]
msg="".join(json.dumps({"jsonrpc":"2.0","id":i,"method":method,"params":args})+"\n" for i,(method,args) in enumerate(req))
results=[json.loads(line) for line in subprocess.check_output([str(bridge)],input=msg,text=True,timeout=10).splitlines()]
assert results[0]["result"]["serverInfo"]=={"name":"BentoPower","version":"0.5.0"}
tools=results[1]["result"]["tools"]
assert {t["name"] for t in tools}=={"bentopower_status","bentopower_profiles"}
assert all(t["annotations"]["readOnlyHint"] for t in tools)
assert "error" in results[2]
print("PASS two read-only MCP tools, unsupported actions rejected, both architectures and bundled Linux files")
PY
