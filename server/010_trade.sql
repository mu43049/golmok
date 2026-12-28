-- 지분전쟁 7부: 돈벌이와 놀이. 007의 hooks에만 등록하고, 있던 함수는 꼭 필요한 곳만 조금 고친다. 모두 게임 안 가짜 돈이다.
create or replace function pg_temp.patch(f text,a text,b text) returns void language plpgsql as $$
declare s text; begin select pg_get_functiondef(f::regprocedure) into s; if position(a in s)=0 then raise exception 'patch % : %',f,a; end if; execute replace(s,a,b); end $$;

-- 한 달(현실 4시간)마다 비워지는 개인 한도와 장터 매너
create table gm.side(pid bigint primary key references gm.players on delete cascade, day bigint not null default 0, sold int not null default 0, runs int not null default 0, shifts int not null default 0, scratch int not null default 0, voted text, temp numeric not null default 36.5);
create function gm.side_of(me bigint) returns gm.side language plpgsql set search_path='' as $$
declare s gm.side; begin
  insert into gm.side(pid,day) values(me,gm.day()) on conflict do nothing;
  update gm.side set day=gm.day(),sold=0,runs=0,shifts=0,scratch=0,voted=null where pid=me and day<>gm.day();
  select * into s from gm.side where pid=me; return s; end $$;
create function gm.side_see(me bigint) returns gm.side language plpgsql stable set search_path='' as $$ -- 화면용: 고치지 않고 읽기만
declare s gm.side; begin select * into s from gm.side where pid=me;
  if s.pid is null then s.pid:=me; s.temp:=36.5; end if;
  if s.day is distinct from gm.day() then s.day:=gm.day(); s.sold:=0; s.runs:=0; s.shifts:=0; s.scratch:=0; s.voted:=null; end if; return s; end $$;
create function gm.chance(per_sec numeric,dt numeric) returns boolean language sql volatile set search_path='' as $$ select random()<1-exp(-per_sec*least(dt,1800))::float $$; -- 초당 확률을 지난 시간에 맞춘다
create function gm.fresh(p bigint) returns boolean language sql stable set search_path='' as $$ select coalesce(reborn_at>now()-interval '4 hours',false) from gm.players where id=p $$; -- 환생 직후에는 남에게 돈을 몰아주지 못한다
create function gm.won3(n numeric) returns text language sql immutable set search_path='' as $$ select case when abs(n)<1000000 then gm.won(trunc(n)::bigint)||'원' else gm.won2(n) end $$;
create function gm.npc_name() returns text language sql volatile set search_path='' as $$ select (array['당근밭토끼','신도시맘','대학가자취생','구도심할배','야근요정','고물상김씨','주말캠핑족','이사가는새댁','알뜰살뜰','미개봉사냥꾼','정리의달인','취미부자','골목대장','빈티지언니','퇴근길아저씨','수집가조씨'])[1+floor(random()*16)::int] $$;

-- ==================================================================== 1. 중고장터
create table gm.flea_kinds(id text primary key, name text not null, art text not null, base numeric not null, vol numeric not null default 0.0011, fake numeric not null default 0, price numeric not null, tgt numeric not null, ref numeric not null, ref_day bigint not null default 0,
  hist jsonb not null default '[]', hist_at timestamptz not null default 'epoch', drop_id bigint, live boolean not null default true, w numeric not null default 1);
insert into gm.flea_kinds(id,name,art,base,fake,w,price,tgt,ref) select id,name,art,base,fake,w,base,base,base from (values
 ('fan','고장 난 선풍기','prop_broken_fan',35000,0,1),('wire','구리선 한 묶음','prop_copper_wire',32000,0,1),('scrap','쓸 만한 고철','prop_scrap_metal',24000,0,0.7),('pig','도자기 저금통','ji_ps_saver',28000,0.05,1),('bee','꿀벌 인형','ji_ps_worker',42000,0.05,1),
 ('calc','공학용 계산기','ji_st_num',46000,0,1),('horn','확성기','ind_ad',52000,0,1),('cup','커피잔 세트','ind_cafe',58000,0.05,1),('cart','짐수레','ji_ac_street',64000,0,1),('gym','아령과 운동책','ji_life',72000,0,1),
 ('books','회의 탁자 세트','ji_ac_study',95000,0,1),('tools','공구 세트','ji_st_craft',120000,0.05,1),('lamp','초승달 조명','ji_ps_night',135000,0.05,1),('key','골동품 열쇠','ind_realtor',150000,0.2,0.8),('mic','무대용 마이크','ji_st_talk',165000,0.05,1),
 ('bag','여행 가방','ind_travel',190000,0.08,1),('lab','실험 기구 세트','ind_bio',210000,0,0.7),('monitor','퍼즐 모니터','ind_si',240000,0,1),('hammer','골동품 의사봉','ji_gavel',280000,0.2,0.7),('cup2','우승 트로피','ji_rank',300000,0.15,0.8),
 ('game','한정 게임기','ind_game',320000,0.08,1),('solar','태양광 판','ind_energy',335000,0,0.7),('sofa','안락 소파','ind_interior',380000,0,0.8),('glass','금테 모래시계','ji_time',420000,0.25,0.7),('safe','철제 금고','ind_finance',450000,0,0.7),
 ('card','미스터리 카드','prop_mystery_card',500000,0.35,0.7),('star','금별 브로치','ji_star',600000,0.3,0.6),('laptop','노트북','ji_st_dev',650000,0.05,0.8),('eye','외눈 목걸이','ji_ps_sense',700000,0.3,0.5),('cam','영화 카메라','ind_media',780000,0.1,0.5),
 ('gold','기념 금화','ji_coin',850000,0.28,0.5),('pc','조립 컴퓨터','ji_equip',900000,0,0.6),('armor','하트 갑옷','ji_ps_heart',950000,0.25,0.4),('scroll','옛 족자','ji_ac_license',1100000,0.35,0.4),('vend','중고 자판기','prop_vending',1250000,0,0.35),
 ('coat','명품 재킷','ind_fashion',1500000,0.32,0.35),('brief','명품 서류 가방','ji_company',2200000,0.35,0.3),('stall','포장마차 통째로','prop_stall',2400000,0,0.25)) v(id,name,art,base,fake,w);

create table gm.flea_items(id bigint generated always as identity primary key, kind text not null references gm.flea_kinds, grade int not null check(grade between 1 and 5), fake boolean not null default false, checked boolean not null default false,
  owner bigint references gm.players on delete cascade, npc text, cost bigint not null default 0, sale boolean not null default false, ask bigint, lim bigint, patience int not null default 3, line text, ends timestamptz, seller bigint, got_at timestamptz not null default now());
create index on gm.flea_items(owner); create index on gm.flea_items(sale,ends); create index on gm.flea_items(kind);
create table gm.flea_deals(id bigint generated always as identity primary key, item bigint not null references gm.flea_items on delete cascade, pid bigint references gm.players on delete cascade, npc text, amt bigint not null, top bigint, status text not null default 'open', at timestamptz not null default now(), ends timestamptz not null default now()+interval '3 minutes');
create index on gm.flea_deals(item,status); create index on gm.flea_deals(pid,status);
create table gm.flea_looks(item bigint references gm.flea_items on delete cascade, pid bigint references gm.players on delete cascade, real boolean not null, primary key(item,pid));
create table gm.flea_log(id bigint generated always as identity primary key, kind text not null, grade int not null, amt bigint not null, who text not null, at timestamptz not null default now());

create function gm.grade_n(g int) returns text language sql immutable set search_path='' as $$ select (array['새것','거의 새것','쓸 만함','많이 낡음','고장'])[g] $$;
create function gm.flea_val(price numeric,grade int,fake boolean) returns bigint language sql immutable set search_path='' as $$ select greatest(1000,round(price*(array[1.25,1.0,0.8,0.6,0.4])[grade]*case when fake then 0.12 else 1 end/1000)*1000)::bigint $$;
create function gm.flea_fee(v bigint) returns bigint language sql immutable set search_path='' as $$ select greatest(3000,v*3/1000*10/1000*1000)::bigint $$; -- 감정료: 시세의 3%

-- NPC 매물 하나
create function gm.flea_npc() returns void language plpgsql set search_path='' as $$
declare k gm.flea_kinds; g int; f boolean; v bigint; a bigint; r float:=random(); ln text;
begin
  select * into k from gm.flea_kinds where live order by -ln(greatest(1e-9,random()))/w limit 1; if not found then return; end if;
  g:=case when k.drop_id is not null then 1 when r<0.12 then 1 when r<0.42 then 2 when r<0.74 then 3 when r<0.92 then 4 else 5 end; f:=random()<k.fake; v:=gm.flea_val(k.price,g,false);
  a:=greatest(1000,round(v*case when f then 0.55+random()*0.45 when random()<0.22 then 0.7+random()*0.18 else 0.93+random()*0.4 end/1000)*1000);
  ln:=case when random()<(case when f then 0.7 else 0.35 end) then (array['급처합니다. 오늘만 이 값이에요','정품 맞아요. 믿고 사세요','선물 받았는데 안 써요','묻지 마시고 사세요','사진이랑 똑같아요'])[1+floor(random()*5)::int]
    else (array['영수증 있어요','직접 쓰던 거예요','이사 가서 정리해요','흠집은 사진에 다 있어요','동네 직거래만 해요'])[1+floor(random()*5)::int] end;
  insert into gm.flea_items(kind,grade,fake,npc,sale,ask,lim,patience,line,ends) values(k.id,g,f,gm.npc_name(),true,a,(a*(82+floor(random()*14)::int)/100000)*1000,2+floor(random()*3)::int,ln,now()+(120+random()*420)*interval '1 second');
end $$;

create function gm.flea_logit(k text,g int,a bigint,w text) returns void language sql set search_path='' as $$ insert into gm.flea_log(kind,grade,amt,who) values(k,g,a,w) $$;
-- 물건이 사는 사람에게 넘어간다. b가 null이면 NPC가 산 것이라 사라진다
create function gm.flea_move(i gm.flea_items,b bigint,amt bigint) returns void language plpgsql set search_path='' as $$
declare fee bigint:=amt*5/100;
begin
  if b is not null then perform gm.pay(b,-amt,'중고 구매'); end if;
  if i.owner is not null then
    perform gm.pay(i.owner,amt-fee,'중고 판매'); update gm.meta set tax=tax+fee where true;
    perform gm.side_of(i.owner); update gm.side set temp=least(99,temp+0.2),sold=sold+(b is null)::int where pid=i.owner;
  end if;
  update gm.flea_deals set status='gone' where item=i.id and status='open';
  if b is null then delete from gm.flea_items where id=i.id;
  else update gm.flea_items set owner=b,npc=null,cost=amt,sale=false,ask=null,lim=null,line=null,ends=null,seller=i.owner,checked=(i.checked and not i.fake),got_at=now() where id=i.id; perform gm.side_of(b); update gm.side set temp=least(99,temp+0.1) where pid=b; end if;
  perform gm.flea_logit(i.kind,i.grade,amt,coalesce(gm.pname(b),'동네 주민'));
end $$;

