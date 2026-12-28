-- 지분전쟁 2부: 실적과 소문, 선물, 부동산과 경매, 상장과 경영권, 화면용 조회
alter table gm.meta add column last_econ timestamptz not null default now();
alter table gm.players add column bld bigint;
create table gm.earnings(id bigint generated always as identity primary key, cid text not null references gm.companies, good boolean not null, hint boolean not null, at timestamptz not null, done boolean not null default false);
create table gm.rumors(id bigint generated always as identity primary key, pid bigint references gm.players on delete set null, cid text not null references gm.companies, good boolean not null, body text not null, truth boolean not null, at timestamptz not null default now(), ends timestamptz not null, done boolean not null default false);
create table gm.rumor_votes(rid bigint references gm.rumors on delete cascade, pid bigint references gm.players on delete cascade, believe boolean not null, primary key(rid,pid));
create table gm.futs(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, cid text not null references gm.companies, side int not null check(side in(1,-1)), lev int not null, margin bigint not null check(margin>0), entry int not null, at timestamptz not null default now(), warned boolean not null default false, unique(pid,cid));
create table gm.areas(id text primary key, name text not null, idx numeric not null default 1, target numeric not null default 1, ref numeric not null default 1, ref_day bigint not null default 0, ord int not null);
insert into gm.areas(id,name,ord) values('station','역세권',1),('campus','대학가',2),('old','구도심',3),('newtown','신도시',4);
create table gm.buildings(id bigint generated always as identity primary key, area text not null references gm.areas, name text not null, base bigint not null, units int not null, owner bigint references gm.players on delete set null, pct int not null default 100, npc int not null default 0, bought bigint, bought_at timestamptz, month bigint not null default 0);
create index on gm.buildings(owner);
insert into gm.buildings(area,name,base,units) values('old','구도심 반지하 방',6000000,1),('campus','대학가 고시텔 한 칸',8000000,1),('station','역 앞 가판대 자리',9000000,1),('newtown','신도시 주차장 땅',12000000,1),('old','구도심 낡은 상가',22000000,2),('campus','대학가 원룸 건물',45000000,3),
 ('newtown','신도시 원룸 건물',60000000,4),('old','구도심 꼬마빌딩',75000000,3),('station','역세권 상가',110000000,4),('campus','대학가 카페 골목',90000000,4),('newtown','신도시 학원가 건물',160000000,5),('station','역세권 오피스텔',240000000,6),('old','재개발 예정 주택',35000000,1),('newtown','신도시 아파트 상가',130000000,4),('station','환승역 빌딩',480000000,8),('campus','대학 병원 앞 약국 건물',200000000,4);
create table gm.auctions(id bigint generated always as identity primary key, kind text not null check(kind in('court','storage')), bld bigint references gm.buildings, title text not null, data jsonb not null default '{}', value bigint not null, start bigint not null, top bigint, top_pid bigint references gm.players on delete set null, npc text, lim bigint not null, bids int not null default 0, closes timestamptz not null, done boolean not null default false);
create index on gm.auctions(done,closes);
create table gm.auction_log(aid bigint references gm.auctions on delete cascade, who text not null, amt bigint not null, at timestamptz not null default now()); create index on gm.auction_log(aid);
create table gm.ipos(id bigint generated always as identity primary key, firm bigint not null references gm.firms on delete cascade, price int not null, shares int not null, closes timestamptz not null, done boolean not null default false);
create table gm.subs(ipo bigint references gm.ipos on delete cascade, pid bigint references gm.players on delete cascade, qty int not null, paid bigint not null, primary key(ipo,pid));
create table gm.pledges(vote bigint references gm.votes on delete cascade, pid bigint references gm.players on delete cascade, body text not null, primary key(vote,pid));
do $$ declare t text; begin for t in select tablename from pg_tables where schemaname='gm' loop execute format('alter table gm.%I enable row level security',t); end loop; end $$;

create function gm.ptick(p numeric) returns int language sql immutable set search_path='' as $$ select case when p<2000 then 1 when p<5000 then 5 when p<20000 then 10 when p<50000 then 50 when p<200000 then 100 when p<500000 then 500 else 1000 end $$;
create function gm.bval(b gm.buildings) returns bigint language sql stable set search_path='' as $$ select round(b.base*a.idx/10000)::bigint*10000 from gm.areas a where a.id=b.area $$;
create function gm.fut_pnl(f gm.futs) returns bigint language sql stable set search_path='' as $$ select greatest(-f.margin,trunc(f.margin*f.lev*f.side*(c.last_price::numeric/f.entry-1)))::bigint from gm.companies c where c.id=f.cid $$;
create function gm.firm_value(f bigint) returns numeric language sql stable set search_path='' as $$ select greatest(1000000,x.vault+x.deposit+x.equip*400000+greatest(0,r.rev-r.cost)*14400*8*x.rep) from gm.firms x, gm.firm_rate(x.id) r where x.id=f $$;

-- 순자산: 현금, 주식, 예금, 보증금, 건물, 선물, 비상장 회사 금고 몫 빼기 빚
create or replace function gm.worth(p bigint) returns bigint language sql stable set search_path='' as $$
  select (x.cash+x.deposit+x.home_deposit-x.loan
   +coalesce((select sum((h.qty-h.short_qty)::bigint*c.last_price-h.loan) from gm.holdings h join gm.companies c on c.id=h.cid where h.pid=p),0)
   +coalesce((select sum(gm.bval(b)) from gm.buildings b where b.owner=p),0)
   +coalesce((select sum(f.margin+gm.fut_pnl(f)) from gm.futs f where f.pid=p),0)
   +coalesce((select sum(a.top) from gm.auctions a where a.top_pid=p and not a.done),0)+coalesce((select sum(s.paid) from gm.subs s join gm.ipos i on i.id=s.ipo where s.pid=p and not i.done),0)
   +coalesce((select sum((f.vault+f.deposit)::numeric*s.qty/f.total) from gm.stakes s join gm.firms f on f.id=s.firm where s.pid=p and f.cid is null and not f.closed),0))::bigint from gm.players x where x.id=p $$;

