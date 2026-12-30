"""Drive the real bridge against an isolated BarModel in the companion Swift test."""
import json, os, subprocess

assert os.environ['BENTOCLEAN_TEST_SOCKET'].startswith('/tmp/bento-test-')
with subprocess.Popen(['.build/test-bar-bridge'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True) as bridge:
    def request(method, params):
        bridge.stdin.write(json.dumps(dict(jsonrpc='2.0',id=1,method=method,params=params))+'\n')
        bridge.stdin.flush()
        return json.loads(bridge.stdout.readline())

    def call(tool, **kwargs):
        reply = request('tools/call',dict(name='bentobar_'+tool,arguments=kwargs))
        assert 'result' in reply and not reply['result']['isError'],reply
        return json.loads(reply['result']['content'][0]['text'])

    info = request('initialize',{'protocolVersion':'2025-11-25'})
    assert info['result']['serverInfo']['name'] == 'BentoBar'
    bridge.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
    assert call('apps')['apps'][0]['bundleID'] == 'test.synthetic'
    group = call('create_group',name='Research')['groupID']
    call('edit_group',groupID=group,name='Studio',symbol='star',position=1)
    call('add_app',groupID=group,bundleID='test.synthetic')
    call('edit_app',groupID=group,bundleID='test.synthetic',visible=False)
    assert call('status')['autoGroup'] is True
    call('settings',style='icons',delay=0,collapsed=True,autoGroup=False)
    current = call('status')
    assert current['autoGroup'] is False
    assert current['groups'][0]['name']=='Studio' and current['collapsed']
    assert current['groups'][0]['members'][0]['visible'] is False
    assert 'error' in request('tools/call',dict(name='bentobar_settings',arguments={'delay':True}))
    call('remove_app',groupID=group,bundleID='test.synthetic')
    call('delete_group',groupID=group)
    bridge.stdin.close()
    assert bridge.wait(timeout=5)==0