create function gm.do_flea(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; i gm.flea_items; k gm.flea_kinds; d gm.flea_deals; n bigint:=(p->>'amt')::bigint; v bigint; fee bigint; s gm.side; x gm.players; t int; ok_ boolean;
begin
  s:=gm.side_of(me); select * into x from gm.players where id=me;
  if a in('yes','no','up') then -- 들어온 제안에 답한다. 판매자만
    select * into d from gm.flea_deals where id=(p->>'id')::bigint for update; select * into i from gm.flea_items where id=d.item for update;
    if d.id is null or d.status<>'open' or d.ends<now() or not i.sale or i.owner is distinct from me then return gm.fail('이미 끝난 제안이에요.'); end if;
    select * into k from gm.flea_kinds where id=i.kind;
    if a='no' then update gm.flea_deals set status='no' where id=d.id; if d.pid is not null then perform gm.note(d.pid,'deal',x.name||'이(가) '||k.name||' '||gm.won3(d.amt)||' 제안을 거절했어요.','flea'); end if; return gm.ok('거절했어요.'); end if;
    if a='up' then -- 조금 더 달라고 한다. NPC에게만
      if d.npc is null then return gm.fail('유저에게는 값을 바꿔 올려서 답해 주세요.'); end if; if n is null or n<=d.amt or n>=i.ask then return gm.fail('제안보다 높고 파는 값보다 낮게 불러 주세요.'); end if;
      if n<=d.top then update gm.flea_deals set amt=n,ends=now()+interval '2 minutes' where id=d.id; return gm.ok('"음, 그 값이면 살게요." 이제 수락하면 팔려요.');
      elsif random()<0.5 then update gm.flea_deals set status='gone' where id=d.id; return gm.fail('"그럼 됐어요." 손님이 가 버렸어요.');
      else update gm.flea_deals set amt=greatest(amt,(amt+top)/2000*1000) where id=d.id returning amt into n; return gm.ok('"'||gm.won3(n)||'까지만 드릴게요."'); end if;
    end if;
    if d.pid is not null then
      if gm.free_cash(d.pid)<d.amt or (select count(*) from gm.flea_items where owner=d.pid)>=12 then update gm.flea_deals set status='gone' where id=d.id; return gm.fail('상대가 지금은 살 수 없어요.'); end if;
      perform gm.note(d.pid,'deal',x.name||'이(가) 제안을 받아들였어요. '||k.name||'을(를) '||gm.won3(d.amt)||'에 샀어요.','flea:mine');
    end if;
    perform gm.flea_move(i,d.pid,d.amt); return gm.ok(k.name||'을(를) '||gm.won3(d.amt)||'에 팔았어요. 수수료 5%를 뺐어요.');
  end if;
  select * into i from gm.flea_items where id=(p->>'id')::bigint for update; if not found then return gm.fail('이미 팔렸거나 내린 물건이에요.'); end if; select * into k from gm.flea_kinds where id=i.kind; v:=gm.flea_val(k.price,i.grade,false);
  if a in('buy','offer','look') then
    if not i.sale or i.ends<now() then return gm.fail('이미 팔렸거나 내린 물건이에요.'); end if; if i.owner=me then return gm.fail('내가 올린 물건이에요.'); end if;
    if a='look' then -- 눈으로 살피기. 물건마다 한 번, 숫자 능력이 높을수록 잘 맞는다
      if exists(select 1 from gm.flea_looks where item=i.id and pid=me) then return gm.fail('이미 살펴본 물건이에요.'); end if;
      ok_:=random()<least(0.9,0.62+coalesce((x.stats->>'num')::numeric,0)*0.02+case when x.passive='sense' then 0.1 else 0 end); insert into gm.flea_looks values(i.id,me,ok_<>i.fake);
      return gm.ok(case when ok_<>i.fake then '바느질과 도장이 멀쩡해요. 진품 같아요.' else '글씨체가 조금 이상해요. 가품일지도 몰라요.' end);
    end if;
    if (select count(*) from gm.flea_items where owner=me)>=12 then return gm.fail('창고가 꽉 찼어요. 물건은 12개까지예요.'); end if;
    if i.owner is not null and gm.fresh(me) and coalesce(n,i.ask)>v*12/10 then return gm.fail('환생하고 4시간 동안은 시세보다 비싸게 살 수 없어요.'); end if;
    if a='buy' then
      if (p->>'price')::bigint is distinct from i.ask then return gm.fail('그 사이 값이 '||gm.won3(i.ask)||'으로 바뀌었어요.'); end if;
      if gm.free_cash(me)<i.ask then return gm.fail('현금이 모자라요.'); end if;
      if i.owner is not null then perform gm.note(i.owner,'deal',x.name||'이(가) '||k.name||'을(를) '||gm.won3(i.ask)||'에 샀어요!','flea:mine'); end if;
      perform gm.flea_move(i,me,i.ask); return gm.ok(k.name||'을(를) '||gm.won3(i.ask)||'에 샀어요.');
    end if;
    -- 깎기 흥정
    if n is null or n<1000 then return gm.fail('부를 값을 적어 주세요.'); end if; if n>=i.ask then return gm.fail('파는 값보다 낮게 불러야 해요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    if exists(select 1 from gm.flea_deals where item=i.id and pid=me and status='ban') then return gm.fail('판매자가 나와는 거래하지 않겠대요.'); end if;
    if i.owner is not null then
      if exists(select 1 from gm.flea_deals where item=i.id and pid=me and status='open' and ends>now()) then return gm.fail('판매자가 아직 답하지 않았어요.'); end if;
      insert into gm.flea_deals(item,pid,amt) values(i.id,me,n); perform gm.note(i.owner,'deal',x.name||'이(가) '||k.name||'을(를) '||gm.won3(n)||'에 달래요.','flea:mine'); return gm.ok('제안을 보냈어요. 3분 안에 답이 와요.');
    end if;
    t:=round(coalesce((x.stats->>'talk')::numeric,0)); v:=i.lim*(1000-least(60,t*4))/1000; -- 말빨이 좋으면 바닥 값이 내려간다
    if n>=v then perform gm.flea_move(i,me,n); return gm.ok('"좋아요, 가져가세요." '||k.name||'을(를) '||gm.won3(n)||'에 샀어요.')||'{"done":true}'; end if;
    if i.patience<=1 or n<v*7/10 then insert into gm.flea_deals(item,pid,amt,status) values(i.id,me,n,'ban'); update gm.flea_items set patience=greatest(1,patience-1) where id=i.id; return gm.fail('"그 값에는 안 팔아요!" 판매자가 화가 났어요.'); end if;
    n:=greatest(v,(i.ask-(i.ask-v)*(30+floor(random()*35)::int)/100)/1000*1000); update gm.flea_items set ask=least(ask,n),patience=patience-1 where id=i.id;
    return gm.ok('"'||gm.won3(n)||'까지는 해 드릴게요." 내린 값은 다른 사람도 볼 수 있어요.');
  end if;
  if i.owner is distinct from me then return gm.fail('내 물건이 아니에요.'); end if;
  if a in('sell','price') then
    n:=n/100*100; if n is null or n<1000 or n>v*2 then return gm.fail('값은 1,000원부터 시세의 두 배('||gm.won3(v*2)||')까지예요.'); end if;
    if not i.sale and (select count(*) from gm.flea_items where owner=me and sale)>=6 then return gm.fail('한 번에 여섯 개까지 올릴 수 있어요.'); end if;
    update gm.flea_items set sale=true,ask=n,line=left(btrim(regexp_replace(coalesce(p->>'line',line,''),'[[:cntrl:]]+',' ','g')),30),ends=now()+interval '1 hour' where id=i.id;
    if i.sale then update gm.flea_deals set status='gone' where item=i.id and status='open'; end if; return gm.ok(k.name||'을(를) '||gm.won3(n)||'에 올렸어요.');
  elsif a='pull' then update gm.flea_items set sale=false,ask=null,ends=null where id=i.id; update gm.flea_deals set status='gone' where item=i.id and status='open'; return gm.ok('내렸어요.');
  elsif a='check' then
    if i.checked then return gm.fail('이미 감정한 물건이에요.'); end if; fee:=gm.flea_fee(v); if gm.free_cash(me)<fee then return gm.fail('감정료 '||gm.won3(fee)||'이 필요해요.'); end if;
    perform gm.pay(me,-fee,'물건 감정'); update gm.flea_items set checked=true where id=i.id; return gm.ok(case when i.fake then '가품이에요! 속았어요.' else '진품이에요. 감정서가 붙었어요.' end)||jsonb_build_object('fake',i.fake);
  elsif a='report' then
    if not i.checked or not i.fake or i.seller is null then return gm.fail('감정에서 가품으로 나온, 유저에게 산 물건만 신고할 수 있어요.'); end if; if i.got_at<now()-interval '4 hours' then return gm.fail('산 지 4시간이 지나 신고할 수 없어요.'); end if;
    -- 속여 판 사람은 신용과 매너가 깎이고, 받은 돈의 절반을 가진 현금 안에서 물어 준다
    n:=greatest(0,least(i.cost/2,gm.free_cash(i.seller))); if n>0 then perform gm.pay(i.seller,-n,'가품 배상'); perform gm.pay(me,n,'가품 배상'); end if;
    update gm.players set credit=greatest(100,credit-25) where id=i.seller; perform gm.side_of(i.seller); update gm.side set temp=greatest(0,temp-6) where pid=i.seller; update gm.flea_items set seller=null where id=i.id;
    perform gm.note(i.seller,'deal',x.name||'이(가) 가품 판매로 신고했어요. '||gm.won3(n)||'을 물어 주고 신용이 떨어졌어요.','flea'); perform gm.news('중고장터에서 가품 '||k.name||'을(를) 판 '||gm.pname(i.seller)||'이(가) 신고당했다.'); return gm.ok('신고했어요. '||gm.won3(n)||'을 돌려받았어요.');
  elsif a='junk' then -- 고물상은 바로 사 주지만 싸고, 가품도 알아본다
    n:=gm.flea_val(k.price,i.grade,i.fake)*55/100; perform gm.pay(me,n,'고물상에 넘김'); delete from gm.flea_items where id=i.id;
    return gm.ok(case when i.fake and not i.checked then '"이거 가품인데?" ' else '' end||'고물상에 '||gm.won3(n)||'에 넘겼어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.flea_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare i record; r numeric; q numeric; v bigint; n int; who text; s gm.side;
begin
  update gm.flea_kinds set ref=price,ref_day=gm.day() where ref_day<>gm.day();
  update gm.flea_kinds set price=greatest(base*0.4,least(base*2.4,price*(1+gm.rnd()*vol*sqrt(dt))+(tgt-price)*(1-exp(-0.0008*dt)))) where live;
  update gm.flea_kinds set hist=case when jsonb_array_length(hist)>=40 then hist-0 else hist end||to_jsonb(round(price)::bigint),hist_at=now() where live and hist_at<now()-interval '1 minute';
  if gm.chance(0.004,dt) then -- 유행: 한 물건의 값이 한동안 오르거나 내린다
    update gm.flea_kinds set tgt=base*(0.65+random()*0.85) where id=(select id from gm.flea_kinds where live order by random() limit 1) returning * into i;
    if i.tgt>i.base*1.3 then perform gm.news('중고장터에서 '||i.name||' 찾는 사람이 갑자기 늘었다.'); elsif i.tgt<i.base*0.75 then perform gm.news(i.name||', 중고장터에 매물이 쏟아졌다.'); end if;
  end if;
  delete from gm.flea_items where owner is null and ends<now(); update gm.flea_items set sale=false,ask=null,ends=null where sale and ends<now();
  update gm.flea_deals set status='gone' where status='open' and ends<now(); delete from gm.flea_deals where status<>'open' and at<now()-interval '1 hour'; delete from gm.flea_log where at<now()-interval '1 hour';
  select count(*) into n from gm.flea_items where owner is null and sale; for q in 1..least(6,18-n) loop if n<10 or gm.chance(0.09,dt) then perform gm.flea_npc(); end if; end loop;
  -- 싼 매물은 다른 주민도 노린다. 유저가 올린 물건도 값이 맞으면 산다
  for i in select f.*,k.price kp,k.name kn from gm.flea_items f join gm.flea_kinds k on k.id=f.kind where f.sale loop
    v:=gm.flea_val(i.kp,i.grade,false); r:=i.ask::numeric/v;
    if i.owner is null then if gm.chance(case when i.fake then 0 when r<0.88 then 0.012 when r<1 then 0.004 else 0.0008 end,dt) then perform gm.flea_logit(i.kind,i.grade,i.ask,gm.npc_name()); delete from gm.flea_items where id=i.id; end if; continue; end if;
    if random()>0.12*greatest(1,dt) then continue; end if; -- 유저 물건은 가끔만 자세히 본다. 아래 확률은 그만큼 키워 둔다
    s:=gm.side_see(i.owner); q:=greatest(1,least(8.3,8.3/greatest(1,dt)))*case when s.sold<15 then 1 when s.sold<40 then 0.4 else 0.12 end*greatest(0.3,least(1.4,s.temp/36.5)); -- 많이 팔수록 찾는 사람이 줄어든다
    if i.fake and not i.checked then q:=q*0.8; end if;
    if gm.chance(q*(case when r<=0.85 then 0.06 when r<=0.95 then 0.03 when r<=1.02 then 0.014 when r<=1.12 then 0.004 when r<=1.25 then 0.0008 else 0 end),dt) then
      if i.fake and random()<0.5 then perform gm.side_of(i.owner); update gm.side set temp=greatest(0,temp-1) where pid=i.owner; perform gm.note(i.owner,'deal',gm.npc_name()||': '||i.kn||', 이거 가품 같은데요? 안 살래요.','flea:mine'); continue; end if;
      who:=gm.npc_name(); perform gm.note(i.owner,'deal',who||'이(가) '||i.kn||'을(를) '||gm.won3(i.ask)||'에 샀어요!','flea:mine');
      perform gm.flea_move((select f from gm.flea_items f where f.id=i.id),null,i.ask);
      if i.fake and random()<0.35 then update gm.players set credit=greatest(100,credit-10) where id=i.owner; update gm.side set temp=greatest(0,temp-3) where pid=i.owner; perform gm.note(i.owner,'deal',who||'이(가) 가품이었다고 소문을 냈어요. 신용이 떨어졌어요.','flea'); end if;
    elsif r>0.95 and r<1.7 and gm.chance(q*0.007,dt) and not exists(select 1 from gm.flea_deals where item=i.id and pid is null and status='open') then -- 깎아 달라는 제안
      v:=greatest(1000,round(v*(0.8+random()*0.2)/1000)*1000); if v<i.ask then who:=gm.npc_name(); insert into gm.flea_deals(item,npc,amt,top) values(i.id,who,v,v*(100+floor(random()*9)::int)/100); perform gm.note(i.owner,'deal',who||'이(가) '||i.kn||'을(를) '||gm.won3(v)||'에 달래요.','flea:mine'); end if;
    end if;
  end loop;
end $$;

create function gm.flea_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$
declare s gm.side:=gm.side_see(me);
begin
  return jsonb_build_object('temp',s.temp,'sold',s.sold,'free',gm.free_cash(me),
   'market',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'name',k.name,'art',k.art,'kind',k.id,'grade',i.grade,'grade_n',gm.grade_n(i.grade),'ask',i.ask,'val',gm.flea_val(k.price,i.grade,false),'by',coalesce(gm.pname(i.owner),i.npc),'user',i.owner is not null,'mine',i.owner=me,'temp',coalesce((select temp from gm.side where pid=i.owner),36.5),
      'cert',i.checked and not i.fake,'line',i.line,'left',gm.secs(i.ends),'look',(select l.real from gm.flea_looks l where l.item=i.id and l.pid=me),'risky',k.fake>=0.15,'wait',exists(select 1 from gm.flea_deals d where d.item=i.id and d.pid=me and d.status='open'),'ban',exists(select 1 from gm.flea_deals d where d.item=i.id and d.pid=me and d.status='ban')) order by (i.owner is not null) desc,i.id desc)
      from (select * from gm.flea_items where sale and ends>now() order by (owner is not null) desc,id desc limit 40) i join gm.flea_kinds k on k.id=i.kind),'[]'),
   'mine',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'name',k.name,'art',k.art,'grade',i.grade,'grade_n',gm.grade_n(i.grade),'cost',i.cost,'val',gm.flea_val(k.price,i.grade,i.checked and i.fake),'pct',round((k.price/k.ref-1)*100,1),'spark',k.hist,'sale',i.sale,'ask',i.ask,'left',case when i.sale then gm.secs(i.ends) end,'checked',i.checked,'fake',i.checked and i.fake,'fee',gm.flea_fee(gm.flea_val(k.price,i.grade,false)),'can_report',i.checked and i.fake and i.seller is not null and i.got_at>now()-interval '4 hours','junk',gm.flea_val(k.price,i.grade,i.checked and i.fake)*55/100,
      'deals',coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'by',coalesce(gm.pname(d.pid),d.npc),'user',d.pid is not null,'amt',d.amt,'left',gm.secs(d.ends)) order by d.amt desc) from gm.flea_deals d where d.item=i.id and d.status='open' and d.ends>now()),'[]')) order by i.sale desc,i.id desc) from gm.flea_items i join gm.flea_kinds k on k.id=i.kind where i.owner=me),'[]'),
   'kinds',(select jsonb_agg(jsonb_build_object('id',k.id,'name',k.name,'art',k.art,'price',round(k.price/100)*100,'pct',round((k.price/k.ref-1)*100,1),'spark',k.hist,'lim',k.drop_id is not null) order by abs(k.price/k.ref-1) desc) from gm.flea_kinds k where k.live),
   'log',coalesce((select jsonb_agg(jsonb_build_object('name',k.name,'grade_n',gm.grade_n(l.grade),'amt',l.amt,'who',l.who,'ago',floor(extract(epoch from now()-l.at))::int) order by l.id desc) from (select * from gm.flea_log order by id desc limit 6) l join gm.flea_kinds k on k.id=l.kind),'[]'));
end $$;
do $$ begin for i in 1..14 loop perform gm.flea_npc(); end loop; end $$;

create function gm.flea_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ -- 감정하지 않은 가품은 아직 진품 값으로 센다. 속은 줄 모르니까
#variable_conflict use_column
begin return (select coalesce(sum(gm.flea_val(k.price,i.grade,i.checked and i.fake)),0)::bigint from gm.flea_items i join gm.flea_kinds k on k.id=i.kind where i.owner=p); end $$;
create function gm.flea_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.flea_items where owner=p; delete from gm.flea_deals where pid=p; update gm.flea_items set seller=null where seller=p; delete from gm.side where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','flea','do_flea',0),('view','flea','flea_view',0),('tick','flea','flea_tick',101),('reborn','flea','flea_reborn',90);

-- ==================================================================== 2. 리셀: 한정판 선착순 발매
create table gm.drops(id bigint generated always as identity primary key, kind text not null references gm.flea_kinds, name text not null, art text not null, price bigint not null, qty int not null, stock int not null, want int not null, opens timestamptz not null, closes timestamptz not null, state text not null default 'soon' check(state in('soon','open','done')), out_at timestamptz);
create index on gm.drops(state);
create table gm.drop_buys(id bigint generated always as identity primary key, did bigint not null references gm.drops on delete cascade, pid bigint references gm.players on delete cascade, who text not null, ms int not null, unique(did,pid)); 
create function gm.drop_new(secs numeric) returns void language plpgsql set search_path='' as $$
declare r float:=random(); t text[]; nm text; pr bigint; m numeric; i bigint; q int;
begin
  q:=1+floor(random()*10)::int; t:=array[(array['굿즈 꾸러미','점퍼','게임기','꿀벌 인형','머그잔','모래시계','카드팩','여행 가방','달 조명','별 배지'])[q],(array['ind_shop','ind_fashion','ind_game','ji_ps_worker','ind_cafe','ji_time','prop_mystery_card','ind_travel','ji_ps_night','ji_star'])[q]];
  nm:=(array['골목x낭만','새벽 한정','도트공방','별빛엔터','졸음커피 십주년','밤샘게임즈','달동네','구름항공'])[1+floor(random()*8)::int]||' '||t[1];
  pr:=(round((90000+random()*random()*620000)/10000)*10000)::bigint; m:=case when r<0.25 then 0.65+random()*0.3 when r<0.78 then 1.08+random()*0.45 else 1.6+random()*0.9 end; q:=4+floor(random()*6)::int;
  insert into gm.drops(kind,name,art,price,qty,stock,want,opens,closes) values('fan',nm,t[2],pr,q,q,20+floor(random()*60)::int+(m*60)::int,now()+secs*interval '1 second',now()+secs*interval '1 second'+interval '60 seconds') returning id into i;
  insert into gm.flea_kinds(id,name,art,base,vol,fake,price,tgt,ref,ref_day,drop_id,live,w) values('d'||i,nm,t[2],pr*m,0.003,0.25,pr*m,pr*m,pr,gm.day(),i,false,1.2); update gm.drops set kind='d'||i where id=i;
end $$;
create function gm.do_resell(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare d gm.drops; n int; ms_ int;
begin
  select * into d from gm.drops where id=(p->>'id')::bigint for update; if not found then return gm.fail('없는 발매예요.'); end if;
  if clock_timestamp()<d.opens then return gm.fail('아직 안 열렸어요!'); end if;
  if d.state='done' or d.stock<=0 or d.closes<now() then return gm.fail('품절이에요. 한발 늦었어요.'); end if;
  if exists(select 1 from gm.drop_buys where did=d.id and pid=me) then return gm.fail('한 사람에 하나씩이에요.'); end if;
  if gm.free_cash(me)<d.price then return gm.fail('현금 '||gm.won3(d.price)||'이 필요해요.'); end if;
  if (select count(*) from gm.flea_items where owner=me)>=12 then return gm.fail('창고가 꽉 찼어요. 물건은 12개까지예요.'); end if;
  ms_:=least(999999,round(extract(epoch from clock_timestamp()-d.opens)*1000))::int;
  perform gm.pay(me,-d.price,'한정판 구매'); insert into gm.drop_buys(did,pid,who,ms) values(d.id,me,gm.pname(me),ms_);
  insert into gm.flea_items(kind,grade,checked,owner,cost) values(d.kind,1,true,me,d.price); update gm.flea_kinds set live=true where id=d.kind;
  update gm.drops set state=case when stock<=1 then 'done' else 'open' end,out_at=case when stock<=1 then now() end,stock=stock-1 where id=d.id;
  return gm.ok(d.name||' 구매 성공! '||round(ms_/1000.0,2)||'초 만에 잡았어요.')||'{"got":true}';
end $$;
create function gm.resell_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare d gm.drops; n int;
begin
  if not exists(select 1 from gm.drops where state<>'done') then perform gm.drop_new((300+random()*300)::numeric); end if;
  for d in select * from gm.drops where state<>'done' loop
    if d.state='soon' then update gm.drops set want=want+floor(random()*3*least(dt,10))::int where id=d.id;
      if d.opens<=now() then update gm.drops set state='open' where id=d.id; update gm.flea_kinds set live=true where id=d.kind; perform gm.news('[발매] '||d.name||' '||d.qty||'개 한정 판매가 열렸다.'); d.state:='open';
      elsif d.opens<=now()+interval '60 seconds' and d.opens+dt*interval '1 second'>now()+interval '60 seconds' then insert into gm.notes(pid,kind,body,link) select id,'play',d.name||' 발매까지 1분 남았어요.','resell' from gm.players where not npc and path is not null and seen_at>now()-interval '90 seconds'; end if; end if;
    if d.state='open' then
      -- 열리고 1초쯤 뒤부터 다른 주민들이 채 간다
      n:=least(d.stock,case when extract(epoch from now()-d.opens)<1.5 then 0 else floor(random()*2.2*least(dt,20))::int end);
      if n>0 then insert into gm.drop_buys(did,who,ms) select d.id,gm.npc_name(),(extract(epoch from now()-d.opens)*1000-random()*900)::int from generate_series(1,n); end if;
      update gm.drops set stock=d.stock-n,state=case when d.stock-n<=0 or closes<now() then 'done' else 'open' end,out_at=case when d.stock-n<=0 or closes<now() then now() end where id=d.id;
    end if;
  end loop;
  update gm.flea_kinds set tgt=greatest(base*0.45,least(base*2.2,tgt*(0.75+random()*0.5))) where drop_id is not null and live and gm.chance(0.004,dt); -- 한정판 시세는 크게 출렁인다
  if random()<0.01 then delete from gm.flea_items i using gm.flea_kinds k where k.id=i.kind and i.owner is null and k.drop_id<(select max(id)-12 from gm.drops); -- 오래된 한정판은 아무도 안 가졌을 때 사라진다
    delete from gm.flea_log l using gm.flea_kinds k where k.id=l.kind and k.drop_id<(select max(id)-12 from gm.drops); 
    delete from gm.drops z where z.state='done' and z.id<(select max(id)-12 from gm.drops) and not exists(select 1 from gm.flea_items where kind=z.kind);
    delete from gm.flea_kinds k where drop_id is not null and not exists(select 1 from gm.drops where id=k.drop_id) and not exists(select 1 from gm.flea_items where kind=k.id); end if;
end $$;
create function gm.resell_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'slots',(select count(*) from gm.flea_items where owner=me),
   'now',(select jsonb_build_object('id',d.id,'name',d.name,'art',d.art,'price',d.price,'qty',d.qty,'stock',d.stock,'want',d.want,'state',case when d.state='soon' and d.opens<=now() then 'open' else d.state end,'ms',greatest(0,round(extract(epoch from d.opens-clock_timestamp())*1000)),'got',exists(select 1 from gm.drop_buys where did=d.id and pid=me),
       'price_now',case when d.opens<=now() then (select gm.flea_val(price,1,false) from gm.flea_kinds where id=d.kind) end) from gm.drops d where state<>'done' or out_at>now()-interval '20 seconds' order by (state='done'),id limit 1),
   'who',coalesce((select jsonb_agg(jsonb_build_object('who',b.who,'ms',b.ms,'me',b.pid=me,'user',b.pid is not null) order by b.ms) from gm.drop_buys b where did=(select max(id) from gm.drops where opens<=now())),'[]'),
   'past',coalesce((select jsonb_agg(jsonb_build_object('name',d.name,'art',d.art,'price',d.price,'now',gm.flea_val(k.price,1,false),'spark',k.hist,'mine',(select count(*) from gm.flea_items where owner=me and kind=d.kind)) order by d.id desc) from (select * from gm.drops where state='done' order by id desc limit 8) d join gm.flea_kinds k on k.id=d.kind),'[]'))); end $$;
insert into gm.hooks(kind,name,fn,ord) values('act','resell','do_resell',0),('view','resell','resell_view',0),('tick','resell','resell_tick',102);
do $$ declare i int; begin for i in 1..3 loop perform gm.drop_new(1); update gm.drops set state='done',stock=0,opens=now()-interval '1 hour',closes=now()-interval '1 hour',out_at=now()-interval '1 hour' where state='soon'; end loop; update gm.flea_kinds set live=true where drop_id is not null; perform gm.drop_new(240); end $$;

-- ==================================================================== 3. 배달 콜
create table gm.riders(pid bigint primary key references gm.players on delete cascade, bike int not null default 1, stars numeric not null default 4.0, cnt int not null default 0, earned bigint not null default 0);
create table gm.calls(id bigint generated always as identity primary key, shop text not null, dest text not null, area text not null, art text not null, km numeric not null, pay bigint not null, secs int not null, night boolean not null default false, ends timestamptz not null, pid bigint references gm.players on delete cascade, npc text, state text not null default 'open' check(state in('open','run','done','gone')), took timestamptz, seed int not null default floor(random()*1000000)::int);
create index on gm.calls(state,ends); create index on gm.calls(pid,state);
create function gm.bike_t(n int) returns table(name text,cost bigint,mul numeric,speed numeric,hp int) language sql immutable set search_path='' as $$
  select * from (values('두 발',0::bigint,1.0,1.0,2),('자전거',150000,1.15,1.12,2),('낡은 스쿠터',500000,1.35,1.25,3),('배달 오토바이',1200000,1.6,1.4,3),('전기 오토바이',2500000,1.9,1.55,4),('대형 오토바이',5000000,2.2,1.7,5)) v(name,cost,mul,speed,hp) offset n-1 limit 1 $$;