-- 선물 ---------------------------------------------------------------
create function gm.do_fut(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare c gm.companies; f gm.futs; m bigint; lv int; sd int; fee bigint; pl bigint;
begin
  if p->>'act'='close' then
    select * into f from gm.futs where id=(p->>'id')::bigint and pid=me for update; if not found then return gm.fail('이미 끝난 포지션이에요.'); end if;
    pl:=gm.fut_pnl(f); fee:=least(f.margin+pl,f.margin*f.lev*5/10000); delete from gm.futs where id=f.id; perform gm.pay(me,f.margin+pl-fee,'선물 정리'); return gm.ok(case when pl>=0 then gm.won2(pl)||' 벌었어요.' else gm.won2(-pl)||' 잃었어요.' end);
  end if;
  select * into c from gm.companies where id=p->>'cid' and sector<>'user'; if not found then return gm.fail('선물을 열 수 없는 종목이에요.'); end if;
  lv:=(p->>'lev')::int; if lv is null or lv not in(2,5,10,20) then return gm.fail('배수를 골라 주세요.'); end if; sd:=case p->>'side' when 'long' then 1 when 'short' then -1 end; if sd is null then return gm.fail('방향을 골라 주세요.'); end if;
  m:=(p->>'margin')::bigint; if m is null or m<10000 then return gm.fail('1만원부터 넣을 수 있어요.'); end if; if m*lv>500000000 then return gm.fail('움직이는 금액은 5억원까지예요.'); end if;
  fee:=m*lv*5/10000; if gm.free_cash(me)<m+fee then return gm.fail('현금이 모자라요. 수수료 '||gm.won2(fee)||'까지 필요해요.'); end if;
  if exists(select 1 from gm.futs where pid=me and cid=c.id) then return gm.fail('이 종목에는 이미 포지션이 있어요.'); end if;
  perform gm.pay(me,-(m+fee),'선물 증거금'); insert into gm.futs(pid,cid,side,lev,margin,entry) values(me,c.id,sd,lv,m,c.last_price); return gm.ok(c.name||case sd when 1 then ' 롱 ' else ' 숏 ' end||lv||'배를 열었어요.');
end $$;

-- 부동산 --------------------------------------------------------------
create function gm.do_estate(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a gm.auctions; b gm.buildings; n bigint:=(p->>'amount')::bigint; i int; k int; v bigint; o gm.players; x text:=p->>'act'; it jsonb;
begin
  if x='bid' then
    select * into a from gm.auctions where id=(p->>'id')::bigint for update; if not found or a.done or a.closes<now() then return gm.fail('끝난 경매예요.'); end if;
    if a.top_pid=me then return gm.fail('지금 내가 최고가예요.'); end if; if n is null or n<coalesce(a.top+greatest(10000,a.top/100),a.start) then return gm.fail(gm.won2(coalesce(a.top+greatest(10000,a.top/100),a.start))||'부터 부를 수 있어요.'); end if;
    if n>a.value*5 then return gm.fail('너무 높은 가격이에요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    if a.top_pid is not null then perform gm.pay(a.top_pid,a.top,'입찰금 반환'); perform gm.note(a.top_pid,'auction',gm.pname(me)||'이(가) '||a.title||'에 '||gm.won2(n)||'을 불렀어요. 밀렸어요!','estate'); end if;
    perform gm.pay(me,-n,'입찰 '||a.title); update gm.auctions set top=n,top_pid=me,npc=null,bids=bids+1,closes=greatest(closes,now()+interval '15 seconds') where id=a.id; insert into gm.auction_log(aid,who,amt) values(a.id,gm.pname(me),n); return gm.ok(gm.won2(n)||'으로 최고가예요.');
  elsif x='peek' then -- 손전등: 한 사람당 한 번, 안 보이는 물건 하나를 본다
    select * into a from gm.auctions where id=(p->>'id')::bigint and kind='storage' and not done for update; if not found then return gm.fail('끝난 경매예요.'); end if; if a.data->'peek' ? me::text then return gm.fail('손전등은 한 번만 쓸 수 있어요.'); end if;
    k:=1+floor(random()*(jsonb_array_length(a.data->'items')-1))::int; update gm.auctions set data=jsonb_set(data,array['peek',me::text],to_jsonb(k)) where id=a.id; it:=a.data->'items'->k; return gm.ok((it->>'n')||'이(가) 보여요. '||gm.won2((it->>'v')::numeric)||'쯤 하겠어요.');
  end if;
  select * into b from gm.buildings where id=(p->>'id')::bigint for update;
  if x='rent_in' then -- 유저 건물에 세 들기
    select * into o from gm.players where id=me; if b.id is null or b.owner is null or b.owner=me then return gm.fail('세 들 수 없는 건물이에요.'); end if;
    if (select count(*) from gm.players where bld=b.id)+b.npc>=b.units then return gm.fail('빈 방이 없어요.'); end if; update gm.players set landlord=b.owner,bld=b.id where id=me; perform gm.note(b.owner,'estate',o.name||'이(가) '||b.name||'에 세 들었어요.','estate'); return gm.ok(b.name||'에 세 들었어요. 월세는 집 단계 기준의 '||b.pct||'%예요.');
  end if;
  if b.id is null or b.owner is distinct from me then return gm.fail('내 건물이 아니에요.'); end if;
  if x='pct' then i:=(p->>'pct')::int; if i is null or i not between 50 and 200 then return gm.fail('월세는 50%부터 200%까지예요.'); end if; update gm.buildings set pct=i where id=b.id;
    insert into gm.notes(pid,kind,body,link) select id,'home','집주인이 월세를 '||i||'%로 바꿨어요.','life' from gm.players where bld=b.id; return gm.ok('월세를 '||i||'%로 정했어요.');
  elsif x='evict' then update gm.players set landlord=null,bld=null where bld=b.id and name=p->>'name'; get diagnostics i=row_count; if i=0 then return gm.fail('그런 세입자가 없어요.'); end if;
    insert into gm.notes(pid,kind,body,link) select id,'home',b.name||'에서 나가 달라고 했어요. 다른 방으로 옮겼어요.','life' from gm.players where name=p->>'name'; return gm.ok('내보냈어요.');
  elsif x='sell' then if b.bought_at>now()-interval '10 minutes' then return gm.fail('산 지 10분이 지나야 팔 수 있어요.'); end if; v:=gm.bval(b)*96/100; update gm.buildings set owner=null,npc=0,pct=100 where id=b.id; update gm.players set landlord=null,bld=null where bld=b.id;
    perform gm.pay(me,v,'건물 매각'); perform gm.news(gm.pname(me)||', '||b.name||' 매각. '||gm.won2(v)||'.'); return gm.ok(gm.won2(v)||'에 팔았어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.estate_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare a gm.auctions; b gm.buildings; n bigint; v bigint; its jsonb; i int; k int; s bigint; md bigint:=gm.day(); r bigint; th text; w text; pool text[]:=array['빈티지 타자기','낡은 기타','레코드판 묶음','고장 난 시계','옛날 게임기','그림 액자','도자기','자전거','캠핑 의자','운동화 상자','만화책 전집','카메라','재봉틀','공구함','은수저 세트','야구 카드','안마 의자','와인 상자'];
begin
  update gm.areas set ref=idx,ref_day=md where ref_day<>md;
  update gm.areas set target=greatest(0.6,least(2.5,target*(1+gm.rnd()*0.0006*sqrt(dt)))),idx=greatest(0.5,idx*(1+gm.rnd()*0.0004*sqrt(dt))+(target-idx)*(1-exp(-0.001*dt))) where true;
  if (select count(*) from gm.auctions where kind='court' and not done)<3 and random()<0.05 then
    select * into b from gm.buildings x where owner is null and not exists(select 1 from gm.auctions where bld=x.id and not done) order by random() limit 1;
    if b.id is not null then v:=gm.bval(b); insert into gm.auctions(kind,bld,title,value,start,lim,closes) values('court',b.id,b.name,v,(v*(60+floor(random()*20)::int)/1000000)*10000,v*(72+floor(random()*32)::int)/100,now()+(120+random()*120)*interval '1 second'); end if;
  end if;
  if (select count(*) from gm.auctions where kind='storage' and not done)<2 and random()<0.05 then
    its:='[]'; s:=0; k:=3+floor(random()*3)::int; for i in 1..k loop v:=(round(20000+random()*random()*random()*4000000)/10000)::bigint*10000; if random()<0.04 then v:=v+8000000; end if; s:=s+v; its:=its||jsonb_build_array(jsonb_build_object('n',pool[1+floor(random()*18)::int],'v',v)); end loop;
    th:=(array['은퇴한 수집가의 창고','문 닫은 악기점 창고','이사 간 대학생의 짐','망한 카페 창고','주인 없는 컨테이너'])[1+floor(random()*5)::int];
    insert into gm.auctions(kind,title,data,value,start,lim,closes) values('storage',th,jsonb_build_object('items',its,'peek','{}'::jsonb,'lo',(s*(55+floor(random()*25)::int)/1000000)*10000,'hi',(s*(115+floor(random()*50)::int)/1000000+1)*10000),s,greatest(10000,(s*25/1000000)*10000),s*(45+floor(random()*60)::int)/100,now()+(90+random()*90)*interval '1 second');
  end if;
  for a in select * from gm.auctions where not done and closes>now() and random()<0.07 loop -- NPC 입찰자
    n:=(coalesce(a.top*(102+floor(random()*5)::int)/100,a.start)/10000+1)*10000;
    if a.npc is null and n<=a.lim then if a.top_pid is not null then perform gm.pay(a.top_pid,a.top,'입찰금 반환'); perform gm.note(a.top_pid,'auction',a.title||'에서 밀렸어요. 지금 '||gm.won2(n)||'.','estate'); end if;
      w:=(array['복덕방 최씨','큰손 한여사','법무사 박씨','상가 번영회','익명 투자자'])[1+floor(random()*5)::int]; update gm.auctions set top=n,top_pid=null,npc=w,bids=bids+1,closes=greatest(closes,now()+interval '12 seconds') where id=a.id; insert into gm.auction_log(aid,who,amt) values(a.id,w,n); end if;
  end loop;
  for a in select * from gm.auctions where not done and closes<=now() loop
    update gm.auctions set done=true where id=a.id; if a.top_pid is null then continue; end if;
    if a.kind='court' then update gm.buildings set owner=a.top_pid,bought=a.top,bought_at=now(),npc=0,pct=100,month=md where id=a.bld; perform gm.note(a.top_pid,'auction',a.title||' 낙찰! 이제 내 건물이에요.','estate'); perform gm.news(gm.pname(a.top_pid)||', '||a.title||' 낙찰. '||gm.won2(a.top)||'.');
    else perform gm.pay(a.top_pid,a.value,'창고 물건 판매'); perform gm.note(a.top_pid,'auction','창고를 열었어요: '||(select string_agg(e->>'n',', ') from jsonb_array_elements(a.data->'items') e)||'. 모두 '||gm.won2(a.value)||'에 팔았어요. '||case when a.value>=a.top then gm.won2(a.value-a.top)||' 이득!' else gm.won2(a.top-a.value)||' 손해...' end,'estate'); end if;
  end loop;
  for b in select * from gm.buildings where owner is not null and month<>md loop -- 달마다: 빈 방이 차고, 월세가 들어오고, 보유세가 나간다
    k:=(select count(*) from gm.players where bld=b.id); n:=0; for i in 1..greatest(0,b.units-k) loop if random()<1.35-b.pct*0.007 then n:=n+1; end if; end loop; v:=gm.bval(b);
    r:=v*6/1000*b.pct/100/greatest(1,least(b.units,3))*3*n/b.units; update gm.buildings set npc=n,month=md where id=b.id;
    r:=r-v*15/10000; if r>=0 or gm.free_cash(b.owner)>=-r then perform gm.pay(b.owner,r,'임대 수입 '||b.name); end if; perform gm.note(b.owner,'estate',b.name||' 이번 달 '||case when r>=0 then gm.won2(r)||' 벌었어요.' else gm.won2(-r)||' 나갔어요.' end||' 세입자 '||(n+k)||' / '||b.units,'estate');
  end loop;
  delete from gm.auctions where done and closes<now()-interval '1 hour';
end $$;

-- 실적 발표와 소문 ------------------------------------------------------
create function gm.do_rumor(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare c gm.companies; b text:=left(btrim(regexp_replace(coalesce(p->>'body',''),'[[:cntrl:]]+',' ','g')),50); x gm.players; g boolean:=(p->>'good')::boolean; r gm.rumors;
begin
  if p->>'act'='vote' then select * into r from gm.rumors where id=(p->>'id')::bigint and not done; if not found then return gm.fail('이미 밝혀진 소문이에요.'); end if; if r.pid=me then return gm.fail('내가 올린 소문이에요.'); end if;
    insert into gm.rumor_votes values(r.id,me,coalesce((p->>'believe')::boolean,true)) on conflict(rid,pid) do update set believe=excluded.believe; return gm.ok(); end if;
  select * into x from gm.players where id=me for update; if x.rumor_at>now()-interval '10 minutes' then return gm.fail('소문은 10분에 한 번만 올릴 수 있어요.'); end if;
  select * into c from gm.companies where id=p->>'cid'; if not found or g is null then return gm.fail('종목과 방향을 골라 주세요.'); end if; if char_length(b)<4 then return gm.fail('소문 내용을 적어 주세요.'); end if;
  if exists(select 1 from gm.rumors where cid=c.id and not done) then return gm.fail('그 종목에는 이미 도는 소문이 있어요.'); end if;
  update gm.players set rumor_at=now() where id=me; insert into gm.rumors(pid,cid,good,body,truth,ends) values(me,c.id,g,b,random()<0.45,now()+interval '4 minutes');
  update gm.companies set fair=fair*case when g then 1.015 else 0.985 end where id=c.id; insert into gm.feed(kind,pid,who,body) values('rumor',me,x.name,'['||c.name||'] '||b); return gm.ok('소문이 퍼지기 시작했어요. 4분 뒤에 진짜인지 밝혀져요.');
end $$;

create function gm.talk_tick() returns void language plpgsql set search_path='' as $$
declare e gm.earnings; r gm.rumors; c gm.companies; g boolean; v numeric; y int; n int; b text;
begin
  if (select count(*) from gm.earnings where not done)<3 and random()<0.08 then
    select * into c from gm.companies x where kind='stock' and sector<>'user' and not exists(select 1 from gm.earnings where cid=x.id and not done) order by random() limit 1; g:=random()<0.5;
    insert into gm.earnings(cid,good,hint,at) values(c.id,g,case when random()<0.65 then g else not g end,now()+(80+random()*160)*interval '1 second');
  end if;
  for e in select * from gm.earnings where not done and at<=now() loop v:=(5+random()*9)/100*case when e.good then 1 else -1 end;
    update gm.companies set base=base*(1+v),fair=fair*(1+v*0.7) where id=e.cid returning * into c; update gm.earnings set done=true where id=e.id; perform gm.news('[실적] '||c.name||case when e.good then ' 깜짝 실적. 이익 급증.' else ' 실적 부진. 예상보다 나빴다.' end); end loop;
  if (select count(*) from gm.rumors where not done)<4 and random()<0.012 then
    select * into c from gm.companies x where not exists(select 1 from gm.rumors where cid=x.id and not done) order by random() limit 1; g:=random()<0.5;
    b:=case when g then (array['큰 계약 따냈다던데','다음 주에 신제품 나온대','외국 회사가 투자한대','직원들이 자기 주식 산대'])[1+floor(random()*4)::int] else (array['대규모 리콜 들어간대','핵심 직원이 단체로 나갔대','세무 조사 받는대','공장이 멈췄다던데'])[1+floor(random()*4)::int] end;
    insert into gm.rumors(cid,good,body,truth,ends) values(c.id,g,b,random()<0.5,now()+(150+random()*120)*interval '1 second'); insert into gm.feed(kind,who,body) values('rumor','익명','['||c.name||'] '||b); update gm.companies set fair=fair*case when g then 1.01 else 0.99 end where id=c.id;
  end if;
  for r in select * from gm.rumors where not done and ends<=now() loop
    update gm.rumors set done=true where id=r.id; v:=case when r.truth then 0.06 else -0.025 end*case when r.good then 1 else -1 end; update gm.companies set base=base*(1+v),fair=fair*(1+v*0.8) where id=r.cid returning * into c;
    perform gm.news('['||case when r.truth then '확정' else '거짓' end||'] '||c.name||' "'||r.body||'" 소문은 '||case when r.truth then '진짜였다.' else '헛소문이었다.' end);
    if r.pid is not null then update gm.players set credit=greatest(100,least(900,credit+case when r.truth then 5 else -15 end)) where id=r.pid; perform gm.note(r.pid,'rumor',case when r.truth then '내 소문이 진짜로 밝혀졌어요. 신용이 올랐어요.' else '내 소문이 거짓으로 밝혀졌어요. 신용이 떨어졌어요.' end,'news'); end if;
  end loop;
  delete from gm.rumors where done and ends<now()-interval '1 hour'; delete from gm.earnings where done and at<now()-interval '1 hour';
end $$;

-- 상장 ---------------------------------------------------------------
create function gm.do_ipo(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare f gm.firms; hd int; pr int; i gm.ipos; q int; c bigint;
begin
  if p->>'act'='sub' then
    select * into i from gm.ipos where id=(p->>'id')::bigint and not done; if not found or i.closes<now() then return gm.fail('청약이 끝났어요.'); end if; q:=(p->>'qty')::int; if q is null or q<1 or q>i.shares then return gm.fail('1주부터 '||gm.won(i.shares)||'주까지예요.'); end if;
    if exists(select 1 from gm.subs where ipo=i.id and pid=me) then return gm.fail('이미 청약했어요.'); end if; if exists(select 1 from gm.firms where id=i.firm and owner=me) then return gm.fail('자기 회사에는 청약할 수 없어요.'); end if;
    c:=i.price::bigint*q; if gm.free_cash(me)<c then return gm.fail(gm.won2(c)||'이 필요해요.'); end if; perform gm.pay(me,-c,'공모주 청약'); insert into gm.subs values(i.id,me,q,c); return gm.ok('청약했어요. 많이 몰리면 나눠서 받아요.');
  end if;
  f:=gm.my_firm(me); if f.id is null then return gm.fail('내 회사가 없어요.'); end if; if f.cid is not null then return gm.fail('이미 상장했어요.'); end if; if exists(select 1 from gm.ipos where firm=f.id and not done) then return gm.fail('청약이 진행 중이에요.'); end if;
  perform gm.firm_tick(f.id); select * into f from gm.firms where id=f.id; select count(*) into hd from gm.jobs where firm=f.id;
  if f.good_months<3 or f.vault<5000000 or hd<3 then return gm.fail('석 달 연속 흑자, 금고 500만원, 직원 3명이 필요해요.'); end if;
  pr:=greatest(100,round(gm.firm_value(f.id)/f.total*0.9))::int; pr:=pr/gm.ptick(pr)*gm.ptick(pr); insert into gm.ipos(firm,price,shares,closes) values(f.id,pr,f.total/3,now()+interval '3 minutes');
  perform gm.news('[청약] '||f.name||' 공모주 청약 시작. 주당 '||gm.won(pr)||'원, 3분 동안.'); return gm.ok('공모주 청약을 열었어요. 3분 뒤 상장해요.');
end $$;

create function gm.ipo_tick() returns void language plpgsql set search_path='' as $$
declare i gm.ipos; f gm.firms; s gm.subs; cid_ text; want bigint; pool int; g int; used int:=0; tot int; od int;
begin
  for i in select * from gm.ipos where not done and closes<=now() loop
    update gm.ipos set done=true where id=i.id; perform gm.firm_tick(i.firm); select * into f from gm.firms where id=i.firm; cid_:='u'||f.id; tot:=f.total+i.shares; used:=0; select coalesce(max(ord),0)+1 into od from gm.companies;
    insert into gm.companies(id,name,total,ceo,last_price,fair,ref_price,ref_day,kind,tick,vol,base,high,low,prev,ord,sector) values(cid_,f.name,tot,f.owner,i.price,i.price,i.price,gm.day(),'stock',gm.ptick(i.price),0.0006,i.price,i.price,i.price,i.price,od,'user');
    insert into gm.holdings(cid,pid,qty) select cid_,pid,qty from gm.stakes where firm=f.id and qty>0;
    select coalesce(sum(qty),0) into want from gm.subs where ipo=i.id; pool:=i.shares*6/10; -- 유저 몫 60%, 나머지는 시장 물량
    for s in select * from gm.subs where ipo=i.id loop g:=case when want<=pool then s.qty else floor(s.qty::numeric*pool/want)::int end;
      if s.paid>g::bigint*i.price then perform gm.pay(s.pid,s.paid-g::bigint*i.price,'청약금 환불'); end if; if g>0 then insert into gm.holdings(cid,pid,qty) values(cid_,s.pid,g) on conflict(cid,pid) do update set qty=gm.holdings.qty+g; end if; used:=used+g; perform gm.note(s.pid,'ipo',f.name||' 공모주 '||gm.won(g)||'주를 받았어요.','stock:'||cid_); end loop;
    insert into gm.holdings(cid,pid,qty) values(cid_,2,(i.shares-used)/2),(cid_,3,i.shares-used-(i.shares-used)/2) on conflict(cid,pid) do update set qty=gm.holdings.qty+excluded.qty;
    update gm.firms set cid=cid_,total=tot,vault=vault+i.shares::bigint*i.price*97/100 where id=f.id; delete from gm.stakes where firm=f.id;
    perform gm.note(f.owner,'ipo',f.name||' 상장 완료! '||gm.won2(i.shares::numeric*i.price*0.97)||'이 금고에 들어왔어요.','stock:'||cid_); perform gm.news(f.name||', 낭만거래소 상장. 첫 가격 '||gm.won(i.price)||'원.');
  end loop;
  if random()<0.1 then update gm.companies c set base=greatest(20,c.base*0.97+0.03*gm.firm_value(f2.id)/c.total) from gm.firms f2 where f2.cid=c.id; end if; -- 실제 매출이 주가를 끌고 간다
end $$;

-- 대표가 바뀌면 유저 회사의 운영권도 넘어간다
create function gm.take_firm(c text,p bigint) returns void language plpgsql set search_path='' as $$
declare f gm.firms; j gm.jobs;
begin
  select * into f from gm.firms where cid=c; if not found or p is null then return; end if;
  if f.owner is not null then update gm.players set firm_id=(select id from gm.firms where owner=f.owner and id<>f.id and not closed limit 1) where id=f.owner and firm_id=f.id; update gm.players set path='employee' where id=f.owner and firm_id is null; perform gm.note(f.owner,'vote',f.name||' 대표 자리에서 밀려났어요. 주식은 그대로 있어요.','meeting:'||c); end if;
  update gm.firms set owner=p where id=f.id; select * into j from gm.jobs where pid=p; if found then perform gm.job_tick(p); perform gm.drop_job(j.id,f.name||' 대표가 됐어요.'); end if;
  update gm.players set path='founder',firm_id=coalesce(firm_id,f.id) where id=p; perform gm.note(p,'vote',f.name||' 대표가 됐어요!','company');
end $$;
create or replace function gm.close_votes() returns void language plpgsql set search_path='' as $$
declare v gm.votes; y bigint; n bigint; ok boolean; co gm.companies; nm text;
begin
  for v in select * from gm.votes where not closed and closes_at<=now() loop
    select * into co from gm.companies where id=v.cid;
    select coalesce(sum(b.shares) filter(where b.choice='yes'),0),coalesce(sum(b.shares) filter(where b.choice='no'),0) into y,n from gm.ballots b join gm.players p on p.id=b.pid where b.vote_id=v.id and not p.npc;
    update gm.ballots set choice=case when y>n then 'yes' else 'no' end where vote_id=v.id and pid in(2,3);
    select coalesce(sum(shares),0)>=co.total/2+1 into ok from gm.ballots where vote_id=v.id and choice='yes'; update gm.votes set closed=true,passed=ok where id=v.id; select name into nm from gm.players where id=v.proposer;
    if ok then update gm.companies set ceo=v.proposer where id=v.cid; perform gm.take_firm(v.cid,v.proposer); perform gm.news(co.name||' 대표 해임안 가결. 새 대표는 '||coalesce(nm,'공석')||'.'); else perform gm.news(co.name||' 대표 해임안 부결. 지금 대표가 자리를 지켰다.'); end if;
  end loop;
end $$;
create function gm.do_vote(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$ -- 공약과 위임
declare v gm.votes; b text:=left(btrim(regexp_replace(coalesce(p->>'body',''),'[[:cntrl:]]+',' ','g')),80); y bigint; n int; s int;
begin
  select * into v from gm.votes where cid=p->>'cid' and not closed; if not found then return gm.fail('진행 중인 표결이 없어요.'); end if;
  if p->>'act'='pledge' then if me is distinct from v.proposer and me is distinct from v.target then return gm.fail('공약은 도전자와 대표만 걸 수 있어요.'); end if; if b='' then return gm.fail('공약을 적어 주세요.'); end if;
    insert into gm.pledges values(v.id,me,b) on conflict(vote,pid) do update set body=excluded.body; insert into gm.notes(pid,kind,body,link) select b2.pid,'vote',gm.pname(me)||'의 공약: '||b,'meeting:'||v.cid from gm.ballots b2 join gm.players pp on pp.id=b2.pid where b2.vote_id=v.id and not pp.npc and b2.pid<>me; return gm.ok('공약을 걸었어요.');
  elsif p->>'act'='proxy' then select id into y from gm.players where name_key=lower(btrim(coalesce(p->>'to',''))) and not npc; if y is null or y=me then return gm.fail('그런 사람이 없어요.'); end if;
    delete from gm.ballots where vote_id=v.id and pid=me returning shares into s; if s is null then return gm.fail('내 표가 없어요.'); end if; insert into gm.ballots(vote_id,pid,shares) values(v.id,y,s) on conflict(vote_id,pid) do update set shares=gm.ballots.shares+s; perform gm.note(y,'vote',gm.pname(me)||'이(가) '||gm.won(s)||'표를 맡겼어요.','meeting:'||v.cid); return gm.ok(gm.won(s)||'표를 맡겼어요. 이번 표결에서는 되돌릴 수 없어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

-- 세상 돌리기: 1초에 한 번 ------------------------------------------------
create function gm.econ() returns void language plpgsql set search_path='' as $$
declare dt numeric; f gm.futs; pl bigint; h numeric; c text;
begin
  select extract(epoch from now()-last_econ) into dt from gm.meta; if dt<1 then return; end if; dt:=least(dt,14400); update gm.meta set last_econ=now() where true;
  update gm.inds set ref=demand,ref_day=gm.day() where ref_day<>gm.day();
  update gm.inds set target=greatest(0.7,least(1.5,target*(1+gm.rnd()*0.0012*sqrt(dt))+(1-target)*0.00005*dt)),demand=greatest(0.6,least(1.7,demand*(1+gm.rnd()*0.0015*sqrt(dt))+(target-demand)*(1-exp(-0.004*dt)))) where true;
  if random()<0.004*least(dt,60) then update gm.inds set target=greatest(0.7,least(1.5,target*(0.8+random()*0.45))) where id=(select id from gm.inds order by random() limit 1); end if;
  perform gm.projects_tick(); perform gm.estate_tick(dt); perform gm.talk_tick(); perform gm.ipo_tick();
  for f in select * from gm.futs loop pl:=gm.fut_pnl(f); select case passive when 'heart' then 0.97 else 0.9 end into h from gm.players where id=f.pid; select name into c from gm.companies where id=f.cid;
    if pl<=-f.margin*h then delete from gm.futs where id=f.id; perform gm.pay(f.pid,greatest(0,f.margin+pl),'강제 청산'); perform gm.note(f.pid,'fut',c||' '||case f.side when 1 then '롱' else '숏' end||' '||f.lev||'배가 강제 청산됐어요. '||gm.won2(-pl)||' 잃었어요.','futures');
    elsif pl<=-f.margin*0.7 and not f.warned then update gm.futs set warned=true where id=f.id; perform gm.note(f.pid,'fut',c||' 포지션이 청산 직전이에요!','futures'); end if; end loop;
  update gm.offers set status='gone' where status='open' and expires<now();
  if random()<0.01 then delete from gm.notes where at<now()-interval '3 days'; delete from gm.dms where at<now()-interval '14 days'; delete from gm.offers where status<>'open' and at<now()-interval '3 days'; delete from gm.errs where at<now()-interval '7 days'; end if;
end $$;

-- 화면용 조회 ----------------------------------------------------------
create function gm.secs(t timestamptz) returns int language sql stable set search_path='' as $$ select greatest(0,ceil(extract(epoch from t-now())))::int $$;
create function gm.month_left() returns int language sql stable set search_path='' as $$ select (14400-floor(extract(epoch from now()))::bigint%14400)::int $$;
create function gm.firm_json(f gm.firms) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',f.id,'name',f.name,'ind',f.ind,'ind_name',i.name,'s1',i.s1,'s2',i.s2,'owner',gm.pname(f.owner),'cid',f.cid,'vault',f.vault,'rev',round(r.rev,1),'cost',round(r.cost,1),'rent_ps',round(r.rent,1),'wage_ps',round(r.wages,1),'power',round(r.pw,1),'demand',round(r.dem,3),'demand_ref',round(i.ref,3),'equip',f.equip,'equip_mult',round(r.eq,2),'equip_cost',(round(400000*power(f.equip,1.55)/10000)*10000)::bigint,'rep',round(f.rep,2),
   'office',f.office,'office_name',o.name,'cap',o.cap,'staff',r.heads,'good_months',f.good_months,'last_net',f.last_net,'month_net',trunc(f.m_net),'hiring',f.hiring,'days',floor(extract(epoch from now()-f.created_at)/14400)::int,'value',trunc(gm.firm_value(f.id)))
  from gm.inds i, gm.firm_rate(f.id) r, gm.office_t(f.office) o where i.id=f.ind $$;
create function gm.offer_json(o gm.offers,me bigint) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',o.id,'company',coalesce((select name from gm.firms where id=o.firm),(select name from gm.companies where id=o.cid)),'boss_name',coalesce((select gm.pname(owner) from gm.firms where id=o.firm),'인사팀'),'npc',o.firm is null,'emp_name',e.name,'side',case when o.pid=me then 'emp' else 'boss' end,'turn',o.turn,'round',o.round,'status',o.status,'boss',o.boss,'emp',o.emp,'msgs',o.msgs,'left',gm.secs(o.expires),
   'emp_stats',e.stats,'fit',gm.fit(e.stats,coalesce((select ind from gm.firms where id=o.firm),(select gm.co_ind(c) from gm.companies c where id=o.cid))),'power',round(gm.power(e.stats,coalesce((select ind from gm.firms where id=o.firm),(select gm.co_ind(c) from gm.companies c where id=o.cid))),1),
   'unit',gm.unit(coalesce((select ind from gm.firms where id=o.firm),(select gm.co_ind(c) from gm.companies c where id=o.cid))),'online',case when o.pid=me then coalesce((select p.seen_at>now()-interval '90 seconds' from gm.players p join gm.firms f on f.owner=p.id where f.id=o.firm),true) else e.seen_at>now()-interval '90 seconds' end) from gm.players e where e.id=o.pid $$;
create function gm.vote_json(v gm.votes,me bigint) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',v.id,'cid',v.cid,'company',c.name,'title',v.title,'proposer',gm.pname(v.proposer),'target',gm.pname(v.target),'total',c.total,'threshold',c.total/2+1,'closed',v.closed,'passed',v.passed,'left',gm.secs(v.closes_at),'last',c.last_price,'ref',c.ref_price,
   'yes',coalesce(sum(b.shares) filter(where b.choice='yes'),0),'no',coalesce(sum(b.shares) filter(where b.choice='no'),0),'abstain',coalesce(sum(b.shares) filter(where b.choice='abstain'),0),'pending',coalesce(sum(b.shares) filter(where b.choice is null),0),'my_votes',coalesce(sum(b.shares) filter(where b.pid=me),0),'my_choice',coalesce(max(b.choice) filter(where b.pid=me),''),
   'can_pledge',me=v.proposer or me=v.target,'pledge_yes',(select body from gm.pledges where vote=v.id and pid=v.proposer),'pledge_no',(select body from gm.pledges where vote=v.id and pid=v.target)) from gm.ballots b right join gm.companies c on b.vote_id=v.id where c.id=v.cid group by c.id $$;

create function gm.view(me bigint,vw text,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare x gm.players; f gm.firms; j gm.jobs; h record; r jsonb; i text; o gm.offers; y gm.players; v gm.votes; c gm.companies; w text;
begin
  select * into x from gm.players where id=me; f:=gm.my_firm(me); select * into j from gm.jobs where pid=me;
  if vw='setup' then return jsonb_build_object('inds',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'s1',s1,'s2',s2,'setup',setup,'note',note,'style',style,'demand',round(demand,3),'ref',round(ref,3),'unit',round(gm.unit(id),2),'rivals',(select count(*) from gm.firms where ind=gm.inds.id and not closed)) order by ord) from gm.inds));
  elsif vw='invest' then
    return jsonb_build_object('index',(select round(sum(last_price::numeric*total)/sum(ref_price::numeric*total)*2500,2) from gm.companies where kind='stock'),'done',coalesce((select sum(amount) from gm.ledger where pid=me and reason='매도' and at>now()-interval '1 day'),0),
     'spark',(select jsonb_object_agg(cid,cs) from (select cid,jsonb_agg(c order by t) cs from gm.candles where t>now()-interval '40 minutes' and extract(minute from t)::int%2=0 group by cid) q),'names',(select jsonb_object_agg(id,ceo_n) from (select id,gm.pname(ceo) ceo_n from gm.companies where sector='user') q),
     'rumors',coalesce((select jsonb_agg(jsonb_build_object('cid',q.cid,'name',(select name from gm.companies where id=q.cid),'body',q.body,'by',coalesce(gm.pname(q.pid),'익명'),'yes',(select count(*) from gm.rumor_votes where rid=q.id and believe),'no',(select count(*) from gm.rumor_votes where rid=q.id and not believe)) order by q.id desc) from gm.rumors q where not done),'[]'),'ipo',(select count(*) from gm.ipos where not done));
  elsif vw='home' then
    select * into h from gm.home_t(x.home);
    r:=jsonb_build_object('path',x.path,'stats',x.stats,'passive',x.passive,'month_left',gm.month_left(),'home',jsonb_build_object('n',x.home,'name',h.name,'rent',h.rent,'miss',x.rent_miss,'landlord',gm.pname(x.landlord)),
     'firm',case when f.id is null then null else gm.firm_json(f) end,'next_office',case when f.office<6 then (select jsonb_build_object('name',name,'dep',dep) from gm.office_t(f.office+1)) end,
     'notes',coalesce((select jsonb_agg(jsonb_build_object('id',id,'kind',kind,'body',body,'link',link,'ago',floor(extract(epoch from now()-at))::int) order by id desc) from (select * from gm.notes where pid=me order by id desc limit 15) q),'[]'));
    if j.id is not null then i:=coalesce((select ind from gm.firms where id=j.firm),(select gm.co_ind(q) from gm.companies q where id=j.cid));
      r:=r||jsonb_build_object('job',jsonb_build_object('company',coalesce((select name from gm.firms where id=j.firm),(select name from gm.companies where id=j.cid)),'user_firm',j.firm is not null,'title',gm.title_n(j.title),'title_n',j.title,'rate',round(gm.job_pay(j),2),'base_rate',round(j.wage/14400.0,2),'wage',j.wage,'accrued',trunc(j.accrued),'luck',j.luck,'fit',gm.fit(x.stats,i),'stat',(select s1 from gm.inds where id=i),'bonus',j.bonus,'stock',j.stock,'ends_in',case when j.firm is null then null else j.ends-gm.day() end,'co_mult',case when j.cid is not null then (select round(last_price::numeric/ref_price,2) from gm.companies where id=j.cid) else 1 end)); end if;
    return r||jsonb_build_object('events',(select coalesce(jsonb_agg(e order by pr,lf),'[]') from (select * from (
      select 0 pr,gm.secs(expires) lf,jsonb_build_object('kind','offer','title',coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid))||' · '||case when q.pid=me then '연봉 협상' else gm.pname(q.pid)||' 협상' end||' 답을 기다려요','left',-1,'link','offer:'||q.id) e from gm.offers q where status='open' and ((pid=me and turn='emp') or (turn='boss' and firm in(select id from gm.firms where owner=me)))
      union all select 1,gm.secs(closes),jsonb_build_object('kind','bid','title',client||' '||title||' · '||case when npc is null and firm is null then '첫 입찰을 기다려요' else '지금 '||gm.won2(price) end,'left',gm.secs(closes),'link','bids') from gm.projects where state='open' and closes>now() and ind=f.ind
      union all select 2,gm.secs(v2.closes_at),jsonb_build_object('kind','vote','title',c2.name||' 대표 해임안 · 찬성 '||(select round(100.0*coalesce(sum(shares) filter(where choice='yes'),0)/c2.total) from gm.ballots where vote_id=v2.id)||'%','left',gm.secs(v2.closes_at),'link','meeting:'||c2.id) from gm.votes v2 join gm.companies c2 on c2.id=v2.cid where not v2.closed
      union all select 2,gm.secs(p2.closes),jsonb_build_object('kind','ipo','title',f2.name||' 공모주 청약 · 주당 '||gm.won(p2.price)||'원','left',gm.secs(p2.closes),'link','ipo') from gm.ipos p2 join gm.firms f2 on f2.id=p2.firm where not p2.done
      union all select 3,gm.secs(at),jsonb_build_object('kind','earning','title',c3.name||' 실적 발표 · 시장 예상은 '||case when hint then '좋음' else '나쁨' end,'left',gm.secs(at),'link','stock:'||c3.id) from gm.earnings e3 join gm.companies c3 on c3.id=e3.cid where not e3.done
      union all select 3,gm.secs(closes),jsonb_build_object('kind','auction','title',title||' · '||case when top is null then '시작가 '||gm.won2(start) else gm.won2(top) end,'left',gm.secs(closes),'link','estate') from gm.auctions where not done and closes>now()) z order by pr,lf limit 6) zz));
  elsif vw='life' then
    select * into h from gm.home_t(x.home);
    return jsonb_build_object('stats',x.stats,'passive',x.passive,'acts',case when x.act_day=gm.day() then x.acts else 0 end,'acts_max',h.acts+(x.passive='night')::int,'month_left',gm.month_left(),'home',x.home,'miss',x.rent_miss,'landlord',gm.pname(x.landlord),'deposit',x.home_deposit,
     'homes',(select jsonb_agg(jsonb_build_object('n',n,'name',t.name,'rent',t.rent,'dep',t.dep,'acts',t.acts) order by n) from generate_series(1,6) n,gm.home_t(n) t),
     'activities',(select jsonb_agg(jsonb_build_object('id',a.id,'name',a.nm,'stat',a.k,'cost',a.c,'how',a.hw,'gain',round((0.25+0.35)*10/(8+coalesce((x.stats->>a.k)::numeric,0)),2))) from (values('code','코딩 학원','dev',120000,'짝 맞추기'),('study','회계 스터디','num',60000,'빨리 더하기'),('gym','헬스장','body',30000,'박자 맞추기'),('speech','스피치 모임','talk',50000,'순서 외우기'),('license','자격증 학원','craft',80000,'짝 맞추기'),('network','영업 모임','sales',70000,'순서 외우기')) a(id,nm,k,c,hw)),
     'rooms',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'name',b.name,'owner',gm.pname(b.owner),'pct',b.pct,'free',b.units-b.npc-(select count(*) from gm.players where bld=b.id))) from gm.buildings b where b.owner is not null and b.owner<>me and b.units-b.npc-(select count(*) from gm.players where bld=b.id)>0),'[]'));
  elsif vw='jobs' then
    return jsonb_build_object('stats',x.stats,'has_job',j.id is not null,'list',(select jsonb_agg(z.e order by z.ft desc) from (
      select gm.fit(x.stats,g.ind) ft,jsonb_build_object('firm',g.id,'name',g.name,'user',true,'ind_name',(select name from gm.inds where id=g.ind),'staff',(select count(*) from gm.jobs where firm=g.id),'cap',(select cap from gm.office_t(g.office)),'boss',gm.pname(g.owner),'online',(select seen_at>now()-interval '90 seconds' from gm.players where id=g.owner),'hiring',g.hiring,'fit',gm.fit(x.stats,g.ind),'power',round(gm.power(x.stats,g.ind),1),'unit',round(gm.unit(g.ind),2),'wage',null) e from gm.firms g where not g.closed and g.owner is not null and g.owner<>me
      union all select gm.fit(x.stats,gm.co_ind(q)),jsonb_build_object('cid',q.id,'name',q.name,'user',false,'ind_name',(select name from gm.inds where id=gm.co_ind(q)),'fit',gm.fit(x.stats,gm.co_ind(q)),'power',round(gm.power(x.stats,gm.co_ind(q)),1),'unit',round(gm.unit(gm.co_ind(q)),2),'wage',gm.co_wage(q),'bonus',30,'last',q.last_price,'ref',q.ref_price) from gm.companies q where q.kind='stock' and q.sector<>'user') z),
      'offers',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid)),'mine',q.turn='emp','wage',(q.boss->>'wage')::bigint) order by q.id desc) from gm.offers q where pid=me and status='open'),'[]'));
  elsif vw='offer' then
    select * into o from gm.offers where id=arg::bigint and (pid=me or firm in(select id from gm.firms where owner=me)); if not found then return jsonb_build_object('gone',true); end if;
    return gm.offer_json(o,me)||jsonb_build_object('others',case when o.pid=me then coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid)),'wage',(q.boss->>'wage')::bigint,'stock',(q.boss->>'stock')::int,'left',gm.secs(q.expires))) from gm.offers q where q.pid=me and q.status='open' and q.id<>o.id),'[]') else '[]' end);
  elsif vw='company' then
    if f.id is null then return jsonb_build_object('none',true,'path',x.path,'inds',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'setup',setup,'fit',gm.fit(x.stats,id)) order by ord) from gm.inds)); end if;
    return jsonb_build_object('firm',gm.firm_json(f),'my_firms',(select jsonb_agg(jsonb_build_object('id',id,'name',name)) from gm.firms where owner=me and not closed),'stakes',case when f.cid is null then (select jsonb_agg(jsonb_build_object('name',gm.pname(pid),'qty',qty,'pct',round(100.0*qty/f.total,1)) order by qty desc) from gm.stakes where firm=f.id and qty>0) else (select jsonb_agg(jsonb_build_object('name',case when z.pid in(2,3) then '일반 주주' else gm.pname(z.pid) end,'qty',z.qty,'pct',round(100.0*z.qty/f.total,1)) order by z.qty desc) from (select case when pid=3 then 2 else pid end pid,sum(qty) qty from gm.holdings where cid=f.cid and qty>0 group by 1 order by 2 desc limit 6) z) end,
     'staff',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',coalesce(p.name,q.npc),'user',q.pid is not null,'online',p.seen_at>now()-interval '90 seconds','trait',q.trait,'title',gm.title_n(q.title),'power',round(gm.power(coalesce(q.stats,p.stats),f.ind),1),'luck',q.luck,'wage',q.wage,'bonus',q.bonus,'makes',round(gm.power(coalesce(q.stats,p.stats),f.ind)*gm.unit(f.ind)*q.luck,1),'costs',round(gm.job_pay(q),1),'ends_in',case when q.pid is null then null else q.ends-gm.day() end) order by q.id) from gm.jobs q left join gm.players p on p.id=q.pid where q.firm=f.id),'[]'),
     'apps',f.apps,'apps_free',f.apps_day<>gm.day(),'offices',(select jsonb_agg(jsonb_build_object('n',n,'name',t.name,'rent',t.rent,'dep',t.dep,'cap',t.cap) order by n) from generate_series(1,6) n,gm.office_t(n) t),
     'offers',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',gm.pname(q.pid),'mine',q.turn='boss','wage',(q.emp->>'wage')::bigint) order by q.id desc) from gm.offers q where q.firm=f.id and status='open'),'[]'),
     'seekers',coalesce((select jsonb_agg(jsonb_build_object('name',p.name,'power',round(gm.power(p.stats,f.ind),1),'fit',gm.fit(p.stats,f.ind),'job',coalesce((select coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid)) from gm.jobs q where q.pid=p.id),'구직 중'),'online',p.seen_at>now()-interval '90 seconds')) from (select * from gm.players where path='employee' and not npc and id<>me and not exists(select 1 from gm.jobs q where q.pid=gm.players.id and q.firm=f.id) order by gm.power(stats,f.ind) desc limit 12) p),'[]'),
     'ipo',(select jsonb_build_object('price',price,'shares',shares,'left',gm.secs(closes),'subs',(select coalesce(sum(qty),0) from gm.subs where ipo=q.id)) from gm.ipos q where firm=f.id and not done));
  elsif vw='bids' then
    return jsonb_build_object('ind',f.ind,'power',case when f.id is null then 0 else (select round(pw,1) from gm.firm_rate(f.id)) end,'list',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'ind',p.ind,'ind_name',(select name from gm.inds where id=p.ind),'client',p.client,'title',p.title,'budget',p.budget,'price',p.price,'by',case when p.firm is not null then (select name from gm.firms where id=p.firm) else p.npc end,'mine',p.firm is not null and p.firm=f.id,'bids',p.bids,'need',round(p.need,1),'left',gm.secs(p.closes),'ok',p.ind=f.ind,'chance',case when p.ind=f.ind then (select round(100*greatest(0.15,least(0.97,0.35+0.6*pw/p.need))) from gm.firm_rate(f.id)) end) order by (p.ind=f.ind) desc,p.closes) from gm.projects p where state='open' and closes>now()),'[]'),
     'work',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'client',p.client,'title',p.title,'price',p.price,'left',gm.secs(p.done_at),'chance',round(p.chance*100))) from gm.projects p where state='work' and firm=f.id),'[]'));
  elsif vw='futures' then
    return jsonb_build_object('list',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'cid',q.cid,'name',q2.name,'side',q.side,'lev',q.lev,'margin',q.margin,'entry',q.entry,'last',q2.last_price,'pnl',gm.fut_pnl(q),'liq',greatest(0,round(q.entry*(1-q.side*(case x.passive when 'heart' then 0.97 else 0.9 end)/q.lev)))::bigint)) from gm.futs q join gm.companies q2 on q2.id=q.cid where q.pid=me),'[]'),'crowd',(select jsonb_build_object('long',coalesce(sum(margin*lev) filter(where side=1),0),'short',coalesce(sum(margin*lev) filter(where side=-1),0)) from gm.futs where cid=arg),'liq_at',case x.passive when 'heart' then 97 else 90 end);
  elsif vw='estate' then
    return jsonb_build_object('areas',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'pct',round((idx/ref-1)*100,2)) order by ord) from gm.areas),'auctions',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'kind',a.kind,'title',a.title,'value',case when a.kind='court' then a.value end,'start',a.start,'top',a.top,'by',coalesce(gm.pname(a.top_pid),a.npc),'mine',a.top_pid is not null and a.top_pid=me,'min',coalesce(a.top+greatest(10000,a.top/100),a.start),'bids',a.bids,'left',gm.secs(a.closes),'units',(select units from gm.buildings where id=a.bld),'area',(select q.name from gm.areas q join gm.buildings b on b.area=q.id where b.id=a.bld),
       'items',case when a.kind='storage' then jsonb_array_length(a.data->'items') end,'seen',case when a.kind='storage' then a.data->'items'->0 end,'peek',case when a.kind='storage' then a.data->'items'->((a.data->'peek'->>(me::text))::int) end,'lo',a.data->'lo','hi',a.data->'hi','log',coalesce((select jsonb_agg(jsonb_build_object('who',l.who,'amt',l.amt) order by l.amt desc) from (select * from gm.auction_log where aid=a.id order by amt desc limit 4) l),'[]')) order by a.closes) from gm.auctions a where not a.done and a.closes>now()),'[]'),
     'mine',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'name',b.name,'value',gm.bval(b),'bought',b.bought,'units',b.units,'npc',b.npc,'pct',b.pct,'rent',gm.bval(b)*6/1000*b.pct/100/greatest(1,least(b.units,3))*3/b.units,'tenants',(select coalesce(jsonb_agg(jsonb_build_object('name',p.name,'miss',p.rent_miss)),'[]') from gm.players p where p.bld=b.id))) from gm.buildings b where b.owner=me),'[]'));
  elsif vw='meeting' then
    select * into v from gm.votes q where (arg='' or cid=arg) order by closed,id desc limit 1; if arg<>'' then w:=arg; else w:=coalesce(v.cid,'saebyeok'); end if; select * into c from gm.companies where id=w;
    return jsonb_build_object('cid',c.id,'company',c.name,'ceo',gm.pname(c.ceo),'ceo_me',c.ceo is not null and c.ceo=me,'total',c.total,'my_shares',coalesce((select qty from gm.holdings where cid=c.id and pid=me),0),'need',c.total/100,'vote',case when v.id is null then null else gm.vote_json(v,me) end,
     'holders',(select jsonb_agg(jsonb_build_object('name',z.nm,'pct',round(100.0*z.q/c.total,1)) order by z.q desc) from (select case when pid in(2,3) then '일반 주주' else gm.pname(pid) end nm,sum(qty) q from gm.holdings where cid=c.id and qty>0 group by 1 order by 2 desc limit 5) z),'live',coalesce((select jsonb_agg(jsonb_build_object('cid',q.cid,'name',(select name from gm.companies where id=q.cid),'left',gm.secs(q.closes_at))) from gm.votes q where not closed),'[]'),
     'online',(select count(*) from gm.players where not npc and seen_at>now()-interval '90 seconds'));
  elsif vw='messenger' then
    if arg<>'' then select * into y from gm.players where name_key=lower(arg) and not npc; return jsonb_build_object('with',y.name,'online',y.seen_at>now()-interval '90 seconds','msgs',coalesce((select jsonb_agg(jsonb_build_object('me',a=me,'body',body,'amount',amount,'ago',floor(extract(epoch from now()-at))::int) order by id) from (select * from gm.dms where (a=me and b=y.id) or (a=y.id and b=me) order by id desc limit 40) q),'[]')); end if;
    return jsonb_build_object('offers',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',case when q.pid=me then coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid)) else gm.pname(q.pid) end,'mine',(q.pid=me)=(q.turn='emp'),'wage',(case when q.pid=me then q.boss else q.emp end->>'wage')::bigint,'left',gm.secs(q.expires)) order by q.id desc) from gm.offers q where status='open' and (pid=me or firm in(select id from gm.firms where owner=me))),'[]'),
     'rooms',coalesce((select jsonb_agg(jsonb_build_object('name',z.name,'body',z.body,'online',z.o) order by z.id desc) from (select distinct on(p.id) p.name,d.body,d.id,p.seen_at>now()-interval '90 seconds' o from gm.dms d join gm.players p on p.id=case when d.a=me then d.b else d.a end where d.a=me or d.b=me order by p.id,d.id desc) z),'[]'),
     'people',coalesce((select jsonb_agg(jsonb_build_object('name',p.name,'online',p.seen_at>now()-interval '90 seconds','what',coalesce((select f3.name||' 대표' from gm.firms f3 where f3.id=p.firm_id and f3.owner=p.id),(select coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid))||' '||gm.title_n(q.title) from gm.jobs q where q.pid=p.id),'구직 중'))) from (select * from gm.players where not npc and id<>me and path is not null order by seen_at desc limit 20) p),'[]'));
  elsif vw='bank' then
    return jsonb_build_object('credit',x.credit,'loan',x.loan,'cap',gm.loan_cap(me),'rate',case when x.credit>=700 then 1.5 when x.credit>=500 then 2.0 else 3.5 end,'deposit',x.deposit,'free',gm.free_cash(me),'worth',gm.worth(me),'month_left',gm.month_left(),'ledger',coalesce((select jsonb_agg(jsonb_build_object('amount',amount,'reason',reason,'ago',floor(extract(epoch from now()-at))::int) order by id desc) from (select * from gm.ledger where pid=me order by id desc limit 20) q),'[]'));
  elsif vw='news' then
    return jsonb_build_object('rumors',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'cid',q.cid,'name',(select name from gm.companies where id=q.cid),'good',q.good,'body',q.body,'by',coalesce(gm.pname(q.pid),'익명'),'mine',q.pid is not null and q.pid=me,'left',gm.secs(q.ends),'yes',(select count(*) from gm.rumor_votes where rid=q.id and believe),'no',(select count(*) from gm.rumor_votes where rid=q.id and not believe),'my',(select believe from gm.rumor_votes where rid=q.id and pid=me),'sense',case when x.passive='sense' then case when q.truth then 60+q.id*7%25 else 40-q.id*7%25 end end) order by q.id desc) from gm.rumors q where not done),'[]'),
     'earnings',coalesce((select jsonb_agg(jsonb_build_object('cid',q.cid,'name',(select name from gm.companies where id=q.cid),'hint',q.hint,'left',gm.secs(q.at)) order by q.at) from gm.earnings q where not done),'[]'),'feed',coalesce((select jsonb_agg(jsonb_build_object('id',id,'kind',kind,'who',who,'body',body,'ago',floor(extract(epoch from now()-at))::int) order by id desc) from (select * from gm.feed where kind='news' order by id desc limit 30) q),'[]'),'wait',case when x.rumor_at is null then 0 else gm.secs(x.rumor_at+interval '10 minutes') end,
     'inds',(select jsonb_agg(jsonb_build_object('name',name,'demand',round(demand,2),'pct',round((demand/ref-1)*100,1)) order by demand/ref desc) from gm.inds));
  elsif vw='ipo' then
    return jsonb_build_object('free',gm.free_cash(me),'list',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',g.name,'ind_name',(select name from gm.inds where id=g.ind),'price',q.price,'shares',q.shares,'left',gm.secs(q.closes),'subs',(select coalesce(sum(qty),0) from gm.subs where ipo=q.id),'mine',(select qty from gm.subs where ipo=q.id and pid=me),'last_net',g.last_net,'owner',gm.pname(g.owner))) from gm.ipos q join gm.firms g on g.id=q.firm where not q.done),'[]'));
  elsif vw='rank' then
    return jsonb_build_object('kind',arg,'list',coalesce((select jsonb_agg(jsonb_build_object('rank',z.k,'name',z.name,'v',z.v,'me',z.id=me,'online',z.o,'what',z.wh) order by z.k,z.id) from (select *,rank() over(order by v desc) k from (select p.id,p.name,p.seen_at>now()-interval '90 seconds' o,coalesce((select f3.name||' 대표' from gm.firms f3 where f3.id=p.firm_id and f3.owner=p.id),(select coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid))||' '||gm.title_n(q.title) from gm.jobs q where q.pid=p.id),'구직 중') wh,
       (case arg when 'firm' then coalesce((select max(case when g.cid is null then gm.firm_value(g.id) else (select last_price::numeric*total from gm.companies where id=g.cid) end) from gm.firms g where g.owner=p.id and not g.closed),0) when 'wage' then coalesce((select sum(amount) from gm.ledger where pid=p.id and reason='월급'),0) when 'rev' then coalesce((select max((gm.firm_rate(g.id)).rev) from gm.firms g where g.owner=p.id and not g.closed),0)
         when 'hire' then coalesce((select count(*) from gm.jobs q join gm.firms g on g.id=q.firm where g.owner=p.id),0) when 'estate' then coalesce((select sum(gm.bval(b)) from gm.buildings b where b.owner=p.id),0) when 'stock' then coalesce((select sum((h2.qty-h2.short_qty)::bigint*c5.last_price-h2.loan) from gm.holdings h2 join gm.companies c5 on c5.id=h2.cid where h2.pid=p.id),0) when 'div' then coalesce((select sum(amount) from gm.ledger where pid=p.id and reason like '배당%'),0) when 'day' then coalesce((select sum(amount) from gm.ledger where pid=p.id and at>now()-interval '1 day'),0) else gm.worth(p.id) end)::bigint v from gm.players p where not p.npc and p.path is not null) q0 limit 50) z),'[]'));
  elsif vw='profile' then
    select * into y from gm.players where name_key=lower(arg) and not npc; if not found then return jsonb_build_object('gone',true); end if;
    return jsonb_build_object('name',y.name,'online',y.seen_at>now()-interval '90 seconds','me',y.id=me,'worth',gm.worth(y.id),'cash',y.cash+y.deposit,'stock',coalesce((select sum((h2.qty-h2.short_qty)::bigint*c5.last_price-h2.loan) from gm.holdings h2 join gm.companies c5 on c5.id=h2.cid where h2.pid=y.id),0),'estate',y.home_deposit+coalesce((select sum(gm.bval(b)) from gm.buildings b where b.owner=y.id),0),'loan',y.loan,'path',y.path,'home',(select name from gm.home_t(y.home)),'stats',y.stats,
     'firm',(select jsonb_build_object('name',g.name,'cid',g.cid,'ind_name',(select name from gm.inds where id=g.ind),'staff',(select count(*) from gm.jobs where firm=g.id)) from gm.firms g where g.id=y.firm_id and g.owner=y.id),'job',(select coalesce((select name from gm.firms where id=q.firm),(select name from gm.companies where id=q.cid))||' '||gm.title_n(q.title) from gm.jobs q where q.pid=y.id),'buildings',(select count(*) from gm.buildings where owner=y.id));
  end if;
  return '{}';
