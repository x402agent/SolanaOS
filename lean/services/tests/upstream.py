"""Test native Lean provider adapters against local HTTP fixtures only."""
import concurrent.futures
import http.server
import json
import threading
import urllib.parse
import urllib.request
import urllib.error
from control_api import LEAN, service

seen=[]
class Fixture(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def respond(self,code,value):
        self.send_response(code)
        self.send_header('Content-Type','application/json')
        self.end_headers()
        self.wfile.write(json.dumps(value).encode())
    def do_POST(self):
        payload=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        seen.append((self.path,dict(self.headers),payload))
        if self.path=='/malformed':
            self.respond(200,[])
        elif self.path=='/failure':
            self.respond(503,{'error':'fixture unavailable'})
        else:
            self.respond(200,{'choices':[{'message':{'content':[{'text':' First line '},{'text':'Second line'}]}}]})
    def do_GET(self):
        query=urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)
        seen.append((self.path,dict(self.headers),query))
        self.respond(200,{'inAmount':query['amount'][0],'outAmount':'123',
                          'otherAmountThreshold':'120','swapMode':'ExactIn',
                          'priceImpactPct':'0.01','routePlan':[{'fixture':True}]})


def request(base,path,body,expected=200):
    req=urllib.request.Request(base+path,json.dumps(body).encode(),
                              headers={'Content-Type':'application/json'})
    try: response=urllib.request.urlopen(req,timeout=10)
    except urllib.error.HTTPError as error: response=error
    value=json.load(response)
    assert response.status==expected,(response.status,value)
    return value


def main():
    fixture=http.server.ThreadingHTTPServer(('127.0.0.1',0),Fixture)
    thread=threading.Thread(target=fixture.serve_forever,daemon=True)
    thread.start()
    endpoint=f'http://127.0.0.1:{fixture.server_port}'
    env={'OPENROUTER_API_KEY':'fixture-key-only','OPENROUTER_ENDPOINT':endpoint+'/vision',
         'JUPITER_QUOTE_ENDPOINT':endpoint+'/quote'}
    try:
        with service(LEAN,env) as base:
            result=request(base,'/api/control/openrouter/vision',{'imageBase64':'dGVzdA=='})
            assert result['data']['comment']=='First line\nSecond line',result
            headers={k.lower():v for k,v in seen[-1][1].items()}
            assert headers['authorization']=='Bearer fixture-key-only'
            assert seen[-1][2]['messages'][0]['content'][1]['image_url']['url']=='data:image/jpeg;base64,dGVzdA=='
            request(base,'/api/control/openrouter/vision',{'imageBase64':'!bad!'},502)
            result=request(base,'/api/control/trade/quote',{'fromToken':'SOL','toToken':'USDC','amount':.25})
            assert result['data']['inAmount']=='250000000'
            assert result['data']['routeCount']==1
            assert seen[-1][2]['slippageBps']==['50']
            # Escaping prevents extra query fields in a caller-supplied mint.
            mint='a'*32+'&injected=yes'
            request(base,'/api/control/trade/quote',{'fromToken':mint,'toToken':'SOL','amount':1})
            assert seen[-1][2]['inputMint']==[mint] and 'injected' not in seen[-1][2]
            def stage(i):
                return request(base,'/api/control/trade/stage',{'fromToken':'SOL','toToken':'USDC','amount':i+1},202)['data']['id']
            with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
                ids=list(pool.map(stage,range(60)))
            assert len(set(ids))==60
        with service(LEAN,{**env,'OPENROUTER_ENDPOINT':endpoint+'/malformed'}) as base:
            request(base,'/api/control/openrouter/vision',{'imageBase64':'dGVzdA=='},502)
        with service(LEAN,{**env,'OPENROUTER_ENDPOINT':endpoint+'/failure'}) as base:
            result=request(base,'/api/control/openrouter/vision',{'imageBase64':'dGVzdA=='},502)
            assert result['error'].startswith('openrouter vision failed: '),result
    finally:
        fixture.shutdown()
        fixture.server_close()
        thread.join()
    print('Provider fixtures, query escaping, failure handling, and 60 concurrent writes passed')


if __name__=='__main__': main()