create function gm.city_mul(k text) returns numeric language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select 1::numeric); end $$; -- 13번 도시 사건에서 다시 정한다
create function gm.do_delivery(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; s gm.side; r gm.riders; c gm.calls; b record; hit int; el numeric; need numeric; st int; pay_ bigint; al boolean:=coalesce(p->>'route','')='alley'; tm numeric; ex text:='';
begin
  s:=gm.side_of(me); insert into gm.riders(pid) values(me) on conflict do nothing; select * into r from gm.riders where pid=me for update; select * into b from gm.bike_t(r.bike);
  if a='bike' then
    if r.bike>=6 then return gm.fail('가장 좋은 오토바이예요.'); end if; select * into b from gm.bike_t(r.bike+1); if gm.free_cash(me)<b.cost then return gm.fail(gm.won3(b.cost)||'이 필요해요.'); end if;
    perform gm.pay(me,-b.cost,'오토바이'); update gm.riders set bike=bike+1 where pid=me; return gm.ok(b.name||'을(를) 샀어요. 더 빠르고 배달료도 '||round((b.mul-1)*100)||'% 더 받아요.');
  end if;
  select * into c from gm.calls where id=(p->>'id')::bigint for update; if not found then return gm.fail('사라진 콜이에요.'); end if;
  if a='take' then
    if c.state<>'open' or c.ends<now() then return gm.fail(gm.josa(case when c.pid is not null then gm.pname(c.pid)||'이(가) 먼저 잡았어요!' else '다른 기사가 먼저 잡았어요!' end)); end if;
    if s.runs>=20 then return gm.fail('이번 달 배달 20번을 다 했어요. 다음 달에 다시 할 수 있어요.'); end if;
    if exists(select 1 from gm.calls where pid=me and state='run') then return gm.fail('지금 하는 배달부터 끝내세요.'); end if;
    update gm.calls set state='run',pid=me,took=now() where id=c.id; update gm.side set runs=runs+1 where pid=me; return gm.ok('콜을 잡았어요!')||jsonb_build_object('id',c.id);
  end if;
  if c.pid is distinct from me or c.state<>'run' then return gm.fail('이미 끝난 배달이에요.'); end if;
  if a='drop' then update gm.calls set state='gone' where id=c.id; update gm.riders set stars=greatest(1,stars*0.9+0.1) where pid=me; return gm.ok('배달을 포기했어요. 별점이 떨어졌어요.'); end if;
  if a='done' then -- 화면이 부딪힌 횟수를 보낸다. 걸린 시간은 서버가 잰다
    hit:=(p->>'hits')::int; if hit is null or hit<0 or hit>50 then return gm.fail('배달 결과를 확인할 수 없어요.'); end if;
    el:=extract(epoch from now()-c.took); need:=(9+c.km*3)/b.speed*case when al then 0.75 else 1 end; if hit<=b.hp and el<need*0.9 then return gm.fail('너무 빨리 끝났어요. 길을 끝까지 달려야 해요.'); end if;
    if hit>b.hp then st:=1; ex:=' 넘어져서 음식이 쏟아졌어요.'; else st:=greatest(1,5-least(3,hit)-case when el>c.secs then 2 else 0 end); if el>c.secs then ex:=' 늦어서 깎였어요.'; elsif hit=0 then ex:=' 한 번도 안 부딪혔어요!'; end if; end if;
    pay_:=(round(c.pay*b.mul*(array[0.2,0.6,0.8,0.95,1.1])[st]*case when al then 1.08 else 1 end*(0.9+r.stars*0.025)*gm.city_mul('deliver')/100)*100)::bigint;
    update gm.calls set state='done' where id=c.id; update gm.riders set stars=greatest(1,least(5,round(stars*0.9+st*0.1,2))),cnt=cnt+1,earned=earned+pay_ where pid=me returning * into r; perform gm.pay(me,pay_,'배달료');
    return gm.ok('배달료 '||gm.won3(pay_)||'을 받았어요.'||ex)||jsonb_build_object('stars',st,'pay',pay_);
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.delivery_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare i int; n int; k numeric; ar gm.areas; z int; nt boolean:=extract(hour from now() at time zone 'Asia/Seoul') not between 7 and 20;
begin
  update gm.calls set state='gone',npc='다른 기사' where state='open' and (ends<now() or gm.chance(0.018,dt)); -- NPC 기사도 콜을 채 간다
  update gm.calls set state='gone' where state='run' and took<now()-interval '5 minutes'; delete from gm.calls where state in('gone','done') and ends<now()-interval '10 minutes';
  select count(*) into n from gm.calls where state='open';
  for i in 1..5-n loop if n+i<=2 or gm.chance(0.3,dt) then
    select * into ar from gm.areas order by random() limit 1; k:=round((0.8+random()*3.7)::numeric,1); z:=1+floor(random()*8)::int;
    insert into gm.calls(shop,dest,area,art,km,pay,secs,night,ends) values((array['바삭치킨','졸음커피','달빛제과','삼각김밥천국','골목 국밥','알뜰마트','별점 떡볶이','한밤 족발'])[z],ar.name||' '||(array['원룸 3층','아파트 12층','PC방','사무실','편의점 앞','공원 벤치','옥탑방','병원 로비'])[1+floor(random()*8)::int],ar.name,(array['prop_parcel_normal','ind_cafe','prop_parcel_fragile','ind_retail','prop_stall','prop_parcel_normal','prop_stall','prop_parcel_cold'])[z],
      k,(round((9000+k*3600)*(0.85+random()*0.4)*case when nt then 1.15 else 1 end/100)*100)::bigint,(26+k*5)::int,nt,now()+(14+random()*30)*interval '1 second');
  end if; end loop;
end $$;
create function gm.delivery_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'runs',(gm.side_see(me)).runs,'max',20,'month_left',gm.month_left(),'bike',r.bike,'stars',r.stars,'cnt',r.cnt,'earned',r.earned,'mul',b.mul,'speed',b.speed,'hp',b.hp,'boost',gm.city_mul('deliver'),
   'bikes',(select jsonb_agg(jsonb_build_object('n',n,'name',t.name,'cost',t.cost,'mul',t.mul,'speed',t.speed,'hp',t.hp) order by n) from generate_series(1,6) n,gm.bike_t(n) t),
   'list',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'shop',c.shop,'dest',c.dest,'art',c.art,'km',c.km,'pay',round(c.pay*b.mul*(0.9+r.stars*0.025)*gm.city_mul('deliver')/100)*100,'secs',c.secs,'night',c.night,'left',gm.secs(c.ends)) order by c.id) from gm.calls c where state='open' and ends>now()),'[]'),
   'run',(select jsonb_build_object('id',c.id,'shop',c.shop,'dest',c.dest,'art',c.art,'km',c.km,'secs',c.secs,'gone',extract(epoch from now()-c.took),'time',round((9+c.km*3)/b.speed,1),'seed',c.seed) from gm.calls c where pid=me and state='run'),
   'top',coalesce((select jsonb_agg(jsonb_build_object('name',gm.pname(q.pid),'cnt',q.cnt,'stars',q.stars,'bike',(select name from gm.bike_t(q.bike)))) from (select * from gm.riders where cnt>0 order by cnt desc limit 5) q),'[]'))
  from (select coalesce(x.bike,1) bike,coalesce(x.stars,4.0) stars,coalesce(x.cnt,0) cnt,coalesce(x.earned,0) earned from (select 1) o left join gm.riders x on x.pid=me) r, gm.bike_t(r.bike) b); end $$;
create function gm.delivery_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce((select sum(t.cost)/2 from gm.riders r,generate_series(1,r.bike) n,gm.bike_t(n) t where r.pid=p),0)::bigint); end $$;
create function gm.delivery_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.riders where pid=p; delete from gm.calls where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','delivery','do_delivery',0),('view','delivery','delivery_view',0),('tick','delivery','delivery_tick',103),('reborn','delivery','delivery_reborn',91);

-- ==================================================================== 4. 알바: 문제는 서버가 내고 서버가 채점한다
create table gm.shifts(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, kind text not null check(kind in('load','store')), q jsonb not null, at timestamptz not null default now(), done boolean not null default false);
create index on gm.shifts(pid,done);
create function gm.shift_bin(x jsonb) returns int language sql immutable set search_path='' as $$ select case when (x->>'kg')::int>=20 then 3 when x->>'t'='cold' then 1 when x->>'t'='frag' then 2 else 0 end $$; -- 무거운 것이 먼저, 그다음 냉장·취급주의
create function gm.do_alba(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; s gm.side; x gm.shifts; q jsonb:='[]'; i int; n int; good int:=0; e jsonb; v int; el numeric; pay_ bigint; st jsonb; tot int; it jsonb; k int; pr int[]:=array[1200,1700,2500,900,3400,4800,1500,2200]; nm text[]:=array['삼각김밥','컵라면','도시락','생수','과자','맥주','커피','우유']; perfect boolean;
begin
  s:=gm.side_of(me); select stats into st from gm.players where id=me;
  if a='start' then
    if coalesce(p->>'kind','') not in('load','store') then return gm.fail('알바를 골라 주세요.'); end if; if s.shifts>=10 then return gm.fail('이번 달 알바 10번을 다 했어요. 다음 달에 다시 할 수 있어요.'); end if;
    if p->>'kind'='load' then for i in 1..20 loop q:=q||jsonb_build_array(jsonb_build_object('t',(array['norm','norm','cold','frag'])[1+floor(random()*4)::int],'kg',case when random()<0.27 then 20+floor(random()*15)::int else 2+floor(random()*17)::int end)); end loop;
    else for i in 1..8 loop it:='[]'; tot:=0; for n in 1..1+floor(random()*3)::int loop k:=1+floor(random()*8)::int; v:=1+floor(random()*2)::int; it:=it||jsonb_build_array(jsonb_build_object('n',nm[k],'p',pr[k],'c',v)); tot:=tot+pr[k]*v; end loop;
      v:=case when random()<0.4 then (tot/1000+1)*1000 when tot<10000 and random()<0.7 then 10000 when tot<20000 then (tot/5000+1)*5000 else (tot/10000+1)*10000 end; if random()<0.35 then v:=v+tot%1000; end if; -- 잔돈을 맞춰 주는 손님
      q:=q||jsonb_build_array(jsonb_build_object('items',it,'cash',v)); end loop; end if;
    update gm.shifts set done=true where pid=me and not done; update gm.side set shifts=shifts+1 where pid=me; insert into gm.shifts(pid,kind,q) values(me,p->>'kind',q) returning id into i;
    delete from gm.shifts where pid=me and done and at<now()-interval '1 hour'; return gm.ok()||jsonb_build_object('id',i,'q',q);
  elsif a='done' then
    select * into x from gm.shifts where id=(p->>'id')::bigint and pid=me for update; if not found or x.done then return gm.fail('이미 끝난 알바예요.'); end if; update gm.shifts set done=true where id=x.id;
    if jsonb_typeof(p->'ans') is distinct from 'array' or jsonb_array_length(p->'ans')>jsonb_array_length(x.q) then return gm.fail('답을 확인할 수 없어요.'); end if;
    n:=jsonb_array_length(p->'ans'); el:=extract(epoch from now()-x.at); if el<n*(case x.kind when 'load' then 0.45 else 1.5 end) then return gm.fail('사람이 할 수 없는 속도예요. 일당을 받지 못했어요.'); end if;
    if el>(case x.kind when 'load' then 60 else 100 end) then return gm.fail('시간이 너무 지나 일당을 받지 못했어요.'); end if;
    for i in 0..n-1 loop e:=x.q->i; v:=(p->'ans'->>i)::int; if v is null then continue; end if;
      if x.kind='load' then if v=gm.shift_bin(e) then good:=good+1; end if;
      else select sum((z->>'p')::int*(z->>'c')::int) into tot from jsonb_array_elements(e->'items') z; if v=(e->>'cash')::int-tot then good:=good+1; end if; end if; end loop;
    tot:=jsonb_array_length(x.q); perfect:=good=tot; pay_:=round((case x.kind when 'load' then 1600 else 4000 end)*greatest(0,good-(n-good))*(1+least(20,coalesce((st->>case x.kind when 'load' then 'body' else 'num' end)::numeric,0))*0.02)*case when perfect then 1.25 else 1 end/100)::bigint*100;
    if pay_>0 then perform gm.pay(me,pay_,case x.kind when 'load' then '상하차 일당' else '편의점 일당' end); end if;
    return gm.ok(good||' / '||tot||' 맞혔어요. 일당 '||gm.won3(pay_)||case when perfect then ', 만점 보너스까지 받았어요!' else '을 받았어요.' end)||jsonb_build_object('good',good,'pay',pay_,'perfect',perfect);
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.alba_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('shifts',(gm.side_see(me)).shifts,'max',10,'month_left',gm.month_left(),'body',coalesce((stats->>'body')::numeric,0),'num',coalesce((stats->>'num')::numeric,0),
   'load',round(20*1600*1.25*(1+least(20,coalesce((stats->>'body')::numeric,0))*0.02)/100)*100,'store',round(8*4000*1.25*(1+least(20,coalesce((stats->>'num')::numeric,0))*0.02)/100)*100,
   'got',coalesce((select sum(amount) from gm.ledger where pid=me and reason in('상하차 일당','편의점 일당') and at>to_timestamp(gm.day()*14400)),0)) from gm.players where id=me); end $$;
create function gm.alba_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.shifts where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','alba','do_alba',0),('view','alba','alba_view',0),('reborn','alba','alba_reborn',92);

-- ==================================================================== 5. 채굴기
create table gm.rigs(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, model int not null check(model between 1 and 5), lv int not null default 1, cool int not null default 0, cid text not null, live boolean not null default true, broke boolean not null default false,
  heat numeric not null default 20, hp numeric not null default 100, mined numeric not null default 0, bill numeric not null default 0, warned boolean not null default false, at timestamptz not null default now(), cooled timestamptz);
create index on gm.rigs(pid); create index on gm.rigs(at) where live;
create function gm.rig_t(n int) returns table(name text,cost bigint,rate numeric,watt numeric,mins numeric) language sql immutable set search_path='' as $$ -- rate: 코인이 제값일 때 초당 캐는 돈, watt: 초당 전기료, mins: 식히지 않으면 멈추기까지
  select * from (values('중고 그래픽카드',800000::bigint,24.0,7.0,45.0),('조립 채굴기',3000000,92.0,27.0,40.0),('전문 채굴기',10000000,310.0,92.0,35.0),('수랭 채굴기',35000000,1100.0,320.0,50.0),('컨테이너 채굴장',120000000,3800.0,1100.0,40.0)) v(name,cost,rate,watt,mins) offset n-1 limit 1 $$;
create function gm.rig_rate(r gm.rigs) returns numeric language sql stable set search_path='' as $$ select t.rate*(1+0.15*(r.lv-1))*case when r.heat>=70 then 0.6 else 1 end from gm.rig_t(r.model) t $$;
create function gm.rig_up(r gm.rigs) returns bigint language sql stable set search_path='' as $$ select (round(t.cost*0.2*power(1.28,r.lv-1)/10000)*10000)::bigint from gm.rig_t(r.model) t $$;
create function gm.rig_fix(r gm.rigs) returns bigint language sql stable set search_path='' as $$ select greatest(10000,(round(t.cost*case when r.broke then 0.12 else 0.05 end*(1.2-r.hp/100)/10000)*10000))::bigint from gm.rig_t(r.model) t $$;
-- 밀린 시간만큼 캔다. 열이 70을 넘으면 느려지고 85부터 고장 날 수 있고 100이면 멈춘다
create function gm.rig_sync(i bigint) returns gm.rigs language plpgsql set search_path='' as $$
declare r gm.rigs; t record; dt numeric; up numeric; a numeric; b numeric; hot numeric; g numeric; c gm.companies; bs numeric;
begin
  select * into r from gm.rigs where id=i for update; if r.id is null or not r.live or r.broke then update gm.rigs set at=now(),heat=greatest(20,heat-extract(epoch from now()-at)*0.05) where id=i returning * into r; return r; end if;
  dt:=extract(epoch from now()-r.at); if dt<1 then return r; end if; select * into t from gm.rig_t(r.model); select * into c from gm.companies where id=r.cid; if c.id is null then select * into c from gm.companies where kind='coin' order by ord limit 1; r.cid:=c.id; end if;
  up:=80/(t.mins*60*(1+0.3*r.cool)); dt:=least(dt,(100-r.heat)/up); -- 100에 닿으면 거기서 멈춘다
  a:=greatest(0,least(dt,(70-r.heat)/up)); b:=dt-a; hot:=greatest(0,least(b,(r.heat+up*dt-85)/up)); g:=t.rate*(1+0.15*(r.lv-1)); bs:=greatest(1,coalesce(c.base,c.last_price));
  r.mined:=r.mined+g*(a+b*0.6)/bs; r.bill:=r.bill+t.watt*(1+0.1*(r.lv-1))*dt; r.hp:=round(greatest(0,r.hp-dt*0.0007-hot*0.01),3); r.heat:=least(100,r.heat+up*dt);
  if hot>0 and random()<1-exp(-hot*0.0007*(1.6-r.hp/125))::float then r.broke:=true; perform gm.note(r.pid,'play',t.name||'이(가) 열을 못 이기고 고장 났어요!','miner');
  elsif r.heat>=99.9 then r.heat:=100; r.live:=false; perform gm.note(r.pid,'play',t.name||'이(가) 너무 뜨거워서 멈췄어요. 식혀 주세요.','miner');
  elsif r.heat>=78 and not r.warned then r.warned:=true; perform gm.note(r.pid,'play',t.name||' 열이 '||round(r.heat)||'도예요. 식히지 않으면 멈춰요.','miner'); end if;
  update gm.rigs set mined=r.mined,bill=r.bill,hp=r.hp,heat=r.heat,broke=r.broke,live=r.live,warned=r.warned,cid=r.cid,at=now() where id=i returning * into r; return r;