end $$;

-- 공개 함수 둘: 상태 받기와 행동하기 ------------------------------------------
create function public.gm_sync(p_token text,p_focus text default '-',p_full boolean default true,p_view text default '',p_arg text default '') returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); r jsonb; x gm.players; f bigint;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.')||'{"auth":false}'; end if;
  r:=public.gm_state(p_token,p_focus,p_full);
  if pg_try_advisory_xact_lock(7301) then
    begin perform gm.econ(); exception when others then insert into gm.errs(fn,msg) values('econ',sqlerrm); end;
    begin
      select * into x from gm.players where id=me; if x.path is not null then perform gm.life_tick(me); for f in select id from gm.firms where owner=me and not closed loop perform gm.firm_tick(f); end loop; perform gm.job_tick(me); end if;
    exception when others then insert into gm.errs(fn,msg) values('tick '||me,sqlerrm); end;
  end if;
  select * into x from gm.players where id=me;
  r:=r||jsonb_build_object('me',jsonb_build_object('name',x.name,'cash',x.cash,'free',gm.free_cash(me),'net_worth',gm.worth(me),'path',x.path,'unread',(select count(*) from gm.offers q where status='open' and ((pid=me and turn='emp') or (turn='boss' and firm in(select id from gm.firms where owner=me)))),'note_id',(select coalesce(max(id),0) from gm.notes where pid=me)));
  if p_full then r:=r||jsonb_build_object('chat',coalesce((select jsonb_agg(jsonb_build_object('id',id,'kind',kind,'who',who,'body',body,'me',pid=me) order by id) from (select * from gm.feed where kind='chat' order by id desc limit 30) q),'[]')); end if;
  if p_view<>'' then r:=r||jsonb_build_object('view',p_view,'arg',p_arg,'data',gm.view(me,p_view,p_arg)); end if;
  return r;
