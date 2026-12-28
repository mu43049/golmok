-- 살아 있는 시장. AI들이 1초마다 사고팔아 주식, 코인, 고물 시세가 계속 움직인다.
-- 누가 상태를 물을 때마다 지난 시간만큼 시장을 돌린다. 아무도 없던 시간은 굵게 건너뛰며 채운다.
alter table gm.meta add column last_step timestamptz not null default now(), add column sim_at timestamptz not null default now(), add column steps bigint not null default 0;
alter table gm.companies add column kind text not null default 'stock', add column tick int not null default 10, add column vol numeric not null default 0.00035,
  add column base numeric, add column mom numeric not null default 0, add column high int, add column low int, add column volume bigint not null default 0,
  add column prev int, add column qmid int not null default 0, add column ord int not null default 0, add column sector text not null default 'food', add column stepped_at timestamptz not null default now();
create index on gm.companies(stepped_at);
alter table gm.trades add column up boolean not null default true;
create table gm.candles(cid text references gm.companies, t timestamptz, o int not null, h int not null, l int not null, c int not null, v bigint not null, primary key(cid,t));
create table gm.goods(id text primary key, name text not null, unit text not null, price int not null, fair numeric not null, base numeric not null, vol numeric not null, ref_price int not null, ref_day bigint not null default 0, step int not null, ord int not null);
create table gm.events(id int generated always as identity primary key, body text not null, fx jsonb not null);
alter table gm.candles enable row level security; alter table gm.goods enable row level security; alter table gm.events enable row level security;