end $$;
create function gm.do_miner(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; r gm.rigs; t record; n int; v bigint; q int; c gm.companies; b bigint; nm text;
begin
  if a='buy' then
    n:=(p->>'n')::int; if n is null or n not between 1 and 5 then return gm.fail('기계를 골라 주세요.'); end if; select * into t from gm.rig_t(n); select * into c from gm.companies where id=p->>'cid' and kind='coin'; if not found then return gm.fail('캘 코인을 골라 주세요.'); end if;
    if (select count(*) from gm.rigs where pid=me)>=4 then return gm.fail('기계는 네 대까지 둘 수 있어요.'); end if; if gm.free_cash(me)<t.cost then return gm.fail(gm.won3(t.cost)||'이 필요해요.'); end if;
    perform gm.pay(me,-t.cost,'채굴기'); insert into gm.rigs(pid,model,cid) values(me,n,c.id); return gm.ok(t.name||'을(를) 들여놨어요. '||c.name||'을(를) 캐기 시작해요.');
  end if;
  r:=gm.rig_sync((select id from gm.rigs where id=(p->>'id')::bigint and pid=me)); if r.id is null then return gm.fail('내 기계가 아니에요.'); end if; select * into t from gm.rig_t(r.model); select * into c from gm.companies where id=r.cid;
  if a='cool' then -- 직접 식히기: 누를 때마다 9도. 1초에 여섯 번까지만 센다
    n:=greatest(1,least(12,coalesce((p->>'n')::int,1))); if r.cooled is not null then n:=least(n,ceil(extract(epoch from now()-r.cooled)*6)::int); end if; if n<=0 then return gm.ok(); end if;
    if r.heat<=20 then return gm.fail('이미 시원해요.'); end if;
    update gm.rigs set heat=greatest(20,heat-9*n),warned=false,cooled=now(),live=live or (not broke and heat-9*n<60) where id=r.id returning * into r; return gm.ok()||jsonb_build_object('heat',round(r.heat));
  elsif a='fix' then v:=gm.rig_fix(r); if r.hp>=99 and not r.broke then return gm.fail('고칠 곳이 없어요.'); end if; if gm.free_cash(me)<v then return gm.fail('수리비 '||gm.won3(v)||'이 필요해요.'); end if;
    perform gm.pay(me,-v,'채굴기 수리'); update gm.rigs set hp=100,broke=false,live=true,heat=least(heat,40),warned=false,at=now() where id=r.id; return gm.ok('고쳤어요. 다시 돌아가요.');
  elsif a in('up','cooler') then
    if a='up' and r.lv>=10 or a='cooler' and r.cool>=5 then return gm.fail('가장 높은 단계예요.'); end if; v:=case a when 'up' then gm.rig_up(r) else (round(t.cost*0.08*(r.cool+1)/10000)*10000)::bigint end; if gm.free_cash(me)<v then return gm.fail(gm.won3(v)||'이 필요해요.'); end if;
    perform gm.pay(me,-v,'채굴기 강화'); if a='up' then update gm.rigs set lv=lv+1 where id=r.id; return gm.ok('성능을 '||(r.lv+1)||'단계로 올렸어요.'); else update gm.rigs set cool=cool+1 where id=r.id; return gm.ok('냉각 장치를 '||(r.cool+1)||'단계로 올렸어요. 열이 천천히 올라요.'); end if;
  elsif a='power' then if r.broke then return gm.fail('고장 났어요. 먼저 고쳐야 해요.'); end if; if not r.live and r.heat>=60 then return gm.fail('아직 뜨거워요. 60도 아래로 식혀 주세요.'); end if; update gm.rigs set live=not live,at=now() where id=r.id; return gm.ok(case when r.live then '껐어요. 저절로 천천히 식어요.' else '켰어요.' end);
  elsif a='coin' then select * into c from gm.companies where id=p->>'cid' and kind='coin'; if not found or c.id=r.cid then return gm.fail('바꿀 코인을 골라 주세요.'); end if; if r.mined*coalesce((select last_price from gm.companies where id=r.cid),0)>=1000 then return gm.fail('캔 코인을 먼저 꺼내 주세요.'); end if; update gm.rigs set cid=c.id,mined=0 where id=r.id; return gm.ok('이제 '||c.name||'을(를) 캐요.');
  elsif a in('sell','take') then -- 캔 것을 바로 팔거나 코인으로 받는다. 전기료를 먼저 낸다
    b:=ceil(r.bill)::bigint; v:=trunc(r.mined*c.last_price*0.98)::bigint; q:=floor(r.mined)::int;
    if a='sell' then if v<1 then return gm.fail('아직 캔 게 없어요.'); end if; if v-b<0 and gm.free_cash(me)<b-v then return gm.fail('전기료 '||gm.won3(b)||'을 낼 돈이 모자라요.'); end if;
      perform gm.pay(me,v,'채굴 수입'); if b>0 then perform gm.pay(me,-b,'채굴 전기료'); end if; update gm.rigs set mined=0,bill=0 where id=r.id; return gm.ok(gm.won3(v)||'에 팔고 전기료 '||gm.won3(b)||'을 냈어요.')||jsonb_build_object('got',v-b);
    else if q<1 then return gm.fail('코인 한 개가 다 모이면 받을 수 있어요.'); end if; if gm.free_cash(me)<b then return gm.fail('전기료 '||gm.won3(b)||'을 낼 돈이 모자라요.'); end if;
      if exists(select 1 from gm.holdings where cid=c.id and pid=me and short_qty>0) then return gm.fail('그 코인을 공매도 중이라 받을 수 없어요.'); end if; -- 코인 총량은 그대로: 시장 물량에서 나온다
      update gm.holdings set qty=qty-q where cid=c.id and pid=3 and qty>=q; if not found then return gm.fail('지금은 시장에 코인이 모자라요. 바로 팔아 주세요.'); end if;
      insert into gm.holdings(cid,pid,qty) values(c.id,me,q) on conflict(cid,pid) do update set qty=gm.holdings.qty+q; if b>0 then perform gm.pay(me,-b,'채굴 전기료'); end if; update gm.rigs set mined=mined-q,bill=0 where id=r.id; return gm.ok(c.name||' '||gm.won(q)||'개를 받았어요. 전기료 '||gm.won3(b)||'을 냈어요.'); end if;
  elsif a='scrap' then v:=trunc(t.cost*0.45*r.hp/100)::bigint+trunc(r.mined*c.last_price*0.98)::bigint-ceil(r.bill)::bigint; if v<0 and gm.free_cash(me)<-v then return gm.fail('전기료를 낼 돈이 모자라요.'); end if; delete from gm.rigs where id=r.id; perform gm.pay(me,v,'채굴기 처분'); return gm.ok(t.name||'을(를) 처분했어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.miner_tick(dt numeric) returns void language plpgsql set search_path='' as $$ declare i bigint; begin for i in select id from gm.rigs where live and not broke and at<now()-interval '20 seconds' order by at limit 12 loop perform gm.rig_sync(i); end loop; end $$;
create function gm.miner_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'rigs',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'model',r.model,'name',t.name,'lv',r.lv,'cool',r.cool,'live',r.live,'broke',r.broke,'heat',round(least(100,r.heat+case when r.live and not r.broke then extract(epoch from now()-r.at)*80/(t.mins*60*(1+0.3*r.cool)) else 0 end),1),'hp',round(r.hp),'cid',c.id,'coin',c.name,'last',c.last_price,'ref',c.ref_price,
      'mined',round(r.mined,4),'worth',trunc(r.mined*c.last_price*0.98+case when r.live and not r.broke then extract(epoch from now()-r.at)*gm.rig_rate(r)*c.last_price/greatest(1,c.base)*0.98 else 0 end),'rate',case when r.live and not r.broke then round(gm.rig_rate(r)*c.last_price/greatest(1,c.base)*0.98,1) else 0 end,'bill',ceil(r.bill),'watt',round(t.watt*(1+0.1*(r.lv-1)),1),'up',gm.rig_up(r),'cooler',round(t.cost*0.08*(r.cool+1)/10000)*10000,'fix',gm.rig_fix(r),'mins',round(greatest(0,100-r.heat)/80*t.mins*(1+0.3*r.cool)),'scrap',trunc(t.cost*0.45*r.hp/100)) order by r.id) from gm.rigs r join gm.companies c on c.id=r.cid,gm.rig_t(r.model) t where r.pid=me),'[]'),
   'models',(select jsonb_agg(jsonb_build_object('n',n,'name',t.name,'cost',t.cost,'rate',t.rate,'watt',t.watt,'mins',t.mins) order by n) from generate_series(1,5) n,gm.rig_t(n) t),
   'coins',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'last',last_price,'pct',round((last_price::numeric/ref_price-1)*100,1),'eff',round(last_price/greatest(1,base)*100)) order by last_price/greatest(1,base) desc) from gm.companies where kind='coin'))); end $$;
create function gm.miner_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce(sum(t.cost*0.45*r.hp/100+r.mined*coalesce(c.last_price,0)*0.98-r.bill),0)::bigint from gm.rigs r left join gm.companies c on c.id=r.cid,gm.rig_t(r.model) t where r.pid=p); end $$;
create function gm.miner_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.rigs where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','miner','do_miner',0),('view','miner','miner_view',0),('tick','miner','miner_tick',104),('reborn','miner','miner_reborn',93);

-- ==================================================================== 6. 지수 상품
-- 유저 회사는 빼고 처음부터 있던 종목으로만 계산한다. 값 = 어제까지 값 × (1 + 배수 × 오늘 기준가 대비 수익률)
create table gm.idx_base(cid text primary key, sec text not null, p0 numeric not null); -- 오늘 기준가
insert into gm.idx_base select id,sector,last_price from gm.companies where sector<>'user';
create table gm.idx_sec(id text primary key, name text not null, v numeric not null default 1, day bigint not null, hist jsonb not null default '[]', hist_at timestamptz not null default 'epoch', ord int not null);
create table gm.idx(id text primary key, sec text not null references gm.idx_sec, lev int not null check(lev in(1,2,-1,-2)), close numeric not null default 10000);
create index on gm.idx(sec);
create table gm.idx_pos(pid bigint references gm.players on delete cascade, idx text references gm.idx, qty bigint not null check(qty>0), cost bigint not null, at timestamptz not null default now(), primary key(pid,idx));
insert into gm.idx_sec(id,name,day,ord) select v.id,v.name,gm.day(),v.ord from (values('all','낭만 종합',0),('food','식품 유통',1),('logi','물류',2),('tech','기술',3),('game','게임',4),('build','건설',5),('fin','금융',6),('ent','엔터',7),('auto','자동차',8),('bio','바이오',9),('energy','에너지',10),('coin','코인',11)) v(id,name,ord);
insert into gm.idx(id,sec,lev) select s.id||l,s.id,l from gm.idx_sec s,unnest('{1,2,-1,-2}'::int[]) l;
create function gm.idx_name(i gm.idx) returns text language sql stable set search_path='' as $$ select name||case i.lev when 1 then '' when 2 then ' 2배' when -1 then ' 인버스' else ' 인버스 2배' end from gm.idx_sec where id=i.sec $$;
create function gm.idx_px(i gm.idx) returns bigint language sql stable set search_path='' as $$ select greatest(1,round(i.close*greatest(0.02,1+i.lev*(v-1))))::bigint from gm.idx_sec where id=i.sec $$;
create function gm.index_tick(dt numeric) returns void language plpgsql set search_path='' as $$
begin
  -- 체결가와 호가의 가운데를 써서 주문 하나로 값을 밀지 못하게 한다. 종목마다 같은 무게
  update gm.idx_sec s set v=q.v from (with c as(select b.sec,(case when co.qmid>0 then (co.last_price+co.qmid)/2.0 else co.last_price end)/greatest(1,b.p0) r from gm.idx_base b join gm.companies co on co.id=b.cid) select sec,avg(r) v from c group by sec union all select 'all',avg(r) from c where sec<>'coin') q where q.sec=s.id;
  if exists(select 1 from gm.idx_sec where day<>gm.day()) then -- 날이 바뀌면 오늘 수익률을 값에 이어 붙이고 새 기준가를 잡는다
    update gm.idx i set close=greatest(1,i.close*greatest(0.02,1+i.lev*(s.v-1))) from gm.idx_sec s where s.id=i.sec;
    update gm.idx_base b set p0=(case when co.qmid>0 then (co.last_price+co.qmid)/2.0 else co.last_price end) from gm.companies co where co.id=b.cid; update gm.idx_sec set v=1,day=gm.day() where true;
    update gm.idx i set close=close*100 where close<100 and not exists(select 1 from gm.idx_pos where idx=i.id); -- 너무 작아진 상품은 아무도 없을 때 다시 맞춘다
  end if;
  if exists(select 1 from gm.idx_sec where hist='[]') then -- 처음 한 번은 지난 봉으로 채운다
    update gm.idx_sec s set hist=q.h from (select sec,jsonb_agg(round(r*10000) order by t) h from (select case when g=1 then 'all' else b.sec end sec,k.t,avg(k.c/greatest(1,b.p0)) r from gm.candles k join gm.idx_base b on b.cid=k.cid cross join generate_series(0,1) g where k.t>now()-interval '45 minutes' and (g=0 or b.sec<>'coin') group by 1,2,g having count(*)>=0.7*(select count(*) from gm.idx_base y where case when g=1 then y.sec<>'coin' else y.sec=min(b.sec) end)) z group by sec) q where q.sec=s.id and s.hist='[]'; end if;
  update gm.idx_sec s set hist=case when jsonb_array_length(hist)>=60 then hist-0 else hist end||to_jsonb(gm.idx_px(i)),hist_at=now() from gm.idx i where i.sec=s.id and i.lev=1 and s.hist_at<now()-interval '1 minute';
end $$;
create function gm.do_index(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare i gm.idx; q bigint:=(p->>'qty')::bigint; px bigint; c bigint; fee bigint; h gm.idx_pos; a text:=p->>'act';
begin
  select * into i from gm.idx where id=p->>'id'; if not found then return gm.fail('없는 상품이에요.'); end if; if q is null or q<1 or q>100000000 then return gm.fail('수량을 확인해 주세요.'); end if;
  px:=gm.idx_px(i); c:=px*q; fee:=ceil(c*0.0015)::bigint; select * into h from gm.idx_pos where pid=me and idx=i.id for update;
  if a='buy' then
    if coalesce(h.cost,0)+c>200000000 then return gm.fail('한 상품에는 2억원까지 넣을 수 있어요.'); end if; if gm.free_cash(me)<c+fee then return gm.fail('현금이 모자라요. 수수료까지 '||gm.won3(c+fee)||'이 필요해요.'); end if;
    perform gm.pay(me,-(c+fee),'지수 상품 매수'); insert into gm.idx_pos(pid,idx,qty,cost) values(me,i.id,q,c) on conflict(pid,idx) do update set qty=gm.idx_pos.qty+q,cost=gm.idx_pos.cost+c,at=now(); return gm.ok(gm.idx_name(i)||' '||gm.won(q)||'주를 '||gm.won3(c)||'에 샀어요.');
  elsif a='sell' then
    if h.pid is null or h.qty<q then return gm.fail('가진 수량이 모자라요.'); end if; if h.at>now()-interval '30 seconds' then return gm.fail('산 지 30초가 지나야 팔 수 있어요.'); end if;
    if h.qty=q then delete from gm.idx_pos where pid=me and idx=i.id; else update gm.idx_pos set qty=qty-q,cost=cost-(h.cost*q/h.qty) where pid=me and idx=i.id; end if;
    perform gm.pay(me,c-fee,'지수 상품 매도'); c:=c-fee-h.cost*q/h.qty; return gm.ok(gm.idx_name(i)||' '||gm.won(q)||'주를 팔았어요. '||case when c>=0 then gm.won3(c)||' 벌었어요.' else gm.won3(-c)||' 잃었어요.' end);
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.index_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'month_left',gm.month_left(),'list',(select jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'pct',round((s.v-1)*100,2),'hist',s.hist,'items',(select jsonb_agg(jsonb_build_object('id',i.id,'lev',i.lev,'name',gm.idx_name(i),'px',gm.idx_px(i),'pct',round((s.v-1)*100*i.lev,2)) order by abs(i.lev),-i.lev) from gm.idx i where i.sec=s.id)) order by s.ord) from gm.idx_sec s),
   'mine',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'sec',i.sec,'name',gm.idx_name(i),'qty',p.qty,'cost',p.cost,'px',gm.idx_px(i),'val',gm.idx_px(i)*p.qty,'wait',gm.secs(p.at+interval '30 seconds')) order by gm.idx_px(i)*p.qty desc) from gm.idx_pos p join gm.idx i on i.id=p.idx where p.pid=me),'[]'))); end $$;
create function gm.index_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce(sum(gm.idx_px(i)*h.qty),0)::bigint from gm.idx_pos h join gm.idx i on i.id=h.idx where h.pid=p); end $$;
create function gm.index_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.idx_pos where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','index','do_index',0),('view','index','index_view',0),('tick','index','index_tick',105),('reborn','index','index_reborn',94);

-- ==================================================================== 7. 유저 대출과 사채  /  8. 주식 대여
create table gm.ploans(id bigint generated always as identity primary key, lender bigint references gm.players on delete cascade, npc text, amt bigint not null check(amt>0), rate int not null, owed bigint not null, mins int not null, coll int not null default 0, state text not null default 'open' check(state in('open','live','late','done','bad','gone')),
  borrower bigint references gm.players on delete cascade, bnpc text, cid text, cqty int not null default 0, at timestamptz not null default now(), due timestamptz, dun int not null default 0, dun_at timestamptz, press_at timestamptz);