end $$;

create function public.gm_do(p_token text,p_fn text,p jsonb default '{}') returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); x gm.players; r jsonb;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.')||'{"auth":false}'; end if;
  if pg_column_size(p)>4000 then return gm.fail('보낸 내용이 너무 길어요.'); end if;
  perform gm.lock(); select * into x from gm.players where id=me; if x.path is null and p_fn<>'setup' then return gm.fail('먼저 시작 설정을 마쳐 주세요.'); end if;
  if p_fn='firm' and p->>'act'='switch' then update gm.players set firm_id=(p->>'id')::bigint where id=me and exists(select 1 from gm.firms where id=(p->>'id')::bigint and owner=me and not closed); return gm.ok('회사를 바꿔 보고 있어요.'); end if;
  r:=case p_fn when 'setup' then gm.do_setup(me,p) when 'offer' then gm.do_offer(me,p) when 'offer_act' then gm.do_offer_act(me,p) when 'quit' then gm.do_quit(me,p) when 'found' then gm.do_found(me,p) when 'firm' then gm.do_firm(me,p) when 'bid' then gm.do_bid(me,p)
    when 'act' then gm.do_act(me,p) when 'move' then gm.do_move(me,p) when 'bank' then gm.do_bank(me,p) when 'dm' then gm.do_dm(me,p) when 'fut' then gm.do_fut(me,p) when 'estate' then gm.do_estate(me,p) when 'rumor' then gm.do_rumor(me,p) when 'ipo' then gm.do_ipo(me,p) when 'vote' then gm.do_vote(me,p) else gm.fail('알 수 없는 요청이에요.') end;
  return r;
