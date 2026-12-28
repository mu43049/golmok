import fs from 'fs';
const S=(p,n)=>p.screenshot({path:n+'.png'}), c=async(p,x,y,t=700)=>{await p.mouse.click(x/2,y/2);await p.waitForTimeout(t)};
export default async p=>{
 await S(p,'1');await c(p,540,1610);await S(p,'2');
 for(const [x,y,tx,ty] of [[130,400,330,1080],[380,400,610,1080],[130,700,330,1360],[380,700,610,1360]]){await p.mouse.move(x/2,y/2);await p.mouse.down();await p.waitForTimeout(80);await p.mouse.move(tx/2,ty/2,{steps:6});await p.waitForTimeout(80);await p.mouse.up();await p.waitForTimeout(150)}
 await S(p,'3');await c(p,540,1720);await S(p,'4');await c(p,540,1275);
 await c(p,540,600);await S(p,'5');
 await c(p,170,1620);await S(p,'6');await c(p,750,1830);await S(p,'7');await c(p,200,1525);await S(p,'8');
 await c(p,970,1830);await S(p,'9');await c(p,320,1830);await S(p,'10');}