create index on gm.ploans(state,due); create index on gm.ploans(lender,state); create index on gm.ploans(borrower,state); create index on gm.ploans(cid) where state in('live','late');
create table gm.slends(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, cid text not null, qty int not null check(qty>0), accrued numeric not null default 0, total numeric not null default 0, at timestamptz not null default now(), since timestamptz not null default now(), back timestamptz);
create index on gm.slends(pid,cid); create index on gm.slends(at);
-- 담보로 잡혔거나 빌려준 주식. 가진 주식(holdings)에는 그대로 있고 팔거나 줄 수만 없다
create function gm.locked(p bigint,c text) returns int language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select (coalesce((select sum(cqty) from gm.ploans where borrower=p and cid=c and state in('live','late')),0)+coalesce((select sum(qty) from gm.slends where pid=p and cid=c),0))::int); end $$;
select pg_temp.patch('gm.free_shares(bigint,text)','else 0 end','else 0 end - case when p in(2,3) then 0 else gm.locked(p,c) end');
select pg_temp.patch('public.gm_order(text,text,text,integer,integer,text)','if coalesce(h.short_qty,0)>0 then return gm.fail(''공매도한 주식을 먼저 갚아 주세요.''); end if;','if coalesce(h.short_qty,0)>0 then return gm.fail(''공매도한 주식을 먼저 갚아 주세요.''); end if;
      if gm.locked(me,c.id)>0 then return gm.fail(''담보로 맡기거나 빌려준 종목은 신용으로 살 수 없어요.''); end if;');
create function gm.lock_ok(me bigint,c text,q int) returns text language plpgsql stable set search_path='' as $$ -- 묶을 수 있는지. 문제가 있으면 그 이유
declare h gm.holdings; begin select * into h from gm.holdings where cid=c and pid=me; if h.pid is null or q is null or q<1 then return '맡길 주식을 골라 주세요.'; end if;
  if h.loan>0 or exists(select 1 from gm.orders where cid=c and pid=me and side='buy' and mode='margin') then return '신용으로 산 종목은 맡길 수 없어요.'; end if;
  if gm.free_shares(me,c)<q then return '맡길 수 있는 주식은 '||gm.won(greatest(0,gm.free_shares(me,c)))||'주예요.'; end if; return null; end $$;
-- 주식 q주를 받는다. 공매도 중이면 주식 대신 그 값을 돈으로 받는다
create function gm.give_shares(f bigint,t bigint,c text,q int) returns int language plpgsql set search_path='' as $$
declare n int; to_ bigint:=t; begin select least(q,qty) into n from gm.holdings where cid=c and pid=f; if coalesce(n,0)<=0 then return 0; end if;
  if t is null or exists(select 1 from gm.holdings where cid=c and pid=t and short_qty>0) then to_:=2; end if;
  update gm.holdings set qty=qty-n where cid=c and pid=f; insert into gm.holdings(cid,pid,qty) values(c,to_,n) on conflict(cid,pid) do update set qty=gm.holdings.qty+n;
  if t is not null and to_=2 then perform gm.pay(t,n::bigint*(select last_price from gm.companies where id=c),'담보 처분'); end if; return n; end $$;

create function gm.shark_t(n int) returns table(name text,amt bigint,mins int,rate int,credit int,coll int) language sql immutable set search_path='' as $$
  select * from (values('급전 박여사',1000000::bigint,60,10,400,0),('사채 구실장',3000000,240,25,550,0),('담보 대부 한강금고',50000000,720,30,0,130)) v(name,amt,mins,rate,credit,coll) offset n-1 limit 1 $$;
create function gm.loan_pay(l gm.ploans) returns void language plpgsql set search_path='' as $$ -- 다 갚았다
begin
  update gm.ploans set state='done' where id=l.id; if l.borrower is not null then perform gm.pay(l.borrower,-l.owed,'빌린 돈 갚기'); update gm.players set credit=least(900,credit+case when l.amt<1000000 or l.due>now()+l.mins*interval '30 seconds' then 0 when l.lender is null then 3 else 6 end) where id=l.borrower; end if;
  if l.lender is not null then perform gm.pay(l.lender,l.owed,'빌려준 돈 받음'); perform gm.note(l.lender,'deal',coalesce(gm.pname(l.borrower),l.bnpc)||'이(가) 이자까지 '||gm.won3(l.owed)||'을 갚았어요.','loans:mine'); end if;
end $$;
create function gm.loan_bad(l gm.ploans) returns void language plpgsql set search_path='' as $$ -- 못 갚았다: 담보가 넘어가고 신용이 떨어진다
declare n int:=0; c bigint:=0; nm text; who text:=coalesce(gm.pname(l.lender),l.npc);
begin
  update gm.ploans set state='bad' where id=l.id; select name into nm from gm.companies where id=l.cid;
  if l.borrower is null then -- NPC 채무자
    if l.cqty>0 then n:=gm.give_shares((select pid from gm.holdings where cid=l.cid and pid in(2,3) order by qty desc limit 1),l.lender,l.cid,l.cqty); else c:=l.amt/5; perform gm.pay(l.lender,c,'떼인 돈 일부'); end if;
    perform gm.note(l.lender,'deal',l.bnpc||'이(가) 돈을 못 갚았어요. '||case when n>0 then '담보 '||nm||' '||gm.won(n)||'주를 가져왔어요.' else gm.won3(c)||'만 건졌어요.' end,'loans:mine'); return;
  end if;
  if l.cqty>0 then n:=gm.give_shares(l.borrower,l.lender,l.cid,l.cqty); end if;
  if n=0 then c:=least(l.owed,greatest(0,gm.free_cash(l.borrower))); if c>0 then perform gm.pay(l.borrower,-c,'추심'); if l.lender is not null then perform gm.pay(l.lender,c,'추심으로 받음'); end if; end if; end if;
  update gm.players set credit=greatest(100,credit-case when n>0 then 60 when c>=l.owed then 30 else 120 end) where id=l.borrower;
  perform gm.note(l.borrower,'deal','기한을 넘겨 '||case when n>0 then '담보 '||nm||' '||gm.won(n)||'주가 '||who||'에게 넘어갔어요.' else who||'이(가) '||gm.won3(c)||'을 가져갔어요.' end||' 신용이 떨어졌어요.','loans:mine');
  if l.lender is not null then perform gm.note(l.lender,'deal',gm.pname(l.borrower)||'이(가) 돈을 못 갚아서 '||case when n>0 then '담보 '||nm||' '||gm.won(n)||'주를 받았어요.' else gm.won3(c)||'을 추심했어요.' end,'loans:mine'); perform gm.news(gm.pname(l.borrower)||', '||who||'에게 빌린 돈을 갚지 못했다.'); end if;
end $$;
create function gm.do_loans(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; l gm.ploans; x gm.players; n bigint:=(p->>'amt')::bigint; r int; m int; k int; t record; q int:=(p->>'qty')::int; c gm.companies; w text;
begin
  select * into x from gm.players where id=me;
  if a='open' then
    r:=(p->>'rate')::int; m:=(p->>'mins')::int; k:=coalesce((p->>'coll')::int,0);
    if n is null or n<100000 or n>500000000 then return gm.fail('10만원부터 5억원까지 빌려줄 수 있어요.'); end if; if r is null or r<0 or r>50 then return gm.fail('이자는 0%부터 50%까지예요.'); end if; if m is null or m not in(60,240,720,1440) then return gm.fail('기간을 골라 주세요.'); end if; if k not between 0 and 300 then return gm.fail('담보는 0%부터 300%까지예요.'); end if;
    if gm.fresh(me) then return gm.fail('환생하고 4시간 동안은 돈을 빌려줄 수 없어요.'); end if; if (select count(*) from gm.ploans where lender=me and state in('open','live','late'))>=5 then return gm.fail('한 번에 다섯 건까지 빌려줄 수 있어요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    perform gm.pay(me,-n,'빌려줄 돈 맡김'); insert into gm.ploans(lender,amt,rate,owed,mins,coll) values(me,n,r,n+n*r/100,m,k); perform gm.news('[대출] '||x.name||', '||gm.won3(n)||'을 이자 '||r||'%에 빌려준다고 내걸었다.'); return gm.ok('빌려줄 돈을 올렸어요. 빌리는 사람이 나오면 알려 드려요.');
  elsif a='shark' then
    k:=(p->>'n')::int; if k is null or k not between 1 and 3 then return gm.fail('사채업자를 골라 주세요.'); end if; select * into t from gm.shark_t(k); if n is null or n<100000 or n>t.amt then return gm.fail('10만원부터 '||gm.won3(t.amt)||'까지 빌려줘요.'); end if;
    if x.credit<t.credit then return gm.fail('신용이 '||t.credit||'점은 돼야 빌려준대요.'); end if; if exists(select 1 from gm.ploans where borrower=me and lender is null and state in('live','late')) then return gm.fail('사채는 한 번에 하나만 쓸 수 있어요.'); end if;
    if t.coll>0 then w:=gm.lock_ok(me,p->>'cid',q); if w is not null then return gm.fail(w); end if; select * into c from gm.companies where id=p->>'cid'; if q::numeric*c.last_price<n*t.coll/100.0 then return gm.fail('담보가 모자라요. 빌리는 돈의 '||t.coll||'%가 필요해요.'); end if; end if;
    insert into gm.ploans(npc,amt,rate,owed,mins,coll,state,borrower,cid,cqty,due) values(t.name,n,t.rate,n+n*t.rate/100,t.mins,t.coll,'live',me,c.id,case when t.coll>0 then q else 0 end,now()+t.mins*interval '1 minute'); perform gm.pay(me,n,'사채'); return gm.ok(t.name||'에게 '||gm.won3(n)||'을 빌렸어요. '||t.mins/60||'시간 안에 '||gm.won3(n+n*t.rate/100)||'을 갚아야 해요.');
  end if;
  select * into l from gm.ploans where id=(p->>'id')::bigint for update; if not found then return gm.fail('없는 대출이에요.'); end if;
  if a='take' then
    if l.state<>'open' then return gm.fail('다른 사람이 먼저 빌렸어요.'); end if; if l.lender=me then return gm.fail('내가 올린 돈이에요.'); end if; if gm.fresh(me) then return gm.fail('환생하고 4시간 동안은 유저에게 빌릴 수 없어요.'); end if;
    if (select count(*) from gm.ploans where borrower=me and state in('live','late'))>=5 then return gm.fail('빌린 돈이 다섯 건이에요. 먼저 갚아 주세요.'); end if;
    if l.coll>0 then w:=gm.lock_ok(me,p->>'cid',q); if w is not null then return gm.fail(w); end if; select * into c from gm.companies where id=p->>'cid'; if q::numeric*c.last_price<l.amt*l.coll/100.0 then return gm.fail('담보가 모자라요. 빌리는 돈의 '||l.coll||'%가 필요해요.'); end if; else q:=0; end if;
    update gm.ploans set state='live',borrower=me,cid=c.id,cqty=q,due=now()+mins*interval '1 minute' where id=l.id; perform gm.pay(me,l.amt,'유저에게 빌림'); perform gm.note(l.lender,'deal',x.name||'이(가) '||gm.won3(l.amt)||'을 빌려 갔어요.'||case when q>0 then ' 담보는 '||c.name||' '||gm.won(q)||'주예요.' else ' 담보는 없어요.' end,'loans:mine'); return gm.ok(gm.won3(l.amt)||'을 빌렸어요. 기한 안에 '||gm.won3(l.owed)||'을 갚아 주세요.');
  elsif a='pull' then if l.lender is distinct from me or l.state<>'open' then return gm.fail('이미 빌려 간 돈이에요.'); end if; update gm.ploans set state='gone' where id=l.id; perform gm.pay(me,l.amt,'맡긴 돈 찾기'); return gm.ok('거둬들였어요.');
  elsif a='pay' then if l.borrower is distinct from me or l.state not in('live','late') then return gm.fail('갚을 대출이 아니에요.'); end if; if gm.free_cash(me)<l.owed then return gm.fail(gm.won3(l.owed)||'이 필요해요.'); end if; perform gm.loan_pay(l); return gm.ok('다 갚았어요. 담보도 풀렸어요.');
  elsif a='press' then if l.lender is distinct from me or l.state not in('live','late') or l.borrower is null then return gm.fail('재촉할 수 없는 대출이에요.'); end if; if l.press_at>now()-interval '1 minute' then return gm.fail('1분에 한 번만 재촉할 수 있어요.'); end if;
    update gm.ploans set press_at=now() where id=l.id; perform gm.note(l.borrower,'deal',x.name||': 빌려 간 '||gm.won3(l.owed)||' 언제 갚을 거예요?','loans:mine'); return gm.ok('재촉했어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.loans_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare l gm.ploans; x numeric; c gm.companies; who text; q int;
begin
  for l in select * from gm.ploans where state='open' loop
    if l.at<now()-interval '1 day' then update gm.ploans set state='gone' where id=l.id; perform gm.pay(l.lender,l.amt,'맡긴 돈 찾기'); perform gm.note(l.lender,'deal','하루 동안 빌리는 사람이 없어서 '||gm.won3(l.amt)||'을 돌려받았어요.','loans:mine'); continue; end if;
    x:=l.rate*240.0/l.mins; -- 한 달로 따진 이자. 쌀수록 NPC가 빨리 빌려 간다
    if l.at<now()-interval '20 seconds' and l.coll<=150 and gm.chance(case when x<=4 then 0.012 when x<=7 then 0.005 when x<=10 then 0.0015 when x<=15 then 0.0003 else 0 end,dt) and coalesce((select sum(amt) from gm.ploans where lender=l.lender and bnpc is not null and state in('live','late')),0)+l.amt<=5000000 then
      who:=(array['분식집 최사장','취준생 이군','택시기사 정씨','꽃집 윤사장','자취생 한양','목수 강씨'])[1+floor(random()*6)::int]; q:=0; c:=null;
      if l.coll>0 then select * into c from gm.companies where kind='stock' and sector<>'user' and id<>'saebyeok' order by random() limit 1; q:=ceil(l.amt*l.coll/100.0/c.last_price); end if;
      update gm.ploans set state='live',bnpc=who,cid=c.id,cqty=q,due=now()+mins*interval '1 minute' where id=l.id; perform gm.note(l.lender,'deal',who||'이(가) '||gm.won3(l.amt)||'을 빌려 갔어요.'||case when q>0 then ' 담보는 '||c.name||' '||gm.won(q)||'주예요.' else '' end,'loans:mine');
    end if;
  end loop;
  for l in select * from gm.ploans where state in('live','late') and due<now()+interval '10 minutes' loop
    who:=coalesce(gm.pname(l.lender),l.npc);
    if l.due>now() then if l.dun=0 and l.mins>10 then update gm.ploans set dun=1 where id=l.id; perform gm.note(l.borrower,'deal',who||'에게 빌린 '||gm.won3(l.owed)||', 갚을 날이 10분 남았어요.','loans:mine'); end if; continue; end if;
    if l.borrower is null then if random()<0.05+0.004*l.rate*240.0/l.mins+(case when l.coll<100 then 0.07 else 0 end) then perform gm.loan_bad(l); else perform gm.loan_pay(l); end if;
    elsif gm.free_cash(l.borrower)>=l.owed then perform gm.loan_pay(l); perform gm.note(l.borrower,'deal','기한이 돼서 '||who||'에게 '||gm.won3(l.owed)||'이 자동으로 빠져나갔어요.','loans:mine');
    elsif l.state='live' then update gm.ploans set state='late',owed=owed+owed/20,dun=2,dun_at=now() where id=l.id returning * into l; perform gm.note(l.borrower,'deal','[추심] '||who||'에게 갚을 날이 지났어요. 연체료가 붙어 '||gm.won3(l.owed)||'이에요. 10분 안에 못 갚으면 '||case when l.cqty>0 then '담보가 넘어가요.' else '가진 돈을 가져가요.' end,'loans:mine'); perform gm.note(l.lender,'deal',gm.pname(l.borrower)||'이(가) 기한을 넘겼어요. 추심을 시작했어요.','loans:mine');
    elsif l.due<now()-interval '10 minutes' then perform gm.loan_bad(l);
    elsif l.dun_at<now()-interval '3 minutes' then update gm.ploans set dun=dun+1,dun_at=now() where id=l.id; perform gm.note(l.borrower,'deal','[추심 '||l.dun||'차] '||who||'이(가) 문을 두드려요. '||gm.won3(l.owed)||'을 갚아 주세요.','loans:mine'); end if;
  end loop;
  if random()<0.005 then delete from gm.ploans where state in('done','bad','gone') and at<now()-interval '3 days'; end if;
end $$;
create function gm.lend_rate(c text) returns numeric language sql stable set search_path='' as $$ -- 한 달 이자(%). 많이 흔들리는 종목일수록 높고, 15분마다 몇 종목은 빌리려는 사람이 몰려 세 배가 된다
  select round((0.35+vol*1200)*case when ('x'||substr(md5(id||floor(extract(epoch from now())/900)::text),1,4))::bit(16)::int%12=0 then 3 else 1 end,2) from gm.companies where id=c $$;
create function gm.my_shares(me bigint) returns jsonb language plpgsql stable set search_path='' as $$ -- 맡길 수 있는 내 주식
#variable_conflict use_column
begin return (select coalesce(jsonb_agg(jsonb_build_object('cid',q.id,'name',q.name,'qty',q.f,'last',q.last_price,'rate',gm.lend_rate(q.id)) order by q.f::numeric*q.last_price desc),'[]') from (select c.id,c.name,c.last_price,gm.free_shares(me,c.id) f from gm.holdings h join gm.companies c on c.id=h.cid where h.pid=me and h.qty>0 and h.loan=0) q where q.f>0); end $$;
create function gm.loans_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'credit',p.credit,'shares',gm.my_shares(me),
   'open',coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'who',gm.pname(l.lender),'online',(select seen_at>now()-interval '90 seconds' from gm.players where id=l.lender),'mine',l.lender=me,'amt',l.amt,'rate',l.rate,'owed',l.owed,'mins',l.mins,'coll',l.coll,'ago',floor(extract(epoch from now()-l.at))::int) order by l.id desc) from (select * from gm.ploans where state='open' order by id desc limit 30) l),'[]'),
   'mine',coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'lend',l.lender is not distinct from me,'who',case when l.lender=me then coalesce(gm.pname(l.borrower),l.bnpc) else coalesce(gm.pname(l.lender),l.npc) end,'user',case when l.lender=me then l.borrower is not null else l.lender is not null end,'amt',l.amt,'owed',l.owed,'rate',l.rate,'state',l.state,'left',case when l.state='late' then gm.secs(l.due+interval '10 minutes') when l.state='live' then gm.secs(l.due) end,'span',l.mins*60,'cid',l.cid,'cname',c.name,'cqty',l.cqty,'cval',l.cqty::bigint*c.last_price,'coll',l.coll) order by (l.state='late') desc,l.due nulls last) from gm.ploans l left join gm.companies c on c.id=l.cid where (l.lender=me or l.borrower=me) and l.state in('open','live','late')),'[]'),
   'past',coalesce((select jsonb_agg(jsonb_build_object('lend',l.lender is not distinct from me,'who',case when l.lender=me then coalesce(gm.pname(l.borrower),l.bnpc) else coalesce(gm.pname(l.lender),l.npc) end,'owed',l.owed,'state',l.state)) from (select * from gm.ploans where (lender=me or borrower=me) and state in('done','bad') order by id desc limit 5) l),'[]'),
   'sharks',(select jsonb_agg(jsonb_build_object('n',n,'name',t.name,'amt',t.amt,'mins',t.mins,'rate',t.rate,'credit',t.credit,'coll',t.coll) order by n) from generate_series(1,3) n,gm.shark_t(n) t)) from gm.players p where p.id=me); end $$;
create function gm.loans_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select (coalesce((select sum(amt) from gm.ploans where lender=p and state in('open','live','late')),0)-coalesce((select sum(owed) from gm.ploans where borrower=p and state in('live','late')),0))::bigint); end $$;
create function gm.loans_reborn(p bigint) returns void language plpgsql set search_path='' as $$ -- 빌린 돈은 담보로 바로 끝내고, 빌려준 돈은 사채업자가 이어받아 채무자는 그대로 갚아야 한다
declare l gm.ploans; begin
  for l in select * from gm.ploans where borrower=p and state in('live','late') loop perform gm.loan_bad(l); end loop;
  delete from gm.ploans where lender=p and (state not in('live','late') or bnpc is not null); update gm.ploans set lender=null,npc='한강금고' where lender=p; delete from gm.ploans where borrower=p and state not in('live','late'); delete from gm.slends where pid=p;
end $$;
insert into gm.hooks(kind,name,fn,ord) values('act','loans','do_loans',0),('view','loans','loans_view',0),('tick','loans','loans_tick',106),('reborn','loans','loans_reborn',10);

create function gm.lend_sync(i bigint) returns gm.slends language plpgsql set search_path='' as $$
declare s gm.slends; n numeric; begin select * into s from gm.slends where id=i for update; if s.id is null or s.back is not null then return s; end if;
  select extract(epoch from now()-s.at)*s.qty*c.last_price*gm.lend_rate(c.id)/100/14400 into n from gm.companies c where c.id=s.cid; n:=coalesce(n,0);
  update gm.slends set accrued=accrued+n,total=total+n,at=now() where id=i returning * into s; return s; end $$;
create function gm.do_lend(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; s gm.slends; q int:=(p->>'qty')::int; c gm.companies; w text; n bigint;
begin
  if a='lend' then select * into c from gm.companies where id=p->>'cid'; w:=gm.lock_ok(me,c.id,q); if w is not null then return gm.fail(w); end if; if q::numeric*c.last_price<100000 then return gm.fail('10만원어치부터 빌려줄 수 있어요.'); end if;
    if (select count(*) from gm.slends where pid=me)>=10 then return gm.fail('한 번에 열 종목까지예요.'); end if; insert into gm.slends(pid,cid,qty) values(me,c.id,q); return gm.ok(c.name||' '||gm.won(q)||'주를 빌려줬어요. 이자가 초마다 쌓여요.'); end if;
  if a='all' then n:=0; for s in select * from gm.slends where pid=me loop s:=gm.lend_sync(s.id); n:=n+trunc(s.accrued)::bigint; update gm.slends set accrued=accrued-trunc(accrued) where id=s.id; end loop; if n<1 then return gm.fail('아직 쌓인 이자가 없어요.'); end if; perform gm.pay(me,n,'주식 대여 이자'); return gm.ok('이자 '||gm.won3(n)||'을 받았어요.'); end if;
  select * into s from gm.slends where id=(p->>'id')::bigint and pid=me; if not found then return gm.fail('빌려준 주식이 아니에요.'); end if;
  if a='back' then if s.back is not null then return gm.fail('이미 돌려받는 중이에요.'); end if; perform gm.lend_sync(s.id); update gm.slends set back=now()+interval '3 minutes' where id=s.id; return gm.ok('돌려 달라고 했어요. 3분 뒤에 돌아와요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.lend_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare s gm.slends; begin
  for s in select * from gm.slends where back<=now() loop if s.accrued>=1 then perform gm.pay(s.pid,trunc(s.accrued)::bigint,'주식 대여 이자'); end if; delete from gm.slends where id=s.id; perform gm.note(s.pid,'deal',coalesce((select name from gm.companies where id=s.cid),'빌려준')||' '||gm.won(s.qty)||'주가 돌아왔어요. 이제 팔 수 있어요.','lend'); end loop;
  for s in select * from gm.slends where back is null and at<now()-interval '1 minute' order by at limit 15 loop perform gm.lend_sync(s.id); end loop;
  delete from gm.slends x where not exists(select 1 from gm.companies where id=x.cid) or (random()<0.02 and x.qty>coalesce((select qty from gm.holdings where cid=x.cid and pid=x.pid),0)); -- 합병 등으로 주식이 사라졌으면 푼다
end $$;
create function gm.lend_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('shares',gm.my_shares(me),'mine',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'cid',c.id,'name',c.name,'qty',s.qty,'val',s.qty::bigint*c.last_price,'last',c.last_price,'ref',c.ref_price,'rate',gm.lend_rate(c.id),'hot',gm.lend_rate(c.id)>(0.35+c.vol*1200)*2,'got',s.accrued+case when s.back is null then extract(epoch from now()-s.at)*s.qty*c.last_price*gm.lend_rate(c.id)/100/14400 else 0 end,'ps',case when s.back is null then round(s.qty*c.last_price*gm.lend_rate(c.id)/100/14400,2) else 0 end,'total',trunc(s.total),'back',case when s.back is not null then gm.secs(s.back) end) order by s.id) from gm.slends s join gm.companies c on c.id=s.cid where s.pid=me),'[]'),
   'hot',(select jsonb_agg(jsonb_build_object('cid',q.id,'name',q.name,'last',q.last_price,'rate',q.r)) from (select id,name,last_price,gm.lend_rate(id) r from gm.companies where sector<>'user' order by gm.lend_rate(id) desc,id limit 6) q),'turn',(900-floor(extract(epoch from now()))::bigint%900)::int)); end $$;