insert into gm.players(name,name_key,npc) values('개미들','개미들',true);
do $$ begin if (select id from gm.players where name='개미들')<>3 then raise exception 'AI 계정 번호가 3이 아니다'; end if; end $$;
update gm.companies set ord=1,tick=5,vol=0.00035 where true;
insert into gm.companies(id,name,total,ceo,last_price,fair,ref_price,kind,tick,vol,ord,sector) values
 ('gimbap','삼각김밥천국',100000,null,3400,3400,3400,'stock',5,0.0003,2,'food'),
 ('ramyun','꼬불라면',100000,null,8700,8700,8700,'stock',10,0.0003,3,'food'),
 ('chicken','바삭치킨',100000,null,15600,15600,15600,'stock',10,0.0003,4,'food'),
 ('coffee','졸음커피',100000,null,4100,4100,4100,'stock',5,0.0003,5,'food'),
 ('bakery','달빛제과',100000,null,6200,6200,6200,'stock',10,0.0003,6,'food'),
 ('mart','알뜰마트',100000,null,11800,11800,11800,'stock',10,0.0003,7,'food'),
 ('bong','봉유통',100000,null,5200,5200,5200,'stock',10,0.0003,8,'food'),
 ('hanbing','한빙수산',100000,null,1000,1000,1000,'stock',1,0.0003,9,'food'),
 ('cold','달리는냉장',100000,null,1480,1480,1480,'stock',1,0.00035,10,'logi'),
 ('quick','번개퀵',100000,null,2300,2300,2300,'stock',5,0.00035,11,'logi'),
 ('taxi','낭만택시',100000,null,7400,7400,7400,'stock',10,0.00035,12,'logi'),
 ('ship','한강해운',100000,null,950,950,950,'stock',1,0.00035,13,'logi'),
 ('air','구름항공',100000,null,18300,18300,18300,'stock',10,0.00035,14,'logi'),
 ('nangman','낭만전자',100000,null,12400,12400,12400,'stock',10,0.00045,15,'tech'),
 ('chip','모래반도체',100000,null,64000,64000,64000,'stock',100,0.00045,16,'tech'),
 ('phone','깨진액정',100000,null,890,890,890,'stock',1,0.00045,17,'tech'),
 ('cloud','뭉게클라우드',100000,null,27500,27500,27500,'stock',50,0.00045,18,'tech'),
 ('nunchi','눈치에이아이',100000,null,41200,41200,41200,'stock',50,0.00045,19,'tech'),
 ('app','손가락앱',100000,null,5600,5600,5600,'stock',10,0.00045,20,'tech'),
 ('bamsaem','밤샘게임즈',100000,null,23800,23800,23800,'stock',50,0.0005,21,'game'),
 ('ppopgi','뽑기스튜디오',100000,null,9100,9100,9100,'stock',10,0.0005,22,'game'),
 ('dot','도트공방',100000,null,3100,3100,3100,'stock',5,0.0005,23,'game'),
 ('build','튼튼건설',100000,null,14200,14200,14200,'stock',10,0.00035,24,'build'),
 ('cement','굳은시멘트',100000,null,4700,4700,4700,'stock',5,0.00035,25,'build'),
 ('land','골목개발',100000,null,2100,2100,2100,'stock',5,0.00035,26,'build'),
 ('apt','햇살주택',100000,null,33000,33000,33000,'stock',50,0.00035,27,'build'),
 ('bank','낭만은행',100000,null,9800,9800,9800,'stock',10,0.0003,28,'fin'),
 ('card','긁어카드',100000,null,6600,6600,6600,'stock',10,0.0003,29,'fin'),
 ('sec','개미증권',100000,null,5300,5300,5300,'stock',10,0.0003,30,'fin'),
 ('ins','든든보험',100000,null,12900,12900,12900,'stock',10,0.0003,31,'fin'),
 ('star','별빛엔터',100000,null,31500,31500,31500,'stock',50,0.0005,32,'ent'),
 ('music','떼창뮤직',100000,null,7800,7800,7800,'stock',10,0.0005,33,'ent'),
 ('cine','팝콘시네마',100000,null,4300,4300,4300,'stock',5,0.0005,34,'ent'),
 ('tv','골목방송',100000,null,2700,2700,2700,'stock',5,0.0005,35,'ent'),
 ('car','부릉자동차',100000,null,48500,48500,48500,'stock',50,0.00035,36,'auto'),
 ('battery','오래배터리',100000,null,72000,72000,72000,'stock',100,0.00035,37,'auto'),
 ('tire','구른타이어',100000,null,16400,16400,16400,'stock',10,0.00035,38,'auto'),
 ('steel','묵직제철',100000,null,21000,21000,21000,'stock',50,0.00035,39,'auto'),
 ('bio','튼튼바이오',100000,null,37000,37000,37000,'stock',50,0.0005,40,'bio'),
 ('pharm','감기약품',100000,null,8400,8400,8400,'stock',10,0.0005,41,'bio'),
 ('beauty','물광화장품',100000,null,13700,13700,13700,'stock',10,0.0005,42,'bio'),
 ('pet','댕냥사료',100000,null,5900,5900,5900,'stock',10,0.0005,43,'bio'),
 ('oil','낭만정유',100000,null,26000,26000,26000,'stock',50,0.0003,44,'energy'),
 ('sun','햇볕에너지',100000,null,3900,3900,3900,'stock',5,0.0003,45,'energy'),
 ('gas','따뜻가스',100000,null,10500,10500,10500,'stock',10,0.0003,46,'energy'),
 ('power','번쩍전력',100000,null,19000,19000,19000,'stock',10,0.0003,47,'energy'),
 ('nyang','냥코인',10000000,null,850,850,850,'coin',1,0.001,48,'coin'),
 ('pyeji','폐지코인',10000000,null,124,124,124,'coin',1,0.0014,49,'coin'),
 ('nang','낭만코인',10000000,null,3120,3120,3120,'coin',1,0.0009,50,'coin'),
 ('meong','멍코인',10000000,null,167,167,167,'coin',1,0.0015,51,'coin'),
 ('moon','달나라',10000000,null,86,86,86,'coin',1,0.0018,52,'coin'),
 ('bitgol','비트골목',10000000,null,4820000,4820000,4820000,'coin',1000,0.0007,53,'coin'),
 ('ether','이더낭만',10000000,null,312000,312000,312000,'coin',100,0.0008,54,'coin'),
 ('kimchi','김치코인',10000000,null,2450,2450,2450,'coin',1,0.0011,55,'coin'),
 ('jonber','존버코인',10000000,null,310,310,310,'coin',1,0.0013,56,'coin'),
 ('meoktwi','먹튀토큰',10000000,null,73,73,73,'coin',1,0.002,57,'coin'),
 ('frog','개구리밈',10000000,null,64,64,64,'coin',1,0.002,58,'coin'),
 ('nunchicoin','눈치코인',10000000,null,1280,1280,1280,'coin',1,0.0012,59,'coin'),
 ('ppopgicoin','뽑기토큰',10000000,null,540,540,540,'coin',1,0.0013,60,'coin');