exception when invalid_text_representation or numeric_value_out_of_range or invalid_parameter_value then return gm.fail('입력한 값을 확인해 주세요.');
end $$;

do $$ declare s text; begin select pg_get_functiondef('public.gm_join(text,text)'::regprocedure) into s; s:=replace(s,'perform gm.news(nm||'', 지하철역 앞에서 0원으로 첫날을 시작했다.'');',''); execute s;
  select pg_get_functiondef('gm.advance(text)'::regprocedure) into s; s:=replace(s,'delete from gm.feed where id<(select max(id)-300 from gm.feed);','delete from gm.feed where at<now()-interval ''2 days'';'); execute s; end $$;

-- 집주인이 있는 방은 그 건물의 월세 비율로 낸다
do $$ declare s text; begin select pg_get_functiondef('gm.life_tick(bigint)'::regprocedure) into s;
  s:=replace(s,'if x.passive=''saver'' then r:=r*85/100; end if;','if x.passive=''saver'' then r:=r*85/100; end if; r:=r*coalesce((select pct from gm.buildings where id=x.bld),100)/100;'); if position('x.bld' in s)=0 then raise exception 'life_tick patch'; end if; execute s; end $$;

revoke all on all functions in schema gm from public;
do $$ declare f record; begin for f in select p.oid::regprocedure s from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'gm\_%' loop
  execute format('revoke all on function %s from public',f.s); execute format('grant execute on function %s to anon,authenticated',f.s); end loop; end $$;
