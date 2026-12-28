import http from 'http';import fs from 'fs';import {createRequire} from 'module';
const {chromium}=createRequire('/opt/node22/lib/node_modules/')('playwright');
const args=JSON.parse(process.argv[2]||'[]'), steps=process.argv[3]?(await import(process.argv[3])).default:null, wait=+(process.argv[4]||8000);
const html=`<body style="margin:0;background:#000"><canvas id=canvas></canvas><script src=g232.js></script><script>
new Engine({args:${JSON.stringify(args)},canvasResizePolicy:2,executable:'g232',mainPack:'golmok.pck',emscriptenPoolSize:8,godotPoolSize:4,focusCanvas:true,gdextensionLibs:[],onExit:c=>console.log('EXIT '+c)}).startGame().then(()=>console.log('STARTED'),e=>console.log('FAIL '+e))</script>`;
const T={js:'text/javascript',wasm:'application/wasm'};
const s=http.createServer((q,r)=>{const f=q.url.slice(1).split('?')[0];const h={'Cross-Origin-Opener-Policy':'same-origin','Cross-Origin-Embedder-Policy':'require-corp'};
 if(!f){r.writeHead(200,{...h,'content-type':'text/html'});return r.end(html)}
 if(!fs.existsSync(f)){r.writeHead(404,h);return r.end()} r.writeHead(200,{...h,'content-type':T[f.split('.').pop()]||'application/octet-stream'});fs.createReadStream(f).pipe(r)}).listen(8099);
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
const p=await b.newPage({viewport:{width:540,height:960}});
let started;const st=new Promise(r=>started=r);
p.on('console',m=>{const t=m.text();if(!/GPU stall/.test(t))console.log(t);if(/STARTED|FAIL|EXIT/.test(t))started()});p.on('pageerror',e=>console.log('PAGEERR',e.message));
await p.goto('http://127.0.0.1:8099/');await Promise.race([st,new Promise(r=>setTimeout(r,90000))]);
await p.waitForTimeout(wait);
if(steps)await steps(p);
await b.close();s.close();process.exit(0);