update gm.companies set base=fair,high=last_price,low=last_price,prev=last_price where true;
update gm.holdings set qty=2850 where cid='saebyeok' and pid=2;
insert into gm.holdings(cid,pid,qty) values('saebyeok',3,2850);
insert into gm.holdings(cid,pid,qty) select c.id,x,c.total/2 from gm.companies c, unnest(array[2,3]) x where c.id<>'saebyeok';
insert into gm.goods(id,name,unit,price,fair,base,vol,ref_price,step,ord) values
 ('paper','폐지','kg',120,120,120,0.0012,120,1,1),('scrap','고철','kg',400,400,400,0.0012,400,5,2),('copper','구리선','kg',2400,2400,2400,0.0014,2400,10,3),
 ('fan','고장 난 선풍기','개',2000,2000,2000,0.001,2000,10,4),('card','감정 전 카드','개',300,300,300,0.003,300,10,5);
insert into gm.events(body,fx) values
 ('폭염 예보. 생수와 얼음 주문이 몰린다.','{"hanbing":8,"cold":5,"saebyeok":3,"power":4}'),
 ('장마 시작. 골목 유동 인구가 줄었다.','{"saebyeok":-4,"@food":-2,"paper":-10}'),
 ('구리 국제 시세 급등.','{"copper":15,"scrap":6,"steel":4}'),
 ('고물상 창고가 가득 찼다. 매입가 인하.','{"paper":-8,"scrap":-8,"copper":-6}'),
 ('고물상 재고 바닥. 매입가 인상.','{"paper":10,"scrap":8}'),
 ('중고 선풍기 수요 급증.','{"fan":20}'),
 ('희귀 카드 감정가 재평가.','{"card":40}'),
 ('새벽상회 삼각김밥 품절 대란.','{"saebyeok":6,"gimbap":4}'),
 ('새벽상회 야간 알바 구인난.','{"saebyeok":-5}'),
 ('유가 급등. 운송비 부담이 커진다.','{"@logi":-4,"oil":7,"@auto":-2}'),
 ('유가 급락. 운송업계 숨통.','{"@logi":4,"oil":-7}'),
 ('기준금리 인상 발표.','{"@fin":4,"@build":-5,"@tech":-3,"@coin":-4}'),
 ('기준금리 인하 발표.','{"@fin":-3,"@build":5,"@tech":3,"@coin":5}'),
 ('낭만특별시 재개발 구역 지정.','{"@build":7,"land":6}'),
 ('지하철 새 노선 개통.','{"@build":3,"@food":2,"taxi":-5}'),
 ('대규모 정전 발생.','{"power":-8,"@food":-2,"battery":6}'),
 ('반도체 수출 호조.','{"@tech":5,"chip":5}'),
 ('신작 게임 대흥행 소식.','{"@game":7}'),
 ('게임 확률 조작 논란.','{"@game":-8}'),
 ('아이돌 월드투어 매진.','{"@ent":7}'),
 ('연예계 대형 스캔들.','{"@ent":-7}'),
 ('전기차 보조금 확대.','{"@auto":5,"battery":6}'),
 ('신약 임상 통과 소문.','{"@bio":8}'),
 ('신약 임상 실패 소문.','{"@bio":-9}'),
 ('관광객 급증. 골목 상권 활기.','{"@food":4,"@ent":2,"air":5}'),
 ('금융위기 우려 확산.','{"@fin":-6,"@build":-4,"@tech":-4,"@auto":-4,"@coin":-8}'),
 ('외국인 대량 순매수.','{"@tech":3,"@fin":3,"@auto":3}'),
 ('코인 시장에 큰손 등장.','{"@coin":7}'),
 ('코인 거래소 점검 소문.','{"@coin":-7}'),
 ('{name}, 깜짝 실적 발표.','{"?":8}'),
 ('{name}, 실적 부진.','{"?":-8}'),
 ('{name}, 대형 계약 체결.','{"?":6}'),
 ('{name} 대표 구설수.','{"?":-6}'),
 ('{name}, 자사주 매입 발표.','{"?":5}'),
 ('{name}에 인수설.','{"?":10}'),
 ('{name} 공장 화재.','{"?":-9}'),
 ('{name}, 유명 방송인이 언급했다.','{"?coin":18}'),
 ('{name} 대량 매도 포착.','{"?coin":-15}'),
 ('{name} 개발자 잠적설.','{"?coin":-20}'),
 ('{name}, 편의점 결제 도입 발표.','{"?coin":12}');

create function gm.rnd() returns numeric language sql volatile set search_path='' as $$ select ((random()+random()+random()+random()-2)*1.732)::numeric $$;

