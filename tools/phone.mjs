import http from 'http';import fs from 'fs';import {createRequire} from 'module';
const {chromium,devices}=createRequire('/opt/node22/lib/node_modules/')('playwright');const R='/home/claude/golmok_repo/';
const s=http.createServer((q,r)=>{let f=q.url.split('?')[0].replace('/golmok/','')||'index.html';if(!fs.existsSync(R+f)){console.log('404',f);r.writeHead(404);return r.end()}r.writeHead(200,{'content-type':{html:'text/html',js:'text/javascript',wasm:'application/wasm'}[f.split('.').pop()]||'application/octet-stream'});fs.createReadStream(R+f).pipe(r)}).listen(8098);
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
const c=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:2,hasTouch:true,isMobile:true}),p=await c.newPage();
p.on('console',m=>/error|fail/i.test(m.text())&&console.log(m.text()));p.on('pageerror',e=>console.log('PAGEERR',e.message));
await p.goto('http://127.0.0.1:8098/golmok/');await p.waitForFunction(()=>!document.getElementById('load'),null,{timeout:120000});await p.waitForTimeout(3000);
await p.screenshot({path:'p1.png'});
const k=390/1080,oy=(844-1920*k)/2;await p.touchscreen.tap(540*k,1610*k+oy);await p.waitForTimeout(1200);
const t=await c.newCDPSession(p),e=(type,x,y)=>t.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x:x*k,y:y*k+oy}]});
await e('touchStart',110,390);await p.waitForTimeout(100);for(let i=1;i<=6;i++)await e('touchMove',110+i*37,390+i*115);await p.waitForTimeout(100);await e('touchEnd');await p.waitForTimeout(500);
await p.screenshot({path:'p2.png'});await p.touchscreen.tap(540*k,1720*k+oy);await p.waitForTimeout(800);await p.touchscreen.tap(540*k,1275*k+oy);await p.waitForTimeout(800);const tb=844-90*k;for(const[x,n]of[[540,3],[750,4],[970,5]]){await p.touchscreen.tap(x*k,tb);await p.waitForTimeout(900);await p.screenshot({path:'p'+n+'.png'})}await b.close();process.exit(0)
