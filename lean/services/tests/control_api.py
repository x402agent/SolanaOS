"""Compare real HTTP behavior of the Go and native Lean control API binaries.
No live trading, signing, or provider requests: quote/vision use validation paths.
"""
import argparse
import contextlib
import datetime
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[3]
LEAN = ROOT / 'lean/services/.lake/build/bin/solanaos-control-api'


def port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


@contextlib.contextmanager
def service(binary, extra_env=None):
    number = port()
    env = {k:v for k,v in os.environ.items() if not k.startswith(('OPENROUTER_', 'JUPITER_'))}
    env.update(extra_env or {})
    with tempfile.TemporaryFile() as log:
        process = subprocess.Popen([str(binary), '-addr', f'127.0.0.1:{number}'], env=env,
                                   stdout=log, stderr=log)
        base = f'http://127.0.0.1:{number}'
        try:
            for _ in range(100):
                try:
                    urllib.request.urlopen(base+'/health',timeout=.2).close()
                    break
                except (OSError,urllib.error.URLError):
                    if process.poll() is not None:
                        log.seek(0)
                        raise AssertionError(log.read().decode())
                    time.sleep(.05)
            else:
                raise AssertionError('server did not become ready')
            yield base
        finally:
            process.terminate()
            try: process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


def exercise(base):
    transcript=[]
    ids={}

    def normalize(value,key=None):
        if key in ['createdAt','updatedAt']:
            datetime.datetime.fromisoformat(value.replace('Z','+00:00'))
            return '<timestamp>'
        if isinstance(value,dict): return {k:normalize(v,k) for k,v in value.items()}
        if isinstance(value,list): return [normalize(v) for v in value]
        if isinstance(value,str) and (value.startswith('msg-') or value.startswith('chat-') and value != 'chat-global'):
            if value not in ids: ids[value]=f'<id-{len(ids)}>'
            return ids[value]
        return value

    def request(method,path,body=None,status=200):
        data=None if body is None else json.dumps(body).encode()
        req=urllib.request.Request(base+path,data=data,method=method,headers={'Content-Type':'application/json'})
        try: response=urllib.request.urlopen(req,timeout=10)
        except urllib.error.HTTPError as error: response=error
        raw=response.read()
        assert response.status==status,(method,path,response.status,raw)
        value=json.loads(raw)
        transcript.append((method,path.split('?')[0],response.status,normalize(value)))
        return value.get('data',{})

    for path in ['/health','/api/control/status','/api/control/openrouter/config',
                 '/api/control/threads','/api/control/intents','/api/control/chat/users',
                 '/api/control/chat/users?query=grok&excludeUserId=user-seeker',
                 '/api/control/chat/users?query=absent','/api/control/chat/users/user-seeker/rooms',
                 '/api/control/chat/users/user-pump/rooms']:
        request('GET',path)
    request('GET','/api/control/chat/users/missing/rooms',status=400)
    request('POST','/api/control/threads',{},400)
    request('POST','/api/control/threads',{'unknown':True},400)
    request('POST','/api/control/threads',{'headline':'A test','body':'from the compatibility suite'},201)
    request('POST','/api/control/chat/direct',{'userId':'user-seeker','otherUserId':'user-seeker'},400)
    direct=request('POST','/api/control/chat/direct',{'userId':'user-seeker','otherUserId':'user-pump'})
    direct_id=direct['chatId']
    request('POST','/api/control/chat/direct',{'userId':'user-pump','otherUserId':'user-seeker'})
    request('POST','/api/control/chat/group',{'name':'','userId':'user-seeker'},400)
    request('POST','/api/control/chat/group',{'name':'test','userId':'user-seeker','participantIds':['missing']},400)
    group=request('POST','/api/control/chat/group',{'name':'test','userId':'user-seeker',
                                                  'participantIds':['user-grok',' user-grok ','']},201)
    group_id=group['chatId']
    request('POST','/api/control/chat/messages',{'chatId':'missing','userId':'user-seeker','content':'x'},400)
    request('POST','/api/control/chat/messages',{'chatId':group_id,'userId':'user-pump','content':'x'},400)
    request('POST','/api/control/chat/messages',{'chatId':group_id,'userId':'user-grok','content':' '},400)
    request('POST','/api/control/chat/messages',{'chatId':group_id,'userId':'user-grok','additionalData':{'test':True}},201)
    message=request('POST','/api/control/chat/messages',{'chatId':group_id,'userId':'user-seeker','content':'hello'},201)['message']
    message_id=message['id']
    # Path-generated identifiers differ; normalize them in transcript paths too.
    request('PUT','/api/control/chat/messages/'+message_id,{'userId':'user-grok','content':'bad'},400)
    request('PUT','/api/control/chat/messages/'+message_id,{'userId':'user-seeker','content':'edited'})
    request('DELETE','/api/control/chat/messages/'+message_id+'?userId=user-grok',status=400)
    request('DELETE','/api/control/chat/messages/'+message_id+'?userId=user-seeker')
    request('GET','/api/control/chat/rooms/'+group_id+'/messages?limit=1')
    request('GET','/api/control/chat/users/user-seeker/rooms')
    request('GET','/api/control/chat/rooms/'+group_id+'/messages?before=not-a-time',status=400)
    request('GET','/api/control/chat/rooms/'+group_id+'/messages?before=2000-01-01T00%3A00%3A00.1Z')
    request('POST','/api/control/chat/messages',{'chatId':direct_id,'userId':'user-pump','imageUrl':'https://example.invalid/image'},201)
    for path,payload in [
        ('trade/stage',{'fromToken':'sol','toToken':'usdc','amount':1.25}),
        ('pumpfun/launch',{'name':'Test','symbol':'test','amountSol':.1}),
        ('pumpfun/buy',{'tokenAddress':'testmint','amountSol':.2}),
        ('pumpfun/sell',{'tokenAddress':'testmint','amountSol':.3}),
        ('tokenmill/market',{'name':'Test','curvePreset':'linear','seedSol':.4}),
    ]:
        request('POST','/api/control/'+path,{},400)
        request('POST','/api/control/'+path,payload,202)
    for amount in [.12345,.12355,.123456789,1e-8,1e30]:
        request('POST','/api/control/trade/stage',{'fromToken':'SOL','toToken':'USDC','amount':amount},202)
    request('GET','/api/control/intents')
    request('GET','/api/control/status')
    request('POST','/api/control/openrouter/vision',{'imageBase64':'dGVzdA=='},502)
    request('POST','/api/control/openrouter/vision',{'unknown':True},400)
    request('POST','/api/control/trade/quote',{'fromToken':'unknown','toToken':'SOL','amount':1},502)
    transcript=[(method,next_path(path,ids),code,body) for method,path,code,body in transcript]
    for method,path,status in [('GET','/absent',404),('POST','/health',405),
                               ('POST','/api/control/chat/messages/absent',405),('HEAD','/health',200)]:
        req=urllib.request.Request(base+path,method=method)
        try: response=urllib.request.urlopen(req,timeout=10)
        except urllib.error.HTTPError as error: response=error
        raw=response.read().decode()
        assert response.status==status,(method,path,response.status,raw)
        transcript.append((method,path,status,(raw,response.headers.get('Allow'))))
    return transcript


def next_path(path,ids):
    for actual,replacement in ids.items(): path=path.replace(actual,replacement)
    return path


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--go-binary',type=Path,default=ROOT/'build/solanaos-control-api')
    args=parser.parse_args()
    assert subprocess.run([str(LEAN),'--help'],capture_output=True).returncode==0
    assert subprocess.run([str(LEAN),'-addr','127.0.0.1:99999'],capture_output=True).returncode==2
    with service(args.go_binary.resolve()) as base: expected=exercise(base)
    with service(LEAN) as base: actual=exercise(base)
    assert len(actual)==len(expected)
    for i,(got,want) in enumerate(zip(actual,expected)):
        assert got==want, f'case {i}\nLean: {got}\nGo: {want}'
    print(f'{len(actual)} Go/Lean HTTP compatibility cases passed')


if __name__=='__main__': main()