-- 체결 한 건 정산 (AI 계정 2, 3은 돈을 따지지 않는다)
create or replace function gm.settle(c text,buyer bigint,bmode text,seller bigint,smode text,pr int,q int) returns void language plpgsql set search_path='' as $$
declare amt bigint:=pr::bigint*q; tx bigint:=amt*20/10000; net bigint:=amt-tx; h gm.holdings; k int; rel bigint; relp bigint; ln bigint:=0; rp bigint; ts timestamptz; lp int;
begin
  select sim_at into ts from gm.meta;
  insert into gm.holdings(cid,pid) values(c,buyer),(c,seller) on conflict do nothing;
  if bmode='margin' then ln:=amt/2; end if;
  if buyer not in(2,3) then perform gm.pay(buyer,-(amt-ln),'매수'); end if;
  select * into h from gm.holdings where cid=c and pid=buyer;
  k:=least(q,h.short_qty);
  if k>0 then
    relp:=h.short_proceeds*k/h.short_qty; rel:=h.short_margin*k/h.short_qty;
    update gm.holdings set short_qty=short_qty-k,short_proceeds=short_proceeds-relp,short_margin=short_margin-rel,called_at=null where cid=c and pid=buyer;
    update gm.holdings set qty=qty+k where cid=c and pid=2;
  end if;
  update gm.holdings set qty=qty+q-k, loan=loan+ln, interest_at=case when loan=0 and short_qty=0 then now() else interest_at end where cid=c and pid=buyer;
  if smode='short' then
    update gm.holdings set qty=qty-q where cid=c and pid=2;
    update gm.holdings set interest_at=case when short_qty=0 and loan=0 then now() else interest_at end, short_qty=short_qty+q,short_proceeds=short_proceeds+net,short_margin=short_margin+amt/2 where cid=c and pid=seller;
    perform gm.pay(seller,net,'공매도'); update gm.meta set tax=tax+tx where true;
  else
    update gm.holdings set qty=qty-q where cid=c and pid=seller;
    if seller not in(2,3) then
      select loan into rp from gm.holdings where cid=c and pid=seller; rp:=least(rp,net);
      update gm.holdings set loan=loan-rp where cid=c and pid=seller;
      perform gm.pay(seller,net-rp,'매도'); update gm.meta set tax=tax+tx where true;
    end if;
  end if;
  select last_price into lp from gm.companies where id=c;
  insert into gm.trades(cid,price,qty,buyer,seller,at,up) values(c,pr,q,buyer,seller,ts,pr>=lp);
  update gm.companies set last_price=pr,high=greatest(high,pr),low=least(low,pr),volume=volume+q where id=c;
  insert into gm.candles(cid,t,o,h,l,c,v) values(c,date_trunc('minute',ts),pr,pr,pr,pr,q)
    on conflict(cid,t) do update set h=greatest(gm.candles.h,pr),l=least(gm.candles.l,pr),c=pr,v=gm.candles.v+q;
end $$;

-- 이자와 담보 점검
create function gm.check_margin(c_id text) returns void language plpgsql set search_path='' as $$
declare c gm.companies; h gm.holdings; d int; fee bigint; ratio numeric;
begin
  for h in select * from gm.holdings where cid=c_id and (loan>0 or short_qty>0) order by pid loop
    select * into c from gm.companies where id=c_id;
    d:=floor(extract(epoch from now()-h.interest_at)/14400);
    if d>0 then
      fee:=least(h.short_margin,h.short_qty::bigint*c.last_price*d/1000);
      update gm.holdings set loan=loan+loan*d/1000,short_margin=short_margin-fee,interest_at=interest_at+d*interval '4 hours' where cid=h.cid and pid=h.pid returning * into h;
      if fee>0 then perform gm.pay(h.pid,-fee,'대여료'); end if;
    end if;
    -- 신용 130%, 공매도 120% 아래면 3영업일(12시간) 유예. 105% 아래면 바로 정리
    if h.loan>0 then ratio:=h.qty::numeric*c.last_price/h.loan; if ratio>=1.3 then ratio:=9; end if;
    else ratio:=(h.short_proceeds+h.short_margin)::numeric/(h.short_qty::bigint*c.last_price); if ratio>=1.2 then ratio:=9; end if; end if;
    if ratio=9 then if h.called_at is not null then update gm.holdings set called_at=null where cid=h.cid and pid=h.pid; end if;
    elsif ratio<1.05 or h.called_at<now()-interval '12 hours' then perform gm.force(h.pid,h.cid);
    elsif h.called_at is null then update gm.holdings set called_at=now() where cid=h.cid and pid=h.pid; end if;
  end loop;
end $$;