create function gm.lend_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce(sum(trunc(accrued)),0)::bigint from gm.slends where pid=p); end $$;
insert into gm.hooks(kind,name,fn,ord) values('act','lend','do_lend',0),('view','lend','lend_view',0),('tick','lend','lend_tick',107);

-- ==================================================================== 9. 복권
-- 20개 중 4개. 한 장 5,000원. 2개 맞히면 5,000원, 3개는 5만원, 4개는 쌓인 당첨금을 나눠 갖는다. 당첨금은 1,500만원까지만 쌓여 기대값은 언제나 1보다 낮다(0.40~0.90)
create table gm.lottos(id bigint generated always as identity primary key, closes timestamptz not null, pot bigint not null, sold int not null default 0, nums int[], winners int, share bigint, npc_win boolean not null default false, done boolean not null default false, at timestamptz);
create index on gm.lottos(done);
create table gm.lotto_tks(id bigint generated always as identity primary key, lid bigint not null references gm.lottos on delete cascade, pid bigint not null references gm.players on delete cascade, nums int[] not null, hit int, win bigint);
create index on gm.lotto_tks(lid,pid);
create table gm.scratches(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, grid jsonb not null, win bigint not null, open boolean not null default false, at timestamptz not null default now()); create index on gm.scratches(pid,open);
create function gm.draw4() returns int[] language sql volatile set search_path='' as $$ select array_agg(n order by n) from (select n from generate_series(1,20) n order by random() limit 4) q $$;
insert into gm.lottos(closes,pot) values(now()+interval '10 minutes',5000000);
create function gm.do_lotto(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; l gm.lottos; e jsonb; n int[]; k int; c bigint; s gm.side; r float; w bigint; sym int; g jsonb; x gm.scratches;
begin
  if a='buy' then
    select * into l from gm.lottos where not done order by id desc limit 1 for update; if l.id is null or l.closes<now() then return gm.fail('추첨 중이에요. 다음 회차를 기다려 주세요.'); end if;
    if jsonb_typeof(p->'nums') is distinct from 'array' then return gm.fail('번호를 골라 주세요.'); end if; k:=jsonb_array_length(p->'nums'); if k<1 or k>10 then return gm.fail('한 회차에 열 장까지 살 수 있어요.'); end if;
    if (select count(*) from gm.lotto_tks where lid=l.id and pid=me)+k>10 then return gm.fail('한 회차에 열 장까지 살 수 있어요.'); end if; c:=k*5000; if gm.free_cash(me)<c then return gm.fail('현금이 모자라요.'); end if;
    for e in select value from jsonb_array_elements(p->'nums') loop
      if jsonb_typeof(e) is distinct from 'array' then return gm.fail('번호는 1부터 20까지 네 개예요.'); end if; select array_agg(distinct z::int order by z::int) into n from jsonb_array_elements_text(e) z;
      if cardinality(n) is distinct from 4 or n[1]<1 or n[4]>20 or jsonb_array_length(e)<>4 then raise exception using errcode='invalid_parameter_value'; end if; insert into gm.lotto_tks(lid,pid,nums) values(l.id,me,n); end loop;
    perform gm.pay(me,-c,'복권'); update gm.lottos set pot=least(15000000,pot+c*4/10),sold=sold+k where id=l.id; return gm.ok(k||'장을 샀어요. 추첨을 기다려요.');
  elsif a='scratch' then
    s:=gm.side_of(me); if exists(select 1 from gm.scratches where pid=me and not open) then return gm.fail('긁던 복권부터 긁어 주세요.'); end if; if s.scratch>=30 then return gm.fail('즉석 복권은 한 달에 30장까지예요.'); end if; if gm.free_cash(me)<3000 then return gm.fail('3,000원이 필요해요.'); end if;
    r:=random(); sym:=case when r<0.00006 then 6 when r<0.0007 then 5 when r<0.007 then 4 when r<0.037 then 3 when r<0.117 then 2 when r<0.297 then 1 else 0 end; w:=(array[0,3000,6000,15000,60000,600000,3000000])[sym+1];
    if sym=0 then select jsonb_agg(z) into g from (select z from generate_series(1,6) z,generate_series(1,2) order by random() limit 9) q; -- 같은 그림은 두 개까지
    else select jsonb_agg(z order by random()) into g from (select sym z from generate_series(1,3) union all select z from (select z from generate_series(1,6) z,generate_series(1,2) where z<>sym order by random() limit 6) q) y; end if;
    perform gm.pay(me,-3000,'즉석 복권'); update gm.side set scratch=scratch+1 where pid=me; insert into gm.scratches(pid,grid,win) values(me,g,w); return gm.ok();
  elsif a='open' then
    select * into x from gm.scratches where pid=me and not open limit 1 for update; if not found then return gm.fail('긁을 복권이 없어요.'); end if; delete from gm.scratches where id=x.id; if x.win>0 then perform gm.pay(me,x.win,'즉석 복권 당첨'); end if;
    if x.win>=600000 then perform gm.news(gm.pname(me)||', 즉석 복권으로 '||gm.won3(x.win)||'에 당첨됐다!'); end if; return gm.ok(case when x.win>0 then gm.won3(x.win)||'에 당첨됐어요!' else '꽝이에요. 다음 기회에!' end)||jsonb_build_object('win',x.win);
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.lotto_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare l gm.lottos; n int[]; k int; sh bigint; nw boolean; t record; nx bigint;
begin
  select * into l from gm.lottos where not done order by id desc limit 1;
  if l.id is not null and l.closes>now() then if gm.chance(0.1,dt) then update gm.lottos set pot=least(15000000,pot+2500*(1+floor(random()*4)::int)),sold=sold+1 where id=l.id; end if; return; end if;
  if l.id is not null then
    n:=gm.draw4(); update gm.lotto_tks tk set hit=(select count(*) from unnest(tk.nums) z where z=any(n)) where lid=l.id; select count(*) into k from gm.lotto_tks where lid=l.id and hit=4; nw:=random()<0.015; sh:=case when k+nw::int>0 then l.pot/(k+nw::int) else 0 end;
    update gm.lotto_tks set win=case hit when 4 then sh when 3 then 50000 when 2 then 5000 else 0 end where lid=l.id; update gm.lottos set done=true,nums=n,winners=k+nw::int,share=sh,npc_win=nw,at=now() where id=l.id;
    for t in select pid,sum(win) w,max(hit) h,count(*) c from gm.lotto_tks where lid=l.id group by pid loop
      if t.w>0 then perform gm.pay(t.pid,t.w::bigint,'복권 당첨'); end if;
      perform gm.note(t.pid,'play',l.id||'회 복권 추첨! '||array_to_string(n,', ')||'. '||case when t.h=4 then '1등이에요! '||gm.won3(t.w)||'을 받았어요!' when t.w>0 then gm.won3(t.w)||'에 당첨됐어요.' else '아쉽지만 꽝이에요.' end,'lotto');
      if t.h=4 then perform gm.news(gm.pname(t.pid)||', '||l.id||'회 복권 1등 당첨! '||gm.won3(t.w)||'.'); end if; end loop;
    if nw then perform gm.news(l.id||'회 복권 1등은 '||gm.npc_name()||'. '||gm.won3(sh)||'을 받아 갔다.'); elsif k=0 and l.pot>=8000000 then perform gm.news(l.id||'회 복권 1등이 없어 '||gm.won3(l.pot)||'이 다음 회차로 넘어갔다.'); end if;
    nx:=case when k+nw::int>0 then 3000000 else l.pot end; delete from gm.lottos where id<l.id-10;
  end if;
  insert into gm.lottos(closes,pot) values(now()+interval '10 minutes',coalesce(nx,3000000));
end $$;
create function gm.lotto_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'scratch',(gm.side_see(me)).scratch,'card',(select jsonb_build_object('id',id,'grid',grid) from gm.scratches where pid=me and not open limit 1),
   'now',(select jsonb_build_object('id',l.id,'left',gm.secs(l.closes),'pot',l.pot,'sold',l.sold,'mine',coalesce((select jsonb_agg(nums order by id) from gm.lotto_tks where lid=l.id and pid=me),'[]')) from gm.lottos l where not done order by id desc limit 1),
   'last',(select jsonb_build_object('id',l.id,'nums',l.nums,'winners',l.winners,'share',l.share,'npc',l.npc_win,'pot',l.pot,'ago',round(extract(epoch from now()-l.at),1),'mine',coalesce((select jsonb_agg(jsonb_build_object('nums',nums,'hit',hit,'win',win) order by win desc,hit desc) from gm.lotto_tks where lid=l.id and pid=me),'[]')) from gm.lottos l where done order by id desc limit 1),
   'past',coalesce((select jsonb_agg(jsonb_build_object('id',id,'nums',nums,'winners',winners,'share',share) order by id desc) from (select * from gm.lottos where done order by id desc offset 1 limit 5) q),'[]'))); end $$;
create function gm.lotto_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.lotto_tks where pid=p; delete from gm.scratches where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','lotto','do_lotto',0),('view','lotto','lotto_view',0),('tick','lotto','lotto_tick',108),('reborn','lotto','lotto_reborn',95);

-- ==================================================================== 10. 경기 예측: 가짜 리그. 건 돈을 모아 맞힌 사람끼리 나누는 풀 방식(10%는 운영비)
create table gm.teams(id int primary key, name text not null, art text not null, power numeric not null, w int not null default 0, d int not null default 0, l int not null default 0);
insert into gm.teams select * from (values(1,'구도심 불도저','ind_build',1.15),(2,'새벽 배달부','ind_logistics',1.05),(3,'신도시 크레인','ind_interior',0.95),(4,'대학가 올빼미','ind_edu',0.9),(5,'역전 자판기','ind_retail',1.0),(6,'한강 오리배','ind_travel',0.85),(7,'골목 꿀벌단','ji_ps_worker',1.2),(8,'밤샘 게이머즈','ind_game',0.8),(9,'낭만 황소','ji_st_body',1.1),(10,'달동네 로켓','ji_demand',1.0)) v(id,name,art,power);
create table gm.games(id bigint generated always as identity primary key, h int not null references gm.teams, a int not null references gm.teams, kick timestamptz not null, state text not null default 'bet' check(state in('bet','live','done')), ph bigint not null, pd bigint not null, pa bigint not null, pr numeric[] not null, sh int, sa int, log jsonb);
create index on gm.games(state,kick);
create table gm.bets(gid bigint references gm.games on delete cascade, pid bigint references gm.players on delete cascade, side text not null check(side in('h','d','a')), amt bigint not null check(amt>0), won bigint, at timestamptz not null default now(), primary key(gid,pid,side)); create index on gm.bets(pid);
create function gm.pois(l numeric,k int) returns numeric language sql immutable set search_path='' as $$ select (exp(-l::float)*power(l::float,k)/(array[1,1,2,6,24,120,720])[k+1])::numeric $$;
create function gm.pois_pick(l numeric) returns int language plpgsql volatile set search_path='' as $$ declare u float:=random(); s float:=0; k int; begin for k in 0..5 loop s:=s+gm.pois(l,k); if u<s then return k; end if; end loop; return 6; end $$;
create function gm.game_new() returns void language plpgsql set search_path='' as $$
declare h gm.teams; a gm.teams; x numeric; y numeric; p numeric[]:=array[0,0,0]; i int; j int; q numeric; t numeric; k timestamptz;
begin
  select * into h from gm.teams where id not in(select z from gm.games g,unnest(array[g.h,g.a]) z where state<>'done') order by random() limit 1; select * into a from gm.teams where id<>h.id and id not in(select z from gm.games g,unnest(array[g.h,g.a]) z where state<>'done') order by random() limit 1; if a.id is null then return; end if;
  x:=1.5*h.power/a.power; y:=1.25*a.power/h.power; for i in 0..6 loop for j in 0..6 loop q:=gm.pois(x,i)*gm.pois(y,j); if i>j then p[1]:=p[1]+q; elsif i=j then p[2]:=p[2]+q; else p[3]:=p[3]+q; end if; end loop; end loop;
  t:=2000000+random()*4000000; select greatest(now()+interval '5 minutes',max(kick)+interval '110 seconds') into k from gm.games;
  insert into gm.games(h,a,kick,ph,pd,pa,pr) values(h.id,a.id,coalesce(k,now()+interval '3 minutes'),round(t*p[1]*(0.88+random()*0.24))::bigint,round(t*p[2]*(0.88+random()*0.24))::bigint,round(t*p[3]*(0.88+random()*0.24))::bigint,p);
end $$;
create function gm.game_pool(g gm.games,s text) returns bigint language sql stable set search_path='' as $$ select case s when 'h' then g.ph when 'd' then g.pd else g.pa end+coalesce((select sum(amt) from gm.bets where gid=g.id and side=s),0)::bigint $$;
create function gm.game_odds(g gm.games,s text) returns numeric language sql stable set search_path='' as $$ select round(greatest(1.0,least(50,(gm.game_pool(g,'h')+gm.game_pool(g,'d')+gm.game_pool(g,'a'))*0.9/greatest(1,gm.game_pool(g,s)))),2) $$;
create function gm.do_predict(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare g gm.games; n bigint:=(p->>'amt')::bigint; s text:=p->>'side';
begin
  select * into g from gm.games where id=(p->>'id')::bigint for update; if not found or g.state<>'bet' or g.kick<=now() then return gm.fail('이미 시작한 경기예요.'); end if; if s is null or s not in('h','d','a') then return gm.fail('어디에 걸지 골라 주세요.'); end if;
  if n is null or n<1000 then return gm.fail('1,000원부터 걸 수 있어요.'); end if; if coalesce((select sum(amt) from gm.bets where gid=g.id and pid=me),0)+n>500000 then return gm.fail('한 경기에 50만원까지 걸 수 있어요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
  perform gm.pay(me,-n,'경기 예측'); insert into gm.bets(gid,pid,side,amt) values(g.id,me,s,n) on conflict(gid,pid,side) do update set amt=gm.bets.amt+n,at=now();
  return gm.ok(case s when 'd' then '무승부' else (select name from gm.teams where id=case s when 'h' then g.h else g.a end)||' 승리' end||'에 '||gm.won3(n)||'을 걸었어요.');
end $$;
create function gm.game_kick(g gm.games) returns void language plpgsql set search_path='' as $$ -- 시작할 때 결과와 중계를 미리 정해 두고, 지난 만큼만 보여 준다
declare hn text; an text; x int; y int; pw numeric; lg jsonb:='[]'; i int; m int; e record; ch int:=0; ca int:=0; ho boolean;
begin
  select t.name,t.power/u.power,u.name into hn,pw,an from gm.teams t,gm.teams u where t.id=g.h and u.id=g.a; x:=gm.pois_pick(1.5*pw); y:=gm.pois_pick(1.25/pw);
  for e in select * from (select 3+floor(random()*86)::int m,z.t from (select 'h' t from generate_series(1,x) union all select 'a' from generate_series(1,y) union all select 'n' from generate_series(1,9)) z) q order by m,t loop
    if e.t='h' then ch:=ch+1; elsif e.t='a' then ca:=ca+1; end if; ho:=random()<0.5;
    lg:=lg||jsonb_build_array(jsonb_build_object('m',e.m,'k',e.t,'h',ch,'a',ca,'t',gm.josa(case e.t when 'n' then (array['슛이 골대를 맞고 나와요!','골키퍼가 겨우 막아 냈어요!','거친 태클, 노란 카드가 나와요.','코너킥 기회를 얻었어요.','빠른 역습이 아깝게 빗나가요.','응원석이 뜨겁게 달아올라요.'])[1+floor(random()*6)::int] else '골! 골! '||(array['오른발로 감아 찬 공이 그대로 들어가요!','머리로 밀어 넣었어요!','먼 거리에서 꽂아 넣어요!','혼자 다 제치고 넣었어요!'])[1+floor(random()*4)::int] end),'who',case e.t when 'h' then hn when 'a' then an else case when ho then hn else an end end)); end loop;
  update gm.games set state='live',sh=x,sa=y,log=lg where id=g.id;
  insert into gm.notes(pid,kind,body,link) select distinct pid,'play',gm.josa(hn||' 대 '||an||' 경기가 시작됐어요. 중계를 보세요!'),'predict' from gm.bets where gid=g.id;
end $$;
create function gm.game_end(g gm.games) returns void language plpgsql set search_path='' as $$
declare s text:=case when g.sh>g.sa then 'h' when g.sh=g.sa then 'd' else 'a' end; od numeric:=gm.game_odds(g,s); b record; t text;
begin
  select u.name||' '||g.sh||' : '||g.sa||' '||v.name into t from gm.teams u,gm.teams v where u.id=g.h and v.id=g.a; update gm.games set state='done' where id=g.id;
  update gm.bets set won=case when side=s then trunc(amt*od)::bigint else 0 end where gid=g.id;
  for b in select pid,sum(amt)::bigint a,sum(won)::bigint w from gm.bets where gid=g.id group by pid loop
    if b.w>0 then perform gm.pay(b.pid,b.w,'경기 예측 적중'); end if; perform gm.note(b.pid,'play',t||'. '||case when b.w>0 then od||'배로 맞혀서 '||gm.won3(b.w)||'을 받았어요!' else gm.won3(b.a)||'을 잃었어요.' end,'predict'); end loop;
  update gm.teams set w=w+(id=case s when 'h' then g.h when 'a' then g.a else 0 end)::int,d=d+(s='d')::int,l=l+(id=case s when 'h' then g.a when 'a' then g.h else 0 end)::int where id in(g.h,g.a);
end $$;
create function gm.predict_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare g gm.games; i int;
begin
  for g in select * from gm.games where state='bet' and kick<=now() loop perform gm.game_kick(g); end loop;
  for g in select * from gm.games where state='live' and kick<=now()-interval '95 seconds' loop perform gm.game_end(g); end loop;
  for i in 1..3-(select count(*)::int from gm.games where state='bet') loop perform gm.game_new(); end loop;
  update gm.games set ph=ph+(random()*30000*pr[1]*least(dt,30))::bigint,pd=pd+(random()*30000*pr[2]*least(dt,30))::bigint,pa=pa+(random()*30000*pr[3]*least(dt,30))::bigint where state='bet' and random()<0.4;
  delete from gm.games where state='done' and kick<now()-interval '2 hours';
end $$;
create function gm.game_json(g gm.games,me bigint) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',g.id,'state',g.state,'left',gm.secs(g.kick),'min',case when g.state='live' then least(90,greatest(0,floor(extract(epoch from now()-g.kick)))) end,'h',jsonb_build_object('name',h.name,'art',h.art,'rec',h.w||'승 '||h.d||'무 '||h.l||'패','power',round(h.power*100)),'a',jsonb_build_object('name',a.name,'art',a.art,'rec',a.w||'승 '||a.d||'무 '||a.l||'패','power',round(a.power*100)),
   'pool',jsonb_build_object('h',gm.game_pool(g,'h'),'d',gm.game_pool(g,'d'),'a',gm.game_pool(g,'a')),'odds',jsonb_build_object('h',gm.game_odds(g,'h'),'d',gm.game_odds(g,'d'),'a',gm.game_odds(g,'a')),'mine',coalesce((select jsonb_object_agg(side,amt) from gm.bets where gid=g.id and pid=me),'{}'),
   'bets',coalesce((select jsonb_agg(jsonb_build_object('who',gm.pname(pid),'side',side,'amt',amt) order by at desc) from (select * from gm.bets where gid=g.id order by at desc limit 5) b),'[]'),
   'sh',case when g.state='done' then g.sh else coalesce((select (e->>'h')::int from jsonb_array_elements(g.log) e where (e->>'m')::int<=extract(epoch from now()-g.kick) order by (e->>'h')::int desc limit 1),0) end,'sa',case when g.state='done' then g.sa else coalesce((select (e->>'a')::int from jsonb_array_elements(g.log) e where (e->>'m')::int<=extract(epoch from now()-g.kick) order by (e->>'a')::int desc limit 1),0) end,
   'log',case when g.state='bet' then '[]' else coalesce((select jsonb_agg(e order by n desc) from (select e,n from jsonb_array_elements(g.log) with ordinality z(e,n) where g.state='done' or (e->>'m')::int<=extract(epoch from now()-g.kick) order by n desc limit 6) q),'[]') end) from gm.teams h,gm.teams a where h.id=g.h and a.id=g.a $$;
create function gm.predict_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'live',coalesce((select jsonb_agg(gm.game_json(g,me) order by g.kick) from gm.games g where state='live'),'[]'),'next',coalesce((select jsonb_agg(gm.game_json(g,me) order by g.kick) from gm.games g where state='bet' and kick>now()),'[]'),
   'past',coalesce((select jsonb_agg(gm.game_json(g,me)-'log'-'bets'||jsonb_build_object('won',(select sum(won) from gm.bets where gid=g.id and pid=me)) order by g.kick desc) from (select * from gm.games where state='done' order by kick desc limit 5) g0 join gm.games g on g.id=g0.id),'[]'),
   'table',(select jsonb_agg(jsonb_build_object('name',name,'art',art,'w',w,'d',d,'l',l,'pt',w*3+d) order by w*3+d desc,w desc,id) from gm.teams))); end $$;
