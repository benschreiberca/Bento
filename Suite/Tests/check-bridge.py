"""Exercise bounded stdio framing without an app or an active session."""
import json, subprocess, sys
ping = b'{"jsonrpc":"2.0","id":"ok","method":"ping"}\n'
bad = b'{"jsonrpc":"2.0","id":1,"method":"ping","extra":"' + b'a'*(4*1024*1024) + b'"}\n'
p = subprocess.run([sys.argv[1]], input=bad+ping+b'{\n'+ping*1000,
                   timeout=15, stdout=subprocess.PIPE, check=True)
rows = [json.loads(line) for line in p.stdout.splitlines()]
assert len(rows) == 1003
assert 'error' in rows[0], "oversized frame accepted"
assert rows[2]['error']['code'] == -32700
assert all(r == {'jsonrpc':'2.0','id':'ok','result':{}} for r in rows[1:2]+rows[3:])
print("PASS oversized and malformed input recovery, 1001 pings")