-- 종목 하나를 dt초만큼 돌린다: 적정가 이동, 호가 갱신, AI 주문
create function gm.step_one(c_id text,dt numeric) returns void language plpgsql set search_path='' as $$
declare c gm.companies; f numeric; r numeric; lo int; hi int; b0 int; unit int; i int; q int; left_ int; q2 int; q3 int; av int; n int; pb numeric; sd text; px int; sq numeric:=sqrt(dt);
begin
  select * into c from gm.companies where id=c_id;
  if c.ref_day<>gm.day() then
    update gm.companies set ref_day=gm.day(),ref_price=last_price,high=last_price,low=last_price,volume=0 where id=c_id returning * into c;
  end if;
  r:=(c.last_price-c.prev)::numeric/greatest(c.prev,1);
  c.mom:=greatest(-0.02,least(0.02,c.mom*0.92+r));
  c.base:=c.base*(1+gm.rnd()*c.vol*0.2*sq);
  f:=c.fair*0.8+c.last_price*0.2;
  f:=f*(1+gm.rnd()*c.vol*sq+c.mom*0.06); f:=f+(c.base-f)*(1-exp(-0.003*dt));
  if c.kind='stock' then lo:=(ceil(c.ref_price*0.7/c.tick)*c.tick)::int; hi:=(floor(c.ref_price*1.3/c.tick)*c.tick)::int; else lo:=c.tick; hi:=2000000000; end if;
  f:=greatest(lo,least(hi,f));
  b0:=greatest(lo,least(hi-c.tick,(floor(f/c.tick)*c.tick)::int));
  unit:=greatest(1,round(120000/f))::int;
  update gm.companies set fair=f,base=c.base,mom=c.mom,prev=last_price,qmid=b0,stepped_at=now() where id=c_id;
  -- 호가를 새로 낸다. 유저 주문과 가격이 만나면 그 자리에서 체결된다
  if b0<>c.qmid or random()<0.35 then
    delete from gm.orders where cid=c_id and pid=2;
    select qty into q2 from gm.holdings where cid=c_id and pid=2; select qty into q3 from gm.holdings where cid=c_id and pid=3;
    if q3*10<(q2+q3)*3 or q3*10>(q2+q3)*7 then
      update gm.holdings set qty=(q2+q3)/2 where cid=c_id and pid=3; update gm.holdings set qty=q2+q3-(q2+q3)/2 where cid=c_id and pid=2;
    end if;
    av:=gm.free_shares(2,c_id);
    for i in 1..5 loop
      px:=b0-c.tick*(i-1);
      if px>=lo then q:=unit*(1+floor(random()*4)::int); left_:=gm.match(2,c_id,'buy',px,q,'cash');
        if left_>0 then insert into gm.orders(cid,pid,side,mode,price,qty) values(c_id,2,'buy','cash',px,left_); end if; end if;
      px:=b0+c.tick*i; q:=least(av,unit*(1+floor(random()*4)::int));
      if px<=hi and q>0 then left_:=gm.match(2,c_id,'sell',px,q,'cash'); av:=av-q;
        if left_>0 then insert into gm.orders(cid,pid,side,mode,price,qty) values(c_id,2,'sell','cash',px,left_); end if; end if;
    end loop;
  end if;
  -- AI 주문: 적정가보다 싸면 사고 비싸면 판다. 오르는 중이면 따라 산다. 가끔 큰손이 온다
  n:=case when random()<0.15 then 0 when random()<0.8 then 1 else 2 end;
  pb:=0.5+greatest(-0.3,least(0.3,(f-c.last_price)/c.last_price*10))+greatest(-0.15,least(0.15,c.mom*6));
  for i in 1..n loop
    sd:=case when random()<pb then 'buy' else 'sell' end;
    q:=unit*(1+floor(random()*3)::int); if random()<0.03 then q:=q*8; end if;
    if sd='buy' then px:=least(hi,b0+c.tick*3);
    else px:=greatest(lo,b0-c.tick*2); select least(q,qty) into q from gm.holdings where cid=c_id and pid=3; end if;
    if q>0 then perform gm.match(3,c_id,sd,px,q,'cash'); end if;
  end loop;
  perform gm.check_margin(c_id);
end $$;