create function gm.predict_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce(sum(b.amt),0)::bigint from gm.bets b join gm.games g on g.id=b.gid where b.pid=p and g.state<>'done'); end $$;
create function gm.predict_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.bets where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','predict','do_predict',0),('view','predict','predict_view',0),('tick','predict','predict_tick',109),('reborn','predict','predict_reborn',96);

-- ==================================================================== 11. 상권 지도: 한 달마다 투표와 투자로 뜨는 상권을 정한다
create table gm.hype(area text primary key references gm.areas, month bigint not null, votes int not null default 0, fund bigint not null default 0, hot boolean not null default false, foot int not null);
insert into gm.hype(area,month,foot) select id,gm.day(),case id when 'station' then 42000 when 'campus' then 31000 when 'old' then 18000 else 24000 end from gm.areas;
update gm.hype set hot=true where area='campus'; update gm.hype set fund=(10+floor(random()*20)::int)*100000,votes=2+floor(random()*5)::int where true;
create table gm.hype_inv(pid bigint references gm.players on delete cascade, area text references gm.areas, amt bigint not null, primary key(pid,area));
create function gm.hype_score(h gm.hype) returns bigint language sql immutable set search_path='' as $$ select h.fund+h.votes*200000::bigint $$;
create function gm.do_map(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a gm.areas; s gm.side; n bigint:=(p->>'amt')::bigint;
begin
  s:=gm.side_of(me); select * into a from gm.areas where id=p->>'area'; if not found then return gm.fail('동네를 골라 주세요.'); end if;
  if p->>'act'='vote' then if s.voted is not null then return gm.fail('이번 달에는 이미 투표했어요.'); end if; update gm.side set voted=a.id where pid=me; update gm.hype set votes=votes+1 where area=a.id; return gm.ok(a.name||'에 한 표를 줬어요.');
  elsif p->>'act'='invest' then
    if n is null or n<100000 then return gm.fail('10만원부터 투자할 수 있어요.'); end if; if coalesce((select sum(amt) from gm.hype_inv where pid=me),0)+n>3000000 then return gm.fail('한 달에 모두 합쳐 300만원까지 투자할 수 있어요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    perform gm.pay(me,-n,'상권 투자'); insert into gm.hype_inv values(me,a.id,n) on conflict(pid,area) do update set amt=gm.hype_inv.amt+n; update gm.hype set fund=fund+n where area=a.id;
    update gm.areas set target=least(2.5,target*(1+0.002*n/1000000)),idx=least(3,idx*(1+0.001*n/1000000)) where id=a.id; perform gm.news(gm.pname(me)||', '||a.name||' 상권에 '||gm.won3(n)||' 투자.'); return gm.ok(a.name||'에 '||gm.won3(n)||'을 투자했어요. 이달 말에 뜨는 상권이 되면 110%로 돌아와요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.map_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare h gm.hype; w text; nm text; i record; r numeric;
begin
  if exists(select 1 from gm.hype where month<>gm.day()) then
    select area into w from gm.hype q order by gm.hype_score(q) desc,area limit 1; select name into nm from gm.areas where id=w;
    for i in select v.*,a.name from gm.hype_inv v join gm.areas a on a.id=v.area loop r:=case when i.area=w then 1.1 else 0.9 end; perform gm.pay(i.pid,trunc(i.amt*r)::bigint,'상권 투자 정산'); perform gm.note(i.pid,'estate','이번 달 뜨는 상권은 '||nm||'! '||i.name||'에 넣은 돈이 '||gm.won3(trunc(i.amt*r))||'으로 돌아왔어요.','map'); end loop;
    delete from gm.hype_inv where true; update gm.areas set target=case when id=w then least(2.5,target*1.03) else greatest(0.6,target*0.995) end where true;
    update gm.hype set month=gm.day(),hot=area=w,votes=1+floor(random()*4)::int,fund=(5+floor(random()*15)::int)*100000 where true; perform gm.news('이번 달 뜨는 상권은 '||nm||'. 땅값이 들썩인다.');
  elsif gm.chance(0.004,dt) then update gm.hype set fund=fund+(1+floor(random()*3)::int)*100000,votes=votes+floor(random()*2)::int where area=(select area from gm.hype order by random() limit 1); end if; -- 상인회와 주민도 움직인다
end $$;
create function gm.map_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' set jit=off as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'month_left',gm.month_left(),'voted',(gm.side_see(me)).voted,'left_inv',3000000-coalesce((select sum(amt) from gm.hype_inv where pid=me),0),'areas',(select jsonb_agg(jsonb_build_object('id',a.id,'name',a.name,'idx',round(a.idx,3),'pct',round((a.idx/a.ref-1)*100,2),'hot',h.hot,'votes',h.votes,'fund',h.fund,'score',gm.hype_score(h),'mine',coalesce((select amt from gm.hype_inv where pid=me and area=a.id),0),
     'foot',round(h.foot*a.idx*gm.city_mul('foot')*case when h.hot then 1.15 else 1 end*(0.62+0.38*sin((extract(hour from now() at time zone 'Asia/Seoul')+extract(minute from now())/60-9)/24*2*pi()))*(1+0.02*sin(extract(epoch from now())/7+a.ord))),
     'builds',(select jsonb_agg(jsonb_build_object('id',b.id,'name',b.name,'owner',gm.pname(b.owner),'mine',b.owner is not null and b.owner=me,'units',b.units,'full',b.npc+(select count(*) from gm.players where bld=b.id),'val',gm.bval(b),'auc',(select id from gm.auctions where bld=b.id and not done limit 1)) order by b.base) from gm.buildings b where b.area=a.id)) order by a.ord) from gm.areas a join gm.hype h on h.area=a.id))); end $$;
create function gm.map_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce(sum(amt*9/10),0)::bigint from gm.hype_inv where pid=p); end $$;
create function gm.map_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.hype_inv where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','map','do_map',0),('view','map','map_view',0),('tick','map','map_tick',110),('reborn','map','map_reborn',97);

-- ==================================================================== 12. 신도시 시즌: 현실 7일. 땅을 청약·낙찰받아 건물을 올리고 점수로 겨룬다
create table gm.seasons(id bigint generated always as identity primary key, starts timestamptz not null, ends timestamptz not null, done boolean not null default false, result jsonb not null default '[]');
create table gm.plots(id bigint generated always as identity primary key, season bigint not null references gm.seasons on delete cascade, spot int not null, grade int not null check(grade between 1 and 5), price bigint not null, kind text not null check(kind in('sub','bid')), opens timestamptz not null, closes timestamptz not null, state text not null default 'wait' check(state in('wait','open','own')),
  owner bigint references gm.players on delete set null, npc text, top bigint, top_pid bigint references gm.players on delete set null, lim bigint not null, bids int not null default 0, lv int not null default 0, up_at timestamptz, invested bigint not null default 0, acc numeric not null default 0, at timestamptz not null default now(), unique(season,spot));
create index on gm.plots(state,opens); create index on gm.plots(owner); create index on gm.plots(top_pid);
create table gm.plot_subs(plot bigint references gm.plots on delete cascade, pid bigint references gm.players on delete cascade, primary key(plot,pid)); create index on gm.plot_subs(pid);
create function gm.dev_name() returns text language sql volatile set search_path='' as $$ select (array['한강개발','우람건설','미래도시'])[1+floor(random()*3)::int] $$;
create function gm.season_new(d interval default '7 days') returns bigint language plpgsql set search_path='' as $$ -- 땅 36칸. 12칸은 처음 두 시간에 10분마다, 나머지는 시즌의 70%까지 고르게 나온다
declare s bigint; i int; g int; o timestamptz; pr bigint; sp int[]; k text; t0 timestamptz:=now();
begin
  insert into gm.seasons(starts,ends) values(t0,t0+d) returning id into s; select array_agg(n order by random()) into sp from generate_series(1,36) n;
  for i in 1..36 loop g:=case when i<=12 then (array[1,2,1,3,2,1,4,2,3,1,2,5])[i] else 1+floor(random()*random()*5)::int end; pr:=(array[1000000,3000000,8000000,20000000,50000000])[g]; k:=case when i%3=1 then 'sub' else 'bid' end;
    o:=t0+case when i<=12 then (i-1)*least(interval '10 minutes',d*0.01) else d*0.03+(i-12)*(d*0.67/24) end;
    insert into gm.plots(season,spot,grade,price,kind,opens,closes,lim) values(s,sp[i],g,pr,k,o,o+least(case k when 'sub' then interval '60 minutes' else interval '30 minutes' end,d*0.02),pr*(75+floor(random()*60)::int)/100); end loop;
  perform gm.news('신도시 새 시즌이 열렸다. 땅 36칸을 두고 개발 경쟁 시작.'); return s;
end $$;
create function gm.plot_cost(p gm.plots) returns bigint language sql immutable set search_path='' as $$ select p.price*(40+20*p.lv)/100 $$;
create function gm.plot_pts(p gm.plots) returns int language sql immutable set search_path='' as $$ select p.grade*(10+12*p.lv) $$;
create function gm.plot_ps(p gm.plots) returns numeric language sql immutable set search_path='' as $$ select case when p.lv=0 then 0 else p.invested*0.012/14400 end $$; -- 들인 돈의 한 달 1.2%. 빈 땅은 0원
create function gm.plot_acc(p gm.plots) returns numeric language sql stable set search_path='' as $$ select p.acc+gm.plot_ps(p)*least(43200,extract(epoch from now()-p.at)) $$; -- 거두지 않으면 12시간까지만 쌓인다
create function gm.do_season(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; x gm.plots; n bigint:=(p->>'amt')::bigint; mn bigint; c bigint; own_ int;
begin
  if a='take' then select coalesce(sum(trunc(gm.plot_acc(q))),0)::bigint into c from gm.plots q join gm.seasons s on s.id=q.season where owner=me and not s.done; if c<1 then return gm.fail('아직 거둘 임대료가 없어요.'); end if; update gm.plots q set acc=0,at=now() from gm.seasons s where s.id=q.season and not s.done and q.owner=me; perform gm.pay(me,c,'신도시 임대료'); return gm.ok('임대료 '||gm.won3(c)||'을 거뒀어요.'); end if;
  select q.* into x from gm.plots q join gm.seasons s on s.id=q.season where q.id=(p->>'id')::bigint and not s.done for update of q; if not found then return gm.fail('없는 땅이에요.'); end if;
  if a='build' then
    if x.owner is distinct from me then return gm.fail('내 땅이 아니에요.'); end if; if x.up_at is not null then return gm.fail('공사 중이에요.'); end if; if x.lv>=5 then return gm.fail('가장 높은 건물이에요.'); end if; c:=gm.plot_cost(x); if gm.free_cash(me)<c then return gm.fail('공사비 '||gm.won3(c)||'이 필요해요.'); end if;
    perform gm.pay(me,-c,'신도시 공사비'); update gm.plots set acc=gm.plot_acc(x),at=now(),up_at=now()+(x.lv+1)*interval '10 minutes',invested=invested+c where id=x.id; return gm.ok('공사를 시작했어요. '||(x.lv+1)*10||'분 걸려요.');
  end if;
  if x.state<>'open' or x.closes<now() then return gm.fail('지금 나온 땅이 아니에요.'); end if;
  select count(*) into own_ from gm.plots q where q.season=x.season and (q.owner=me or q.top_pid=me and q.state='open'); own_:=own_+(select count(*) from gm.plot_subs b join gm.plots q on q.id=b.plot where b.pid=me and q.season=x.season and q.state='open'); if own_>=6 and x.top_pid is distinct from me then return gm.fail('땅은 여섯 칸까지예요.'); end if;
  if a='sub' then if x.kind<>'sub' then return gm.fail('경매로 나온 땅이에요.'); end if; if exists(select 1 from gm.plot_subs where plot=x.id and pid=me) then return gm.fail('이미 청약했어요.'); end if; if gm.free_cash(me)<x.price then return gm.fail('청약금 '||gm.won3(x.price)||'이 필요해요.'); end if;
    perform gm.pay(me,-x.price,'신도시 청약금'); insert into gm.plot_subs values(x.id,me); update gm.plots set bids=bids+1 where id=x.id; return gm.ok('청약했어요. 떨어지면 전부 돌려받아요.');
  elsif a='bid' then if x.kind<>'bid' then return gm.fail('청약으로 나온 땅이에요.'); end if; if x.top_pid=me then return gm.fail('지금 내가 최고가예요.'); end if; mn:=coalesce(x.top+greatest(10000,x.top/50),x.price*6/10); if n is null or n<mn then return gm.fail(gm.won3(mn)||'부터 부를 수 있어요.'); end if; if n>x.price*5 then return gm.fail('너무 높은 가격이에요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    if x.top_pid is not null then perform gm.pay(x.top_pid,x.top,'신도시 입찰금 반환'); perform gm.note(x.top_pid,'auction',gm.pname(me)||'이(가) 신도시 '||x.spot||'번 땅에 '||gm.won3(n)||'을 불렀어요. 밀렸어요!','season'); end if;
    perform gm.pay(me,-n,'신도시 입찰'); update gm.plots set top=n,top_pid=me,npc=null,bids=bids+1,closes=greatest(closes,now()+interval '20 seconds') where id=x.id; return gm.ok(gm.won3(n)||'으로 최고가예요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.season_rank(s bigint) returns table(pid bigint,name text,pts bigint,n bigint) language sql stable set search_path='' as $$ select q.owner,coalesce(gm.pname(q.owner),q.npc),sum(gm.plot_pts(q)),count(*) from gm.plots q where q.season=s and q.state='own' group by q.owner,coalesce(gm.pname(q.owner),q.npc) order by 3 desc,1 nulls last,2 $$;
create function gm.season_prize(k int) returns bigint language sql immutable set search_path='' as $$ select case k when 1 then 20000000 when 2 then 10000000 when 3 then 5000000 else 1000000 end::bigint $$;
create function gm.season_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare s gm.seasons; x gm.plots; w bigint; r record; k int:=0; b record; n bigint; dv text; res jsonb:='[]'; c bigint;
begin
  select * into s from gm.seasons order by id desc limit 1;
  if s.id is null or s.done then if s.id is null or s.ends<now()-interval '10 minutes' then perform gm.season_new(); end if; return; end if;
  update gm.plots set state='open' where season=s.id and state='wait' and opens<=now();
  for x in select * from gm.plots where season=s.id and state='open' loop
    if x.closes>now() then
      if x.kind='bid' and gm.chance(0.02,dt) and x.npc is null then n:=(coalesce(x.top*(103+floor(random()*5)::int)/100,x.price*6/10)/10000+1)*10000;
        if n<=x.lim then dv:=gm.dev_name(); if x.top_pid is not null then perform gm.pay(x.top_pid,x.top,'신도시 입찰금 반환'); perform gm.note(x.top_pid,'auction',dv||'이(가) 신도시 '||x.spot||'번 땅에 '||gm.won3(n)||'을 불렀어요. 밀렸어요!','season'); end if; update gm.plots set top=n,top_pid=null,npc=dv,bids=bids+1,closes=greatest(closes,now()+interval '15 seconds') where id=x.id; end if;
      elsif x.kind='sub' and x.bids<8 and gm.chance(0.002,dt) then update gm.plots set bids=bids+1 where id=x.id; end if; continue;
    end if;
    if x.kind='sub' then -- 신청한 사람과 개발사 가운데 한 곳을 뽑는다
      select count(*) into n from gm.plot_subs where plot=x.id; w:=null; if n>0 and random()*greatest(x.bids,n)<n then select pid into w from gm.plot_subs where plot=x.id order by random() limit 1; end if;
      for b in select pid from gm.plot_subs where plot=x.id loop if b.pid is distinct from w then perform gm.pay(b.pid,x.price,'청약금 환불'); perform gm.note(b.pid,'estate','신도시 '||x.spot||'번 땅 청약에 떨어졌어요. 청약금을 돌려받았어요.','season'); end if; end loop;
      delete from gm.plot_subs where plot=x.id; x.top_pid:=w; x.top:=x.price;
    end if;
    if x.top_pid is not null then update gm.plots set state='own',owner=x.top_pid,npc=null,invested=x.top,top_pid=null,at=now(),acc=0 where id=x.id; perform gm.note(x.top_pid,'estate','신도시 '||x.spot||'번 땅 '||case x.kind when 'sub' then '청약 당첨!' else '낙찰!' end||' 이제 건물을 올려 보세요.','season'); perform gm.news(gm.pname(x.top_pid)||', 신도시 '||x.spot||'번 땅 확보. '||gm.won3(x.top)||'.');
    else update gm.plots set state='own',owner=null,npc=coalesce(x.npc,gm.dev_name()),invested=coalesce(x.top,x.price),at=now() where id=x.id; end if;
  end loop;
  for x in update gm.plots set acc=gm.plot_acc(plots),at=now(),lv=lv+1,up_at=null where season=s.id and up_at<=now() returning * loop if x.owner is not null then perform gm.note(x.owner,'estate','신도시 '||x.spot||'번 땅 건물이 '||x.lv||'단계로 올라갔어요.','season'); end if; end loop;
  update gm.plots set up_at=now()+(lv+1)*interval '10 minutes' where season=s.id and state='own' and owner is null and up_at is null and lv<5 and gm.chance(0.00006,dt); -- 개발사는 천천히 짓는다
  if s.ends<=now() and not exists(select 1 from gm.plots where season=s.id and state='open') then
    for r in select * from gm.season_rank(s.id) loop k:=k+1; res:=res||jsonb_build_array(jsonb_build_object('name',r.name,'pts',r.pts,'user',r.pid is not null)); if r.pid is null then continue; end if;
      select coalesce(sum(q.invested*3/4+trunc(gm.plot_acc(q))),0)::bigint into c from gm.plots q where season=s.id and owner=r.pid; perform gm.pay(r.pid,c,'신도시 땅 정산'); perform gm.pay(r.pid,gm.season_prize(k),'신도시 시즌 상금');
      perform gm.note(r.pid,'estate','신도시 시즌 '||k||'위! 땅값 '||gm.won3(c)||'과 상금 '||gm.won3(gm.season_prize(k))||'을 받았어요.','season'); end loop;
    update gm.seasons set done=true,ends=now(),result=res where id=s.id; delete from gm.plots where season=s.id; delete from gm.seasons where id<s.id-5; perform gm.news('신도시 시즌이 끝났다. 1위는 '||coalesce(res->0->>'name','없음')||'.');
  end if;
end $$;
create function gm.season_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select jsonb_build_object('free',gm.free_cash(me),'id',s.id,'left',gm.secs(s.ends),'done',s.done,'span',extract(epoch from s.ends-s.starts)::bigint,'next',(select gm.secs(min(opens)) from gm.plots where season=s.id and state='wait'),
   'plots',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'spot',q.spot,'grade',q.grade,'price',q.price,'kind',q.kind,'state',q.state,'opens',gm.secs(q.opens),'left',gm.secs(q.closes),'who',case when q.state='own' then coalesce(gm.pname(q.owner),q.npc) else coalesce(gm.pname(q.top_pid),q.npc) end,'user',coalesce(q.owner,q.top_pid) is not null,'mine',coalesce(coalesce(q.owner,q.top_pid)=me,false),'subbed',exists(select 1 from gm.plot_subs where plot=q.id and pid=me),'top',q.top,'min',coalesce(q.top+greatest(10000,q.top/50),q.price*6/10),'bids',q.bids,'lv',q.lv,'up',case when q.up_at is not null then gm.secs(q.up_at) end,'cost',gm.plot_cost(q),'pts',gm.plot_pts(q),'ps',round(gm.plot_ps(q),2),'inv',q.invested) order by q.spot) from gm.plots q where season=s.id),'[]'),
   'rent',coalesce((select sum(gm.plot_acc(q)) from gm.plots q where season=s.id and owner=me),0),'rent_ps',coalesce((select sum(gm.plot_ps(q)) from gm.plots q where season=s.id and owner=me),0),
   'rank',case when s.done then s.result else coalesce((select jsonb_agg(jsonb_build_object('name',name,'pts',pts,'n',n,'me',pid is not distinct from me,'user',pid is not null)) from gm.season_rank(s.id)),'[]') end,'prizes',(select jsonb_agg(gm.season_prize(i)) from generate_series(1,4) i)) from gm.seasons s order by s.id desc limit 1); end $$;
