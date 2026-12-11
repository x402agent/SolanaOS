import http from 'node:http';
import { certifiedCatalog } from './lean-admission.mjs';
import { readFileSync } from 'node:fs';
const manifest = JSON.parse(readFileSync(new URL('./manifest.json', import.meta.url)));
const catalog = JSON.parse(readFileSync(new URL('./catalog.json', import.meta.url)));
const certified = certifiedCatalog(catalog.items);
const port = Number(process.env.PORT || 8080);
const page = '<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>SolanaOS LEAN Agents</title><style>body{background:#090909;color:#f5f7fa;font:16px system-ui;max-width:800px;margin:5vh auto;padding:24px}h1{font-size:42px;color:#14f195}a{color:#c499ff}section{border:1px solid #353540;border-radius:12px;padding:20px;margin:16px 0}small{color:#bbb}li{margin:12px 0}</style><h1>SolanaOS / LEAN</h1><p>Research preview — proof-carrying agents and skills.</p><section><h2>Execution disabled</h2><p>On-chain registry not deployed. Proof checking and authenticated state pending.</p></section><section><h2>Skill candidates</h2><ul>'+manifest.skills.map(s=>'<li><a href="'+s.url+'">'+s.id+'</a> — not checked, not anchored</li>').join('')+'</ul></section><section><h2>Repositories</h2><ul>'+manifest.repositories.map(r=>'<li><a href="'+r.url+'">'+r.name+'</a></li>').join('')+'</ul></section><p><a href="/api/lean/status">Machine-readable status</a> · <a href="/api/lean/catalog">Unified catalog</a> · <a href="/api/lean/certified">Certified catalog (0 admitted)</a></p></html>';
http.createServer((req,res)=>{
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('Content-Security-Policy',"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'");
  if(req.method !== 'GET' && req.method !== 'HEAD'){res.writeHead(405,{'Allow':'GET, HEAD'});return res.end();}
  const route = req.url.split('?')[0];
  if(route==='/health'||route==='/api/lean/status'||route==='/api/lean/catalog'||route==='/api/lean/certified'){
    res.writeHead(200,{'Content-Type':'application/json','Cache-Control':'no-store'});
    return res.end(req.method==='HEAD'?'':JSON.stringify(route==='/health'?{ok:true,mode:'read-only'}:route==='/api/lean/catalog'?catalog:route==='/api/lean/certified'?certified:manifest));
  }
  if(route==='/'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});return res.end(req.method==='HEAD'?'':page);}
  res.writeHead(404);res.end();
}).listen(port,'0.0.0.0');