create function gm.event() returns void language plpgsql set search_path='' as $$
declare e gm.events; k text; v numeric; nm text; pick text;
begin
  select * into e from gm.events order by random() limit 1;
  for k,v in select key,value::numeric from jsonb_each_text(e.fx) loop
    if k in('?','?coin') then
      select id,name into pick,nm from gm.companies where kind=case k when '?' then 'stock' else 'coin' end order by random() limit 1;
      update gm.companies set base=base*(1+v/100),fair=fair*(1+v*0.6/100) where id=pick;
    elsif left(k,1)='@' then
      update gm.companies set base=base*(1+v/100),fair=fair*(1+v*0.6/100) where sector=substr(k,2);
    else
      update gm.companies set base=base*(1+v/100),fair=fair*(1+v*0.6/100) where id=k;
      update gm.goods set base=greatest(base*(1+v/200),1),fair=fair*(1+v/100) where id=k;
    end if;
  end loop;
  perform gm.news(replace(e.body,'{name}',coalesce(nm,'')));
end $$;

-- 지난 시간만큼 시장을 돌린다. 보고 있는 종목은 매초, 나머지는 돌아가며 몇 초에 한 번씩
create function gm.advance(p_focus text default null) returns void language plpgsql set search_path='' as $$
declare m gm.meta; el numeric; i int; c record; gd bigint:=gm.day(); dt numeric;
begin
  select * into m from gm.meta;
  if now()-m.last_step<interval '1 second' then return; end if;
  if not pg_try_advisory_xact_lock(7301) then return; end if;
  select * into m from gm.meta; el:=extract(epoch from now()-m.last_step);
  if el<1 then return; end if;
  if el>30 then -- 아무도 없던 시간: 종목마다 굵게 네 걸음
    dt:=least(el,14400)/4; -- 호출 하나가 3초 제한에 걸리지 않게 1초만 쓰고, 남은 종목은 다음 호출들이 이어서 채운다
    for c in select id from gm.companies order by stepped_at loop
      exit when clock_timestamp()-now()>interval '1 second';
      for i in 1..4 loop
        update gm.meta set sim_at=m.last_step+(el*i/4)*interval '1 second' where true;
        perform gm.step_one(c.id,dt);
      end loop;
    end loop;
  else
    update gm.meta set sim_at=now() where true;
    for c in (select id,stepped_at from gm.companies where id=p_focus) union (select id,stepped_at from gm.companies order by stepped_at limit 10) loop
      perform gm.step_one(c.id,greatest(1,least(60,extract(epoch from now()-c.stepped_at))));
    end loop;
  end if;
  dt:=least(el,14400);
  update gm.goods set ref_price=price,ref_day=gd where ref_day<>gd;
  update gm.goods set fair=greatest(base*0.4,least(base*2.5,fair*(1+gm.rnd()*vol*sqrt(dt))+(base-fair)*(1-exp(-0.004*dt)))) where true;
  update gm.goods set price=greatest(step,(round(fair/step)*step)::int),base=base+(case id when 'paper' then 120 when 'scrap' then 400 when 'copper' then 2400 when 'fan' then 2000 else 300 end-base)*(1-exp(-0.0005*dt)) where true;
  for i in 1..(case when el>30 then 3 else 1 end) loop
    if random()<least(0.6,0.004*dt) then perform gm.event(); end if;
  end loop;
  update gm.meta set last_step=now(),sim_at=now(),steps=steps+1,rev=rev+1 where true;
  if (m.steps+1)%120=0 then
    delete from gm.trades where at<now()-interval '10 minutes';
    delete from gm.candles where t<now()-interval '6 hours';
    delete from gm.runs where started_at<now()-interval '1 day';
    delete from gm.ledger where at<now()-interval '14 days';
    delete from gm.feed where id<(select max(id)-300 from gm.feed);
  end if;
end $$;
create or replace function gm.tick() returns void language sql set search_path='' as $$ select gm.advance() $$;

