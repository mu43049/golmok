import fs from 'fs';import {createRequire} from 'module';
const {chromium}=createRequire('/opt/node22/lib/node_modules/')('playwright');
const G='/home/claude/assets/gpt/game/',O='/home/claude/golmok/assets/art/';
const js=fs.readFileSync(G+'game.js','utf8'), css=fs.readFileSync(G+'game.css','utf8').replace(/@font-face\{[^}]*\}/,'').replace(/url\([^)]*\)/g,'none');
const art=new Function(js.slice(js.indexOf('const art='),js.indexOf('const btn='))+';return {art,icon}')();
const ic={ic_coin:'coin',ic_trophy:'cup',ic_menu:'menu',ic_back:'back',ic_mail:'mail',ic_search:'search',ic_check:'yes',ic_x:'no',ic_minus:'skip',ic_contract:'paper',ic_tab_street:'home',ic_tab_bag:'bag',ic_tab_stock:'stock',ic_tab_vote:'vote',ic_tab_wallet:'wallet',prop_box_paper:'box'};
let h='';const A=(n,w,ht,s,p=0,inner='',cls='')=>h+=`<div class=w id=${n} style="width:${w+2*p}px;height:${ht+2*p}px;padding:${p}px"><div class="${cls}" style="position:relative;inset:auto;translate:none;margin:0;width:${w}px;height:${ht}px;${s}">${inner}</div></div>`;
for(const[n,k]of Object.entries(ic))h+=`<div class=w id=${n} style="width:90px;height:90px;padding:4px">${art.icon(k,82)}</div>`;
for(const[n,c]of [['orange',''],['red','red'],['blue','blue'],['gray','gray']])A('ui_btn_'+n,70,51,'',4,'','action '+c);
A('ui_pill_dark',60,33,'padding:0',4,'','chip');
A('ui_panel_dark',60,60,'border-radius:13px',4,'','chip');
A('ui_panel_cream',70,70,'',4,'','panel');
A('ui_tile_cream',44,44,'',2,'','rail');h=h.replace('class="rail" style="','class="tilex" style="');
A('ui_tabbar',100,61,'display:block',0,'','navx');
A('ui_tab_selected',72,61,'',0,'','');h=h.replace(/(<div class=w id=ui_tab_selected[^>]*>)<div class=""[^>]*><\/div>/,'$1<div style="width:72px;height:61px;background:linear-gradient(#ffa53366,#ffa53305)"><div style="margin:0 8%;height:4px;border-radius:4px;background:#ffdc79"></div></div>');
A('ui_badge_red',8,8,'border-radius:50%;background:#ff534b;border:1.5px solid #ffefc8;width:12px;height:12px',2);
A('ui_speech_bubble',50,34,'left:0;top:0',8,'','bubble');
A('ui_phone_frame',350,570,'background:none',3,'<svg style="position:absolute;right:-4px;top:-4px" viewBox="0 0 90 110" width="60"><path fill="none" stroke="#fff9ed" opacity=".85" d="M90 2 72 21 63 23 40 48M73 0 72 21 81 41 79 61 90 92M42 9 72 21 90 22M58 0 62 15 63 23 81 41 90 38"/></svg>','phone');
A('ui_board_vote',312,112,'left:0;top:0',8,'','board');
for(const[n,c]of [['yes','#ff8262'],['pending','#ffdf76'],['no','#68b7ff'],['mark','#ffffff']])A('ui_bar_'+n,10,14,'background:'+c);
A('prop_cart_grid',188,188,'display:grid;grid-template-columns:repeat(4,1fr);background:#5f6790;border-radius:10px',0,'<i class="chip" style="height:44px;margin:1.5px;border-radius:9px;opacity:.9"></i>'.repeat(16));
const b=await chromium.launch(),p=await b.newPage({deviceScaleFactor:3,viewport:{width:900,height:4000}});
await p.setContent(`<style>${css}
body{overflow:visible;background:none}.w{box-sizing:border-box;display:inline-block;margin:4px;vertical-align:top}
.tilex{border-radius:15px;background:linear-gradient(#fff6d6,#f9c68f);border:2px solid #362337;box-shadow:inset 0 -3px #be835f}
.navx{background:linear-gradient(#635576 0 4%,#3b3556 4%,#23233d 98%);border-top:2px solid #1b142f;box-shadow:inset 0 2px #a894a4}</style>${h}`);
for(const e of await p.$$('.w')){const n=await e.getAttribute('id');await e.screenshot({path:O+n+'.png',omitBackground:true})}
await b.close();