create function gm.season_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select (coalesce((select sum(invested*3/4+gm.plot_acc(q)) from gm.plots q where owner=p),0)+coalesce((select sum(top) from gm.plots where top_pid=p and state='open'),0)+coalesce((select sum(q.price) from gm.plot_subs b join gm.plots q on q.id=b.plot where b.pid=p),0))::bigint); end $$;
create function gm.season_reborn(p bigint) returns void language sql set search_path='' as $$ update gm.plots set owner=null,npc=gm.dev_name(),acc=0 where owner=p; update gm.plots set top=null,top_pid=null where top_pid=p; update gm.plots set bids=greatest(0,bids-1) where id in(select plot from gm.plot_subs where pid=p); delete from gm.plot_subs where pid=p $$;
insert into gm.hooks(kind,name,fn,ord) values('act','season','do_season',0),('view','season','season_view',0),('tick','season','season_tick',111),('reborn','season','season_reborn',98);
select gm.season_new();

-- ==================================================================== 13. 도시 사건: 예고 10분 → 10~20분 진행 → 끝. 업종 수요, 동네 시세, 유동인구, 배달료가 움직인다
create function gm.city_def() returns table(kind text,name text,art text,warn text,body text,fx jsonb) language sql immutable set search_path='' as $$ select * from (values
 ('heat','폭염','ic_weather_sun','기상청이 폭염 특보를 준비 중이에요.','한낮 기온이 38도까지 올랐어요. 시원한 것만 팔려요.','{"inds":{"cafe":1.25,"energy":1.3,"retail":1.15,"build":0.8,"farm":0.75,"travel":0.85},"areas":{"old":0.99},"deliver":1.3,"foot":0.75}'::jsonb),
 ('rain','장마','ic_weather_rain','비구름이 몰려오고 있어요.','하루 종일 비가 쏟아져요. 다들 집에서 시켜 먹어요.','{"inds":{"shop":1.2,"game":1.15,"media":1.1,"farm":0.8,"travel":0.7,"build":0.75,"logistics":0.9},"areas":{"old":0.98},"deliver":1.4,"foot":0.6}'),
 ('strike','지하철 파업','ji_alert','지하철 노사 협상이 깨질 것 같아요.','지하철이 멈췄어요. 역 앞이 텅 비었어요.','{"inds":{"logistics":1.25,"garage":1.2,"it":1.1,"travel":0.8,"retail":0.9},"areas":{"station":0.97,"campus":1.01},"deliver":1.2,"foot":0.7}'),
 ('fest','거리 축제','ind_enter','거리에 무대가 세워지고 있어요.','골목마다 사람이 가득해요. 먹고 노는 장사가 잘돼요.','{"inds":{"cafe":1.35,"food":1.25,"enter":1.3,"travel":1.25,"ad":1.2,"security":1.2},"areas":{"campus":1.03,"old":1.02},"deliver":1.15,"foot":1.6}'),
 ('dark','대정전','ind_energy','전력 사용량이 위험 수준이에요.','도시 절반이 깜깜해졌어요. 컴퓨터가 멈췄어요.','{"inds":{"energy":1.35,"security":1.3,"parts":1.1,"it":0.75,"si":0.85,"game":0.75,"retail":0.85},"areas":{"newtown":0.98},"deliver":0.9,"foot":0.7}'),
 ('sale','쇼핑 대축제','ind_shop','온라인몰들이 할인 쿠폰을 풀고 있어요.','일 년에 한 번뿐인 할인이에요. 택배가 산더미예요.','{"inds":{"shop":1.35,"fashion":1.3,"logistics":1.25,"ad":1.15,"finance":1.1,"retail":0.92},"areas":{"station":1.02},"deliver":1.25,"foot":1.3}'),
 ('snow','폭설','ic_weather_rain','큰 눈 소식이 있어요. 길이 얼 수 있대요.','눈이 무릎까지 쌓였어요. 배달비가 치솟았어요.','{"inds":{"garage":1.25,"media":1.15,"energy":1.15,"logistics":0.75,"travel":0.75,"cafe":0.9,"farm":0.85},"areas":{"old":0.98},"deliver":1.6,"foot":0.5}'),
 ('expo','창업 박람회','ji_ac_license','신도시 전시장에 부스가 들어서고 있어요.','전국에서 사장님들이 모였어요. 일감 상담이 쏟아져요.','{"inds":{"si":1.25,"it":1.2,"edu":1.2,"finance":1.15,"realtor":1.2,"interior":1.15,"bio":1.1},"areas":{"newtown":1.03},"deliver":1.05,"foot":1.2}')) v(kind,name,art,warn,body,fx) $$;
create table gm.city(id bigint generated always as identity primary key, kind text not null, warns timestamptz not null, starts timestamptz not null, ends timestamptz not null, state text not null default 'wait' check(state in('wait','warn','live','done')));
create index on gm.city(state);
create table gm.city_prep(cid bigint references gm.city on delete cascade, pid bigint references gm.players on delete cascade, primary key(cid,pid));
create or replace function gm.city_mul(k text) returns numeric language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce((select (d.fx->>k)::numeric from gm.city c join gm.city_def() d on d.kind=c.kind where c.state='live' limit 1),1)); end $$;
create function gm.city_new(w interval) returns void language sql set search_path='' as $$ insert into gm.city(kind,warns,starts,ends) select kind,now()+w,now()+w+interval '10 minutes',now()+w+interval '10 minutes'+(10+random()*10)*interval '1 minute' from gm.city_def() where kind is distinct from (select kind from gm.city order by id desc limit 1) order by random() limit 1 $$;
create function gm.city_firm(f bigint) returns numeric[] language plpgsql stable set search_path='' as $$ -- 대비한 회사는 나쁜 영향은 40%만, 좋은 영향은 1.5배로 받는다
#variable_conflict use_column
begin return (select array[case when not exists(select 1 from gm.city_prep p where p.cid=c.id and p.pid=x.owner) then z.m when z.m<1 then 1-(1-z.m)*0.4 else 1+(z.m-1)*1.5 end,0,0] from gm.city c join gm.city_def() d on d.kind=c.kind,gm.firms x,lateral (select coalesce((d.fx->'inds'->>x.ind)::numeric,1) m) z where c.state='live' and x.id=f limit 1); end $$;
create function gm.do_city(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare c gm.city; f gm.firms:=gm.my_firm(me); m numeric; d record;
begin
  select * into c from gm.city where state in('warn','live') order by id desc limit 1; if c.id is null then return gm.fail('지금은 대비할 사건이 없어요.'); end if; if f.id is null then return gm.fail('회사가 있어야 대비할 수 있어요.'); end if; if c.state='live' then return gm.fail('이미 시작돼서 늦었어요.'); end if;
  if exists(select 1 from gm.city_prep where cid=c.id and pid=me) then return gm.fail('이미 대비했어요.'); end if; select * into d from gm.city_def() q where q.kind=c.kind; if d.fx->'inds'->>f.ind is null then return gm.fail('우리 업종에는 영향이 없는 사건이에요.'); end if;
  if gm.free_cash(me)<200000 then return gm.fail('대비하는 데 20만원이 필요해요.'); end if; perform gm.pay(me,-200000,'도시 사건 대비'); insert into gm.city_prep values(c.id,me); return gm.ok('대비를 마쳤어요. 손해는 줄고 이득은 커져요.');
end $$;
create function gm.city_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare c gm.city; d record; a record;
begin
  select * into c from gm.city order by id desc limit 1; if c.id is null then perform gm.city_new(interval '5 minutes'); return; end if;
  if c.state='done' then perform gm.city_new((75+random()*90)*interval '1 minute'); delete from gm.city where id<c.id-8; return; end if;
  select * into d from gm.city_def() q where q.kind=c.kind;
  if c.state='wait' and c.warns<=now() then
    if c.ends<now() then update gm.city set state='done' where id=c.id; return; end if; -- 아무도 없을 때 지나간 사건
    update gm.city set state='warn' where id=c.id; perform gm.news('[예고] '||d.name||' '||d.warn); insert into gm.notes(pid,kind,body,link) select id,'city','[예고] '||d.name||'. '||d.warn,'city' from gm.players where not npc and path is not null and seen_at>now()-interval '90 seconds';
  elsif c.state='warn' and c.starts<=now() then
    update gm.city set state='live' where id=c.id; for a in select key,value::numeric v from jsonb_each_text(d.fx->'areas') loop update gm.areas set idx=idx*a.v,target=target*a.v where id=a.key; end loop;
    perform gm.news('[속보] '||d.name||'! '||d.body); insert into gm.notes(pid,kind,body,link) select id,'city',d.name||' 시작! '||d.body,'city' from gm.players where not npc and path is not null and seen_at>now()-interval '90 seconds';
  elsif c.state='live' and c.ends<=now() then update gm.city set state='done' where id=c.id; for a in select key,value::numeric v from jsonb_each_text(d.fx->'areas') loop update gm.areas set target=target/a.v where id=a.key; end loop; perform gm.news(d.name||' 상황이 끝났다. 도시가 일상으로 돌아왔다.'); end if;
end $$;
create function gm.city_view(me bigint,arg text) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (with f as(select (gm.my_firm(me)).*) select jsonb_build_object('now',(select jsonb_build_object('id',c.id,'state',c.state,'kind',c.kind,'name',d.name,'art',d.art,'body',case c.state when 'live' then d.body else d.warn end,'left',case c.state when 'live' then gm.secs(c.ends) else gm.secs(c.starts) end,'span',extract(epoch from c.ends-c.starts)::int,'deliver',d.fx->'deliver','foot',d.fx->'foot',
      'inds',(select jsonb_agg(jsonb_build_object('id',i.id,'name',i.name,'m',e.value::numeric) order by e.value::numeric desc) from jsonb_each_text(d.fx->'inds') e join gm.inds i on i.id=e.key),'areas',(select jsonb_agg(jsonb_build_object('name',a.name,'m',e.value::numeric)) from jsonb_each_text(d.fx->'areas') e join gm.areas a on a.id=e.key),
      'prep',exists(select 1 from gm.city_prep where cid=c.id and pid=me),'mine',(select (d.fx->'inds'->>f.ind)::numeric from f)) from gm.city c join gm.city_def() d on d.kind=c.kind where c.state in('warn','live') order by c.id desc limit 1),
   'firm',(select jsonb_build_object('name',f.name,'ind',f.ind,'ind_name',i.name) from f join gm.inds i on i.id=f.ind),'past',coalesce((select jsonb_agg(jsonb_build_object('name',d.name,'art',d.art,'ago',floor(extract(epoch from now()-c.ends))::int) order by c.id desc) from (select * from gm.city where state='done' and ends<now() order by id desc limit 6) c join gm.city_def() d on d.kind=c.kind),'[]'),
   'inds',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'demand',round(demand,2),'pct',round((demand/ref-1)*100,1)) order by demand desc) from (select * from gm.inds order by demand desc limit 6) q))); end $$;
insert into gm.hooks(kind,name,fn,ord) values('act','city','do_city',0),('view','city','city_view',0),('tick','city','city_tick',112),('firm','city','city_firm',0);

-- ==================================================================== 14. 추월 알림: 1분마다 순위를 견주고, 한 사람에게 30분에 한 번만 묶어서 알린다
create table gm.ranks(pid bigint primary key references gm.players on delete cascade, rk int, nk int, pend bigint[] not null default '{}', noted timestamptz); -- rk 지난 순위, nk 이번 순위
alter table gm.meta add column rank_at timestamptz not null default 'epoch';
create function gm.rank_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare r record; k int; nm text;
begin
  if (select rank_at from gm.meta)>now()-interval '60 seconds' then return; end if; update gm.meta set rank_at=now() where true;
  update gm.ranks set nk=null where true;
  insert into gm.ranks(pid,nk) select id,row_number() over(order by w desc,id) from (select id,gm.worth(id) w from gm.players where not npc and path is not null and seen_at>now()-interval '3 days' order by seen_at desc limit 200) q on conflict(pid) do update set nk=excluded.nk;
  -- 지난번에는 뒤에 있었는데 지금은 앞에 있는 사람을 모은다. 다시 내려간 사람은 뺀다
  update gm.ranks m set pend=coalesce((select array_agg(o.pid) from gm.ranks o where o.nk<m.nk and (o.pid=any(m.pend) or o.rk>m.rk)),'{}') where m.nk is not null and (cardinality(m.pend)>0 or exists(select 1 from gm.ranks o where o.nk<m.nk and o.rk>m.rk));
  update gm.ranks set rk=nk where nk is not null;
  for r in select m.*,(select o.pid from gm.ranks o where o.pid=any(m.pend) order by o.rk desc limit 1) f from gm.ranks m where cardinality(pend)>0 and nk is not null and (noted is null or noted<now()-interval '30 minutes') loop
    k:=cardinality(r.pend); nm:=gm.pname(r.f); perform gm.note(r.pid,'rank',nm||case when k>1 then ' 외 '||(k-1)||'명이' else '이(가)' end||' 순자산 순위에서 나를 앞질렀어요. 지금 '||r.rk||'위예요.','rank'); update gm.ranks set pend='{}',noted=now() where pid=r.pid; end loop;
end $$;
create function gm.rank_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.ranks where pid=p; update gm.ranks set pend=array_remove(pend,p) where p=any(pend) $$;
insert into gm.hooks(kind,name,fn,ord) values('tick','rank','rank_tick',113),('reborn','rank','rank_reborn',99);

-- 홈의 "지금 벌어지는 일": 급한 것부터 다섯 개까지
create function gm.trade_events(me bigint) returns jsonb language plpgsql stable set search_path='' as $$ 
#variable_conflict use_column
begin return (select coalesce(jsonb_agg(jsonb_build_object('kind',k,'title',t,'left',l,'link',h) order by o,l),'[]') from (select * from (
   select 0 o,'city' k,case c.state when 'live' then d.name||' 진행 중 · 배달료 x'||(d.fx->>'deliver') else '[예고] '||d.name||' · 곧 시작해요' end t,case c.state when 'live' then gm.secs(c.ends) else gm.secs(c.starts) end l,'city' h from gm.city c join gm.city_def() d on d.kind=c.kind where c.state in('warn','live')
   union all select 1,'deal','[추심] '||coalesce(gm.pname(q.lender),q.npc)||'에게 '||gm.won3(q.owed)||' 갚기',gm.secs(case q.state when 'late' then q.due+interval '10 minutes' else q.due end),'loans:mine' from gm.ploans q where borrower=me and (state='late' or state='live' and due<now()+interval '10 minutes')
   union all select 1,'deal',k.name||' · '||coalesce(gm.pname(q.pid),q.npc)||' '||gm.won3(q.amt)||' 제안',gm.secs(q.ends),'flea:mine' from gm.flea_deals q join gm.flea_items i on i.id=q.item join gm.flea_kinds k on k.id=i.kind where i.owner=me and q.status='open' and q.ends>now()
   union all select 2,'deal','[한정판] '||name||case when opens>now() then ' · 곧 발매' else ' · '||stock||'개 남음' end,case when opens>now() then gm.secs(opens) else gm.secs(closes) end,'resell' from gm.drops where state<>'done' and opens<now()+interval '3 minutes'
   union all select 3,'play',h.name||' 대 '||a.name||case g.state when 'live' then ' · 중계 중' else ' · 곧 시작' end,case g.state when 'live' then gm.secs(g.kick+interval '95 seconds') else gm.secs(g.kick) end,'predict' from gm.games g join gm.teams h on h.id=g.h join gm.teams a on a.id=g.a where g.state='bet' and g.kick<now()+interval '2 minutes' or g.state='live' and exists(select 1 from gm.bets where gid=g.id and pid=me)
   union all select 4,'play',id||'회 복권 추첨 · 1등 '||gm.won3(pot),gm.secs(closes),'lotto' from gm.lottos where not done and closes<now()+interval '3 minutes'
   union all select 5,'play','신도시 '||spot||'번 땅 '||case kind when 'sub' then '청약' else '경매' end||' 마감',gm.secs(closes),'season' from gm.plots where state='open' and closes<now()+interval '10 minutes') z order by o,l limit 5) zz); end $$;
insert into gm.hooks(kind,name,fn,ord) values('events','trade','trade_events',50);
create function gm.trade_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ begin return gm.flea_worth(p)+gm.delivery_worth(p)+gm.miner_worth(p)+gm.index_worth(p)+gm.loans_worth(p)+gm.lend_worth(p)+gm.predict_worth(p)+gm.map_worth(p)+gm.season_worth(p); end $$;
insert into gm.hooks(kind,name,fn,ord) values('worth','trade','trade_worth',0);

-- 새 표는 전부 잠근다. 밖에서는 gm_do, gm_sync로만 들어온다
do $$ declare t text; begin for t in select tablename from pg_tables where schemaname='gm' and not rowsecurity loop execute format('alter table gm.%I enable row level security',t); end loop; end $$;
revoke all on all functions in schema gm from public;