-- 상태 --------------------------------------------------------------
drop function public.gm_state(text,bigint);
create function public.gm_state(p_token text,p_focus text default 'saebyeok',p_full boolean default true) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); c gm.companies; v gm.votes; vj jsonb; rk jsonb; res jsonb; sb gm.companies;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.')||'{"auth":false}'; end if;
  perform gm.advance(p_focus);
  if exists(select 1 from gm.votes where not closed and closes_at<=now()) then perform gm.lock(); perform gm.close_votes(); end if;
  update gm.players set seen_at=now() where id=me and seen_at<now()-interval '30 seconds';
  select * into c from gm.companies where id=p_focus;
  res:=jsonb_build_object('ok',true,'now',extract(epoch from now())::bigint,
    'me',(select jsonb_build_object('name',p.name,'cash',p.cash,'free',gm.free_cash(p.id),'net_worth',gm.worth(p.id)) from gm.players p where p.id=me),
    'goods',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'unit',unit,'price',price,'ref',ref_price) order by ord) from gm.goods),
    'x',0);
  if p_full or p_focus='' then res:=res||jsonb_build_object('market',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'kind',kind,'sector',sector,'last',last_price,'ref',ref_price,'tick',tick) order by ord) from gm.companies)); end if;
  if c.id is not null then res:=res||jsonb_build_object('focus',jsonb_build_object('id',c.id,'name',c.name,'kind',c.kind,'last',c.last_price,'ref',c.ref_price,'tick',c.tick,'high',c.high,'low',c.low,'volume',c.volume,
      'ceo',(select name from gm.players where id=c.ceo),
      'asks',coalesce((select jsonb_agg(jsonb_build_object('price',price,'qty',q) order by price) from(select price,sum(qty) q from gm.orders where cid=c.id and side='sell' group by price order by price limit 5) x),'[]'),
      'bids',coalesce((select jsonb_agg(jsonb_build_object('price',price,'qty',q) order by price desc) from(select price,sum(qty) q from gm.orders where cid=c.id and side='buy' group by price order by price desc limit 5) x),'[]'),
      'trades',coalesce((select jsonb_agg(jsonb_build_object('price',price,'qty',qty,'up',up) order by id desc) from(select * from gm.trades where cid=c.id order by id desc limit 8) x),'[]'),
      'candles',coalesce((select jsonb_agg(jsonb_build_array(extract(epoch from x.t)::bigint,x.o,x.h,x.l,x.c,x.v) order by x.t) from(select * from gm.candles where cid=c.id order by t desc limit 90) x),'[]'),
      'pos',coalesce((select jsonb_build_object('qty',qty,'loan',loan,'short_qty',short_qty,'called',called_at is not null) from gm.holdings where pid=me and cid=c.id),'{"qty":0,"loan":0,"short_qty":0,"called":false}'),
      'orders',coalesce((select jsonb_agg(jsonb_build_object('id',id,'side',side,'mode',mode,'price',price,'qty',qty) order by id desc) from gm.orders where pid=me and cid=c.id),'[]'))); end if;
  if not p_full then return res; end if;
  select * into sb from gm.companies where id='saebyeok';
  select * into v from gm.votes where cid=sb.id order by id desc limit 1;
  if v.id is not null then
    select jsonb_build_object('id',v.id,'title',v.title,'total',sb.total,'threshold',sb.total/2+1,'closed',v.closed,'passed',v.passed,'closes_in',greatest(0,ceil(extract(epoch from v.closes_at-now()))),
      'yes',coalesce(sum(shares) filter(where choice='yes'),0),'no',coalesce(sum(shares) filter(where choice='no'),0),'abstain',coalesce(sum(shares) filter(where choice='abstain'),0),'pending',coalesce(sum(shares) filter(where choice is null),0),
      'my_votes',coalesce(sum(shares) filter(where pid=me),0),'my_choice',coalesce(max(choice) filter(where pid=me),'')) into vj from gm.ballots where vote_id=v.id;
  end if;
  with w as(select p.id,p.name,gm.worth(p.id) n,p.seen_at>now()-interval '90 seconds' o from gm.players p where not p.npc), k as(select *,rank() over(order by n desc) k from w)
  select jsonb_build_object('list',coalesce((select jsonb_agg(jsonb_build_object('rank',k,'name',name,'net_worth',n,'online',o,'me',id=me) order by k,id) from (select * from k order by k,id limit 50) q),'[]'),
    'mine',(select k from k where id=me),'count',(select count(*) from k),'online',(select count(*) from k where o)) into rk;
  return res||jsonb_build_object('ranking',rk,'vote',coalesce(vj,'null'),
    'saebyeok_ceo',(select name from gm.players where id=sb.ceo),
    'holdings',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'name',x.name,'kind',x.kind,'qty',h.qty,'loan',h.loan,'short_qty',h.short_qty,'last',x.last_price) order by x.ord) from gm.holdings h join gm.companies x on x.id=h.cid where h.pid=me and (h.qty>0 or h.loan>0 or h.short_qty>0)),'[]'),
    'feed',coalesce((select jsonb_agg(jsonb_build_object('id',id,'kind',kind,'who',who,'body',body,'me',pid=me) order by id) from(select * from gm.feed order by id desc limit 30) x),'[]'));
end $$;

drop function public.gm_cancel(text);
create function public.gm_cancel(p_token text,p_company text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); n int;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  perform gm.lock(); delete from gm.orders where pid=me and (p_company is null or cid=p_company); get diagnostics n=row_count;
  if n=0 then return gm.fail('걸어 둔 주문이 없어요.'); end if;
  return jsonb_build_object('ok',true,'msg','걸어 둔 주문 '||n||'건을 취소했어요.');
