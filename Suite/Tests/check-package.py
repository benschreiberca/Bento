"""Validate a built folder without launching utilities or touching live agent sockets."""
import json, plistlib, subprocess, sys
from pathlib import Path

folder = Path(sys.argv[1])
icons = set()
for name, count in [('Bento',2),('BentoSnap',5),('BentoClip',3),('BentoBar',9),('BentoClean',11),('BentoPower',2)]:
    display = "Bento Launcher" if name == "Bento" else name
    app = folder / (display + '.app')
    contents = app / 'Contents'
    meta = plistlib.loads((contents / 'Info.plist').read_bytes())
    expected_ids = {
        'Bento':'local.trail.Trail', 'BentoClean':'local.apptrail.Uninstaller',
        'BentoBar':'local.trail.BarTrail', 'BentoClip':'local.trail.ClipTrail',
        'BentoSnap':'local.trail.WindowTrail', 'BentoPower':'local.bento.BentoPower',
    }
    assert meta['CFBundleIdentifier'] == expected_ids[name]
    assert meta['CFBundleDisplayName'] == meta['CFBundleName'] == display
    assert meta['CFBundleShortVersionString'] == json.loads(Path('BentoVersions.json').read_text())[name]
    assert meta['CFBundleExecutable'] == display and (contents / 'MacOS' / display).is_file()
    icon = (contents / 'Resources' / meta['CFBundleIconFile']).read_bytes()
    assert icon.startswith(b'icns') and icon not in icons
    icons.add(icon)
    subprocess.run(['codesign','--verify','--strict','--deep',str(app)],check=True)
    requests = [
        dict(jsonrpc='2.0',method='initialize',id=1,params={'protocolVersion':'2025-11-25'}),
        dict(jsonrpc='2.0',method='notifications/initialized'),
        dict(jsonrpc='2.0',method='tools/list',id=2),
        dict(jsonrpc='2.0',method='tools/call',id=3,params={'name':'invalid'}),
    ]
    exe = contents / 'MacOS' / (name.lower() + '-mcp')
    result=subprocess.run([str(exe)],input=''.join(json.dumps(m)+'\n' for m in requests),capture_output=True,text=True,check=True,timeout=10)
    start, found, rejected = [json.loads(s) for s in result.stdout.splitlines()]
    assert start['result']['serverInfo']['name'] == name and 'error' in rejected
    assert start['result']['serverInfo']['version'] == meta['CFBundleShortVersionString'], name
    tools = found['result']['tools']
    assert len({t['name'] for t in tools}) == len(tools) == count
    assert all(t['name'].startswith(name.lower()+'_') for t in tools)
    print('PASS', name, meta['CFBundleShortVersionString'],len(tools),'MCP tools, identity, icon and signature')