end $$;

-- 수색 정산: 그 순간의 고물 시세로 값을 치고, 많이 팔린 물건은 값이 조금 내린다
create or replace function public.gm_scavenge_finish(p_token text,p_run uuid,p_placed jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); r gm.runs; e jsonb; i int; x int; y int; t int; a int; b int; used boolean[]:=array_fill(false,array[16]); seen int[]:='{}'; pay_ bigint:=0; pr int;
  ws int[]:='{2,2,1,2,1,2,1}'; hs int[]:='{1,2,1,1,1,2,1}'; kg numeric[]:='{4,9,1.5,3,1,1,1}'; gid text[]:='{paper,paper,scrap,scrap,copper,fan,card}';
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  select * into r from gm.runs where id=p_run and pid=me for update;
  if not found or r.done then return gm.fail('이미 끝난 수색이에요.'); end if;
  update gm.runs set done=true where id=r.id;
  if r.started_at<now()-interval '60 seconds' then return gm.fail('시간이 너무 지나 수색이 무효가 됐어요.'); end if;
  if jsonb_typeof(p_placed) is distinct from 'array' or jsonb_array_length(p_placed)>16 then return gm.fail('손수레를 확인할 수 없어요.'); end if;
  if jsonb_array_length(p_placed)>0 and r.started_at>now()-jsonb_array_length(p_placed)*interval '0.35 seconds' then return gm.fail('너무 빨라요.'); end if;
  perform gm.lock();
  for e in select value from jsonb_array_elements(p_placed) loop
    i:=(e->>0)::int; x:=(e->>1)::int; y:=(e->>2)::int;
    if i is null or x is null or y is null or i<0 or i>=jsonb_array_length(r.items) or i=any(seen) then return gm.fail('손수레를 확인할 수 없어요.'); end if;
    seen:=seen||i; t:=(r.items->>i)::int+1;
    if x<0 or y<0 or x+ws[t]>4 or y+hs[t]>4 then return gm.fail('손수레 밖으로 나갔어요.'); end if;
    for a in x..x+ws[t]-1 loop for b in y..y+hs[t]-1 loop
      if used[b*4+a+1] then return gm.fail('물건이 겹쳤어요.'); end if; used[b*4+a+1]:=true; end loop; end loop;
    select price into pr from gm.goods where id=gid[t];
    pay_:=pay_+round(pr*kg[t]);
    update gm.goods set fair=fair*(1-0.0006*kg[t]) where id=gid[t];
  end loop;
  if pay_>0 then perform gm.pay(me,pay_,'골목 수색'); end if;
  return jsonb_build_object('ok',true,'pay',pay_);
exception when invalid_text_representation or numeric_value_out_of_range then return gm.fail('손수레를 확인할 수 없어요.');
end $$;

revoke all on all functions in schema gm from public;
do $$ declare f record; begin for f in select p.oid::regprocedure s from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'gm\_%' loop
  execute format('revoke all on function %s from public',f.s); execute format('grant execute on function %s to anon,authenticated',f.s); end loop; end $$;

-- 처음 열었을 때 차트가 비어 있지 않게 지난 시간을 미리 돌려 둔다. 올린 뒤 나눠서 부른다: gm.warmup(90,61), gm.warmup(60,31), gm.warmup(30,1)
create function gm.warmup(p_from int,p_to int) returns void language plpgsql set search_path='' as $$
declare i int; c record; begin
  for i in reverse p_from..p_to loop
    update gm.meta set sim_at=date_trunc('minute',now())-i*interval '1 minute' where true;
    for c in select id from gm.companies order by ord loop perform gm.step_one(c.id,45); end loop;
    if i%15=0 then perform gm.event(); end if;
  end loop;
  if p_to<=1 then -- 기준가는 45분 전 값으로 잡아 오른 종목과 내린 종목이 섞이게 한다
    update gm.companies co set ref_price=x.o,ref_day=gm.day(),high=x.hi,low=x.lo from (
      select cid,max(o) filter(where rn=45) o,max(h) filter(where rn<=45) hi,min(l) filter(where rn<=45) lo from (select *,row_number() over(partition by cid order by t desc) rn from gm.candles) q group by cid) x
      where x.cid=co.id and x.o is not null;
  end if;
  update gm.companies set high=greatest(high,last_price),low=least(low,last_price) where true;
  update gm.meta set last_step=now(),sim_at=now() where true;
end $$;
revoke all on function gm.warmup(int,int) from public;
