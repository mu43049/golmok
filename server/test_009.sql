-- 009_power.sql 시험. 빈 DB에 001,002,004,005,006,007,009 를 올린 뒤 실행한다
\set ON_ERROR_STOP 1
\pset pager off
\pset format unaligned
\pset tuples_only on
create temp table u(n text,t text);
create function pg_temp.d(n_ text,f text,p jsonb) returns jsonb language sql as $$ select public.gm_do((select t from u where n=n_),f,p) $$;
create function pg_temp.v(n_ text,vw text,a text default '') returns jsonb language sql as $$ select public.gm_sync((select t from u where n=n_),'-',true,vw,a)->'data' $$;
create function pg_temp.id(n_ text) returns bigint language sql as $$ select id from gm.players where name=n_ $$;
create function pg_temp.f(n_ text) returns bigint language sql as $$ select id from gm.firms where name=n_ $$;
create function pg_temp.ok(l text,r jsonb,want boolean default true) returns void language plpgsql as $$ begin if (r->>'ok')::boolean is distinct from want then raise exception '% : %',l,r; end if; raise notice 'ok % %',l,r->>'msg'; end $$;
create function pg_temp.is(l text,b boolean) returns void language plpgsql as $$ begin if b is not true then raise exception 'FAIL %',l; end if; raise notice 'is %',l; end $$;
create function pg_temp.sound() returns void language plpgsql as $$ declare r record; begin -- 총량과 음수
  for r in select c.id,c.total,(select sum(qty) from gm.holdings where cid=c.id) h from gm.companies c where c.total<>(select sum(qty) from gm.holdings where cid=c.id) loop raise exception 'shares %',r; end loop;
  for r in select f.id,f.total from gm.firms f where cid is null and not closed and total<>(select sum(qty) from gm.stakes where firm=f.id) loop raise exception 'stakes %',r; end loop;
  for r in select f.id from gm.firms f join gm.companies c on c.id=f.cid where f.total<>c.total loop raise exception 'firm total %',r; end loop;
  if exists(select 1 from gm.players where cash<0) then raise exception 'neg cash %',(select string_agg(name||cash,',') from gm.players where cash<0); end if;
  if exists(select 1 from gm.firms where vault<0) then raise exception 'neg vault'; end if;
  if exists(select 1 from gm.errs) then raise exception 'errs %',(select string_agg(fn||': '||msg,' | ') from gm.errs); end if; end $$;
create function pg_temp.pass(s numeric) returns void language plpgsql as $$ begin update gm.meta set last_econ=last_econ-s*interval '1 second' where true; perform public.gm_sync((select t from u limit 1),'-',true,'home',''); end $$;
insert into u select n,public.gm_join(n,'pass123')->>'token' from unnest('{한사장,민사원,박대표,최백수,오전무}'::text[]) n;
select pg_temp.d('한사장','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"sense","path":"founder","firm":"한소프트","ind":"it"}');
select pg_temp.d('박대표','setup','{"stats":{"dev":2,"sales":4,"craft":7,"num":2,"talk":1,"body":4},"passive":"network","path":"founder","firm":"박건설","ind":"build"}');
select pg_temp.d('민사원','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"worker","path":"employee"}');
select pg_temp.d('최백수','setup','{"stats":{"dev":2,"sales":3,"craft":5,"num":4,"talk":3,"body":3},"passive":"heart","path":"employee"}');
select pg_temp.d('오전무','setup','{"stats":{"dev":7,"sales":4,"craft":1,"num":4,"talk":3,"body":1},"passive":"saver","path":"founder","firm":"오전산","ind":"it"}');
update gm.players set cash=900000000 where not npc; update gm.firms set vault=50000000,office=3,good_months=3 where true;
-- 한소프트를 상장시킨다. 직원: 민사원 + NPC 셋
select pg_temp.d('한사장','offer','{"to":"민사원","terms":{"wage":1900000,"bonus":10,"stock":0,"title":1,"months":12,"fee":500000}}'); select pg_temp.d('민사원','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','accept'));
select pg_temp.d('한사장','firm','{"act":"apps"}'); select pg_temp.d('한사장','firm','{"act":"hire","n":0}') from generate_series(1,3); select pg_temp.ok('ipo',pg_temp.d('한사장','ipo','{}'));
update gm.ipos set closes=now() where true; select pg_temp.pass(5); select pg_temp.is('listed',(select cid is not null from gm.firms where name='한소프트')); select pg_temp.sound();
create temp table h as select cid from gm.firms where name='한소프트';

\echo '== 1 공개매수'
select pg_temp.ok('tender low',pg_temp.d('박대표','tender',jsonb_build_object('act','open','cid','cold','qty',60000,'price',100)),false);
select pg_temp.ok('tender null',pg_temp.d('박대표','tender','{"act":"open","cid":"cold"}'),false);
select pg_temp.ok('tender coin',pg_temp.d('박대표','tender','{"act":"open","cid":"nyang","qty":100000,"price":2000}'),false);
select pg_temp.ok('tender rich',pg_temp.d('박대표','tender',jsonb_build_object('act','open','cid','battery','qty',60000,'price',(select ceil(last_price*1.3) from gm.companies where id='battery'))),false);
-- 돈 보존: 묶인 돈은 순자산에 남는다
create temp table w as select gm.worth(pg_temp.id('박대표')) v;
select pg_temp.ok('tender cold',pg_temp.d('박대표','tender',jsonb_build_object('act','open','cid','cold','qty',55000,'price',(select ceil(last_price*1.4) from gm.companies where id='cold'))));
select pg_temp.is('worth keeps hold',(select v-gm.worth(pg_temp.id('박대표')) from w) between 0 and 2000000);
select pg_temp.ok('dup',pg_temp.d('박대표','tender',jsonb_build_object('act','open','cid','cold','qty',2000,'price',3000)),false);
select pg_temp.ok('own accept',pg_temp.d('박대표','tender','{"act":"accept","id":1,"qty":10}'),false);
select pg_temp.ok('no shares',pg_temp.d('최백수','tender','{"act":"accept","id":1,"qty":10}'),false);
select pg_temp.ok('rival low',pg_temp.d('오전무','tender',jsonb_build_object('act','open','cid','cold','qty',2000,'price',(select ceil(last_price*1.1) from gm.companies where id='cold'))),false);
select pg_temp.ok('early cancel',pg_temp.d('박대표','tender','{"act":"cancel","id":1}'),false);
-- NPC 주주가 조금씩 판다. 과반이면 바로 대표
do $$ declare i int; begin for i in 1..40 loop update gm.pw_tenders set at=at-interval '14 seconds',closes=closes-interval '14 seconds' where cid='cold'; perform pg_temp.pass(14); exit when (select ceo from gm.companies where id='cold') is not null; end loop; raise notice 'npc sold after % s, got %',i*14,(select got from gm.pw_tenders where id=1); end $$;
select id,price,want,got,hold,state,npc from gm.pw_tenders where cid='cold';
select pg_temp.sound(); select left(pg_temp.v('박대표','tender','cold')::text,300);
do $$ declare i int; begin for i in 1..40 loop update gm.pw_tenders set closes=closes-interval '14 seconds',at=at-interval '14 seconds' where state='open'; perform pg_temp.pass(14); end loop; end $$;
update gm.pw_tenders set closes=now(),rival=true where state='open'; select pg_temp.pass(2);
select pg_temp.is('all closed, hold 0',not exists(select 1 from gm.pw_tenders where state='open' or hold<>0));
-- 유저 상장사: 공격, 수락, 맞불, 백기사, 황금낙하산
update gm.companies set ceo=pg_temp.id('박대표') where id='cold'; -- 표본에 따라 과반이 안 될 수도 있어 다음 시험을 위해 정해 둔다
select pg_temp.ok('chute not ceo',pg_temp.d('박대표','tender',jsonb_build_object('act','chute','cid',(select cid from h),'amount',1000000)),false);
select pg_temp.ok('chute big',pg_temp.d('한사장','tender',jsonb_build_object('act','chute','cid',(select cid from h),'amount',900000000000)),false);
select pg_temp.ok('chute',pg_temp.d('한사장','tender',jsonb_build_object('act','chute','cid',(select cid from h),'amount',500000)));
select pg_temp.ok('chute once',pg_temp.d('한사장','tender',jsonb_build_object('act','chute','cid',(select cid from h),'amount',500000)),false);
select pg_temp.ok('knight w/o attack',pg_temp.d('한사장','tender',jsonb_build_object('act','knight','cid',(select cid from h),'to','최백수','qty',100,'price',(select last_price from h join gm.companies on id=cid))),false);
select pg_temp.ok('attack',pg_temp.d('오전무','tender',jsonb_build_object('act','open','cid',(select cid from h),'qty',(select total/2+300 from h join gm.companies on id=cid),'price',(select ceil(last_price*1.2) from h join gm.companies on id=cid))));
select pg_temp.is('ceo alerted',exists(select 1 from gm.notes where pid=pg_temp.id('한사장') and kind='fight'));
select pg_temp.ok('knight new',pg_temp.d('한사장','tender',jsonb_build_object('act','knight','cid',(select cid from h),'to','최백수','src','new','qty',1000,'price',(select ceil(last_price*0.8) from h join gm.companies on id=cid))));
select pg_temp.ok('knight own none',pg_temp.d('한사장','tender',jsonb_build_object('act','knight','cid',(select cid from h),'to','민사원','src','own','qty',10,'price',(select last_price from h join gm.companies on id=cid))),false);
select pg_temp.ok('knight ride',pg_temp.d('최백수','tender',jsonb_build_object('act','ride','id',(select max(id) from gm.pw_knights)))); select pg_temp.sound();
select pg_temp.ok('knight ride again',pg_temp.d('최백수','tender',jsonb_build_object('act','ride','id',(select max(id) from gm.pw_knights))),false);
select pg_temp.ok('counter',pg_temp.d('한사장','tender',jsonb_build_object('act','open','cid',(select cid from h),'qty',500,'price',(select ceil(max(price)*1.05) from gm.pw_tenders where state='open'))));
select pg_temp.is('defend side',(select side='defend' from gm.pw_tenders where pid=pg_temp.id('한사장')));
select pg_temp.ok('raise low',pg_temp.d('오전무','tender',jsonb_build_object('act','raise','id',(select max(id) from gm.pw_tenders where pid=pg_temp.id('오전무')),'price',1)),false);
select pg_temp.ok('raise',pg_temp.d('오전무','tender',jsonb_build_object('act','raise','id',(select max(id) from gm.pw_tenders where pid=pg_temp.id('오전무')),'price',(select ceil(max(price)*1.05) from gm.pw_tenders where state='open'),'qty',(select total/2+300 from h join gm.companies on id=cid))));
select left(pg_temp.v('한사장','tender',(select cid from h))::text,80);
-- 대표가 마음을 바꿔 자기 주식을 공격자에게 판다: 과반이 넘어가고 낙하산이 펴진다
select pg_temp.ok('accept',pg_temp.d('한사장','tender',jsonb_build_object('act','accept','id',(select max(id) from gm.pw_tenders where pid=pg_temp.id('오전무')),'qty',(select total/2+300 from h join gm.companies on id=cid))));
select pg_temp.is('taken',(select ceo from gm.companies where id=(select cid from h))=pg_temp.id('오전무') and (select owner from gm.firms where cid=(select cid from h))=pg_temp.id('오전무'));
select pg_temp.is('chute paid',exists(select 1 from gm.ledger where pid=pg_temp.id('한사장') and reason='황금낙하산' and amount=500000)); select pg_temp.is('ex path',(select path from gm.players where name='한사장')='employee');
select pg_temp.sound();
-- 환생하면 묶인 돈과 약속이 정리된다
select pg_temp.ok('t3',pg_temp.d('최백수','tender',jsonb_build_object('act','open','cid','ship','qty',5000,'price',(select ceil(last_price*1.3) from gm.companies where id='ship'))));
select pg_temp.ok('reborn',pg_temp.d('최백수','reborn','{}')); select pg_temp.is('worth 0',gm.worth(pg_temp.id('최백수'))=0 and not exists(select 1 from gm.pw_tenders where pid=pg_temp.id('최백수') and state='open'));
select pg_temp.d('최백수','setup','{"stats":{"dev":2,"sales":3,"craft":5,"num":4,"talk":3,"body":3},"passive":"heart","path":"employee"}'); update gm.players set cash=900000000 where name='최백수';
-- 한사장이 되찾는다 (뒤 시험은 한사장이 한소프트 대표인 채로 간다)
do $$ declare i int; begin for i in 1..60 loop update gm.pw_tenders set closes=closes-interval '14 seconds',at=at-interval '14 seconds' where state='open'; perform pg_temp.pass(14); end loop; end $$; update gm.pw_tenders set closes=closes-interval '1 hour' where true; update gm.pw_tenders set state='end' where npc;
select pg_temp.ok('return',pg_temp.d('한사장','tender',jsonb_build_object('act','open','cid',(select cid from h),'qty',(select total/2+300 from h join gm.companies on id=cid),'price',(select ceil(last_price*1.2) from h join gm.companies on id=cid))));
select pg_temp.ok('accept2',pg_temp.d('오전무','tender',jsonb_build_object('act','accept','id',(select max(id) from gm.pw_tenders),'qty',(select qty from gm.holdings where cid=(select cid from h) and pid=pg_temp.id('오전무')))));
select pg_temp.is('back',(select owner from gm.firms where cid=(select cid from h))=pg_temp.id('한사장')); select pg_temp.is('오전산 kept',(select firm_id from gm.players where name='오전무')=pg_temp.f('오전산')); select pg_temp.sound();
-- NPC 큰손: 강제로 부르게 한다
do $$ declare i int; begin update gm.pw_tenders set state='end',hold=0 where false; for i in 1..60 loop update gm.pw_tenders set closes=closes-interval '14 seconds',at=at-interval '14 seconds' where state='open'; perform pg_temp.pass(14); end loop; update gm.pw_tenders set at=at-interval '3 hours' where npc and state<>'open'; for i in 1..5000 loop exit when exists(select 1 from gm.pw_tenders where npc and state='open' and cid=(select cid from h)); perform gm.pw_tender_tick(60); end loop; raise notice 'whale at %',i; end $$;
select pg_temp.is('whale',exists(select 1 from gm.pw_tenders where npc and cid=(select cid from h)));
select pg_temp.ok('sell to whale',pg_temp.d('한사장','tender',jsonb_build_object('act','accept','id',(select max(id) from gm.pw_tenders),'qty',10)));
update gm.pw_tenders set closes=now() where state='open'; select pg_temp.pass(5); select pg_temp.sound();

\echo '== 2 합병'
select pg_temp.ok('merge listed no',pg_temp.d('오전무','merge',jsonb_build_object('act','propose','firm',pg_temp.f('한소프트'),'price',9000000)),false);
select pg_temp.ok('merge no vault',pg_temp.d('오전무','merge',jsonb_build_object('act','propose','firm',pg_temp.f('박건설'),'price',500000000)),false);
select pg_temp.ok('merge null',pg_temp.d('오전무','merge','{"act":"propose"}'),false);
select pg_temp.ok('merge self',pg_temp.d('박대표','merge',jsonb_build_object('act','propose','firm',pg_temp.f('박건설'),'price',9000000)),false);
select pg_temp.ok('propose',pg_temp.d('오전무','merge',jsonb_build_object('act','propose','firm',pg_temp.f('박건설'),'price',30000000,'wage',3000000)));
select pg_temp.ok('wrong turn',pg_temp.d('오전무','merge','{"act":"accept","id":1}'),false); select pg_temp.ok('others',pg_temp.d('민사원','merge','{"act":"accept","id":1}'),false);
select pg_temp.ok('counter',pg_temp.d('박대표','merge','{"act":"counter","id":1,"price":45000000,"wage":4000000}'));
select left(pg_temp.v('오전무','merge','1')::text,200);
insert into gm.jobs(npc,stats,trait,firm,wage,ends,month) values('시험이','{"craft":6,"body":5}','성실',pg_temp.f('박건설'),900000,gm.day()+999,gm.day());
create temp table m0 as select (select sum(cash) from gm.players where not npc)+(select sum(vault+deposit) from gm.firms where not closed) s,(select cash from gm.players where name='박대표') c;
select pg_temp.ok('accept',pg_temp.d('오전무','merge','{"act":"accept","id":1}'));
select pg_temp.is('money kept',abs((select sum(cash) from gm.players where not npc)+(select sum(vault+deposit) from gm.firms where not closed)-(select s from m0))<100000);
select pg_temp.is('paid',(select cash from gm.players where name='박대표')-(select c from m0) between 44900000 and 45100000);
select pg_temp.is('absorbed',(select closed from gm.firms where id=(select tfirm from gm.pw_mergers where id=1)) and exists(select 1 from gm.jobs where npc='시험이' and firm=pg_temp.f('오전산')));
select pg_temp.is('employee',(select title=5 and wage=4000000 and firm=pg_temp.f('오전산') from gm.jobs where pid=pg_temp.id('박대표')) and (select path from gm.players where name='박대표')='employee');
select pg_temp.sound(); select pg_temp.ok('gone',pg_temp.d('오전무','merge','{"act":"accept","id":1}'),false);
-- 매물 회사
select gm.pw_small_new() ; select pg_temp.ok('small low',pg_temp.d('오전무','merge',jsonb_build_object('act','small','id',(select max(id) from gm.pw_smalls),'price',1000)));
update gm.firms set vault=200000000 where name='오전산'; select pg_temp.ok('small buy',pg_temp.d('오전무','merge',jsonb_build_object('act','small','id',(select max(id) from gm.pw_smalls),'price',900000000)));
select pg_temp.ok('small again',pg_temp.d('오전무','merge',jsonb_build_object('act','small','id',(select max(id) from gm.pw_smalls),'price',900000000)),false);
-- NPC 회사의 제안과 매각
select pg_temp.ok('quit',pg_temp.d('박대표','quit','{}')); select pg_temp.ok('found',pg_temp.d('박대표','found','{"firm":"박리모델링","ind":"interior"}')); update gm.firms set vault=20000000,good_months=1,created_at=now()-interval '5 hours' where name='박리모델링';
do $$ declare i int; begin for i in 1..4000 loop perform gm.pw_merge_tick(60); exit when exists(select 1 from gm.pw_mergers where buyer is null); end loop; end $$;
select pg_temp.ok('npc counter',pg_temp.d('박대표','merge',jsonb_build_object('act','counter','id',(select max(id) from gm.pw_mergers),'price',(select (lim*1.2)::bigint from gm.pw_mergers order by id desc limit 1),'wage',2000000)));
select pg_temp.ok('npc accept',pg_temp.d('박대표','merge',jsonb_build_object('act','accept','stay',true,'id',(select max(id) from gm.pw_mergers)))); select pg_temp.is('npc job',(select cid is not null from gm.jobs where pid=pg_temp.id('박대표')));
-- NPC 상장사 대표가 비상장사를 산다
update gm.players set cash=cash+100000000 where name='최백수'; select pg_temp.ok('found2',pg_temp.d('최백수','found','{"firm":"최공방","ind":"interior"}')); update gm.companies set ceo=pg_temp.id('박대표') where id='cold';
select pg_temp.ok('cold buys',pg_temp.d('박대표','merge',jsonb_build_object('act','propose','cid','cold','firm',pg_temp.f('최공방'),'price',12000000))); select pg_temp.ok('sell',pg_temp.d('최백수','merge',jsonb_build_object('act','accept','id',(select max(id) from gm.pw_mergers)))); select pg_temp.is('jobless',not exists(select 1 from gm.jobs where pid=pg_temp.id('최백수')) and (select path from gm.players where name='최백수')='employee');
select pg_temp.sound(); select left(pg_temp.v('오전무','merge')::text,150);

\echo '== 3 자사주·증자'
create function pg_temp.co() returns gm.companies language sql as $$ select c.* from gm.companies c where id=(select cid from h) $$;
update gm.pw_tenders set state='end',hold=0 where state='open' and npc; update gm.firms set vault=100000000 where name='한소프트';
select pg_temp.ok('cap not mine',pg_temp.d('민사원','capital','{"act":"buyback","qty":10}'),false); select pg_temp.ok('buy much',pg_temp.d('한사장','capital','{"act":"buyback","qty":100000}'),false); select pg_temp.ok('buy null',pg_temp.d('한사장','capital','{"act":"buyback"}'),false);
select pg_temp.ok('buyback',pg_temp.d('한사장','capital','{"act":"buyback","qty":300}')); select pg_temp.sound(); select pg_temp.is('treasury',gm.pw_share((select cid from h),gm.pw_tr())>0 and (select cash=0 from gm.players where id=gm.pw_tr()));
select pg_temp.ok('burn over',pg_temp.d('한사장','capital','{"act":"burn","qty":9999}'),false); select pg_temp.ok('burn',pg_temp.d('한사장','capital','{"act":"burn","qty":100}')); select pg_temp.sound();
select pg_temp.ok('rights disc',pg_temp.d('한사장','capital','{"act":"rights","qty":2000,"disc":90}'),false);
select pg_temp.ok('rights',pg_temp.d('한사장','capital','{"act":"rights","qty":2000,"disc":20}'));
select pg_temp.ok('bonus blocked',pg_temp.d('한사장','capital','{"act":"bonus"}'),false);
select pg_temp.ok('sub ceo',pg_temp.d('한사장','capital','{"act":"sub","id":1,"qty":1500}')); select pg_temp.ok('sub min',pg_temp.d('민사원','capital','{"act":"sub","id":1,"qty":2000}')); select pg_temp.ok('sub dup',pg_temp.d('민사원','capital','{"act":"sub","id":1,"qty":20}'),false);
select left(pg_temp.v('민사원','capital')::text,300);
create temp table m1 as select (select sum(gm.worth(id)) from gm.players where not npc) w,(select total from gm.companies where id=(select cid from h)) t;
update gm.pw_rights set closes=now() where true; select pg_temp.pass(3); select pg_temp.sound(); select 'issued '||(pg_temp.co()).total-(select t from m1)||' of 2000, 민사원 '||gm.pw_share((select cid from h),pg_temp.id('민사원'));
select pg_temp.is('rights done',(select state='done' and sold=(pg_temp.co()).total-(select t from m1) from gm.pw_rights)); select pg_temp.ok('rights twice',pg_temp.d('한사장','capital','{"act":"rights","qty":2000,"disc":20}'),false);
create temp table m2 as select (pg_temp.co()).last_price lp,(pg_temp.co()).total t,gm.pw_share((select cid from h),pg_temp.id('한사장')) q;
select pg_temp.ok('bonus',pg_temp.d('한사장','capital','{"act":"bonus"}')); select pg_temp.is('split',(pg_temp.co()).total=(select t*2 from m2) and gm.pw_share((select cid from h),pg_temp.id('한사장'))=(select q*2 from m2) and abs((pg_temp.co()).last_price-(select lp/2.0 from m2))<=(pg_temp.co()).tick);
select pg_temp.pass(4) from generate_series(1,20); select pg_temp.sound(); select pg_temp.is('price sane',(pg_temp.co()).last_price between (select lp*0.3 from m2) and (select lp*0.8 from m2)); select pg_temp.ok('bonus twice',pg_temp.d('한사장','capital','{"act":"bonus"}'),false);

\echo '== 4 노조'
select pg_temp.ok('not joined',pg_temp.d('민사원','union','{"act":"demand","pct":10}'),false); select pg_temp.ok('no job',pg_temp.d('최백수','union','{"act":"join"}'),false);
select pg_temp.ok('join',pg_temp.d('민사원','union','{"act":"join"}')); select pg_temp.ok('early demand',pg_temp.d('민사원','union','{"act":"demand","pct":10}'),false);
do $$ declare i int; r jsonb; begin for i in 1..60 loop update gm.pw_dues set talk_at=null where true; exit when (select formed from gm.pw_unions limit 1); r:=pg_temp.d('민사원','union','{"act":"talk"}'); end loop; end $$;
select pg_temp.is('formed',(select formed from gm.pw_unions)); select pg_temp.ok('talk cd',pg_temp.d('민사원','union','{"act":"talk"}')); select pg_temp.ok('talk cd2',pg_temp.d('민사원','union','{"act":"talk"}'),false);
select pg_temp.ok('fund',pg_temp.d('민사원','union','{"act":"fund","amount":3000000}')); select pg_temp.ok('fund neg',pg_temp.d('민사원','union','{"act":"fund","amount":-5}'),false);
select pg_temp.ok('demand big',pg_temp.d('민사원','union','{"act":"demand","pct":90}'),false); select pg_temp.ok('demand',pg_temp.d('민사원','union','{"act":"demand","pct":20}'));
select pg_temp.ok('boss offer',pg_temp.d('한사장','union',jsonb_build_object('act','boss_offer','id',(select id from gm.pw_unions),'pct',5))); select pg_temp.ok('not boss',pg_temp.d('오전무','union',jsonb_build_object('act','boss_offer','id',(select id from gm.pw_unions),'pct',5)),false);
create temp table r0 as select rev,cost from gm.firm_rate(pg_temp.f('한소프트')); select pg_temp.ok('strike',pg_temp.d('민사원','union','{"act":"strike"}'));
select pg_temp.is('rev down',(select rev from gm.firm_rate(pg_temp.f('한소프트')))<(select rev*0.7 from r0)); select pg_temp.is('no pay on strike',(select gm.job_pay(j)=0 and gm.job_raw(j)>0 from gm.jobs j where pid=pg_temp.id('민사원')));
select pg_temp.ok('scab',pg_temp.d('한사장','union',jsonb_build_object('act','boss_scab','id',(select id from gm.pw_unions)))); select 'rev '||(select round(rev)||' cost '||round(cost) from r0)||' -> scab rev '||(select round(rev)||' cost '||round(cost) from gm.firm_rate(pg_temp.f('한소프트')));
create temp table w0 as select wage from gm.jobs where pid=pg_temp.id('민사원'); select left(pg_temp.v('한사장','union')::text,150); select left(pg_temp.v('민사원','union')::text,150);
do $$ declare i int; begin for i in 1..45 loop update gm.pw_demands set at=at-interval '14 seconds',ends=ends-interval '14 seconds' where true; perform pg_temp.pass(14); exit when not exists(select 1 from gm.pw_demands where state='strike'); end loop; raise notice 'strike ended at % s: %',i*14,(select pct||' -> '||offer||' '||note||' fund paid '||paid from gm.pw_demands order by id desc limit 1); end $$; select pg_temp.sound();
-- 바로 수락하는 길
delete from gm.pw_demands where true; update gm.pw_unions set next_at=now(),formed=true where true; insert into gm.pw_umem(uid,job) select u.id,j.id from gm.pw_unions u join gm.jobs j on j.firm=u.firm on conflict do nothing; select pg_temp.ok('demand2',pg_temp.d('민사원','union','{"act":"demand","pct":10}')); select pg_temp.ok('boss accept',pg_temp.d('한사장','union',jsonb_build_object('act','boss_accept','id',(select id from gm.pw_unions))));
select pg_temp.is('raised',(select wage from gm.jobs where pid=pg_temp.id('민사원'))>=(select wage*1.09 from w0));
-- NPC 상장사 노조
select pg_temp.ok('npc join',pg_temp.d('박대표','union','{"act":"join"}')); update gm.pw_unions set npc_in=14 where cid is not null; do $$ begin perform gm.pw_uform(id) from gm.pw_unions; end $$; select pg_temp.ok('npc demand',pg_temp.d('박대표','union','{"act":"demand","pct":15}'));
do $$ declare i int; c text:=(select u.cid from gm.pw_unions u where u.cid is not null); begin for i in 1..120 loop update gm.pw_demands set at=at-interval '14 seconds',ends=ends-interval '14 seconds',reply_at=reply_at-interval '14 seconds' where true; perform pg_temp.pass(14); if (select turn='union' and state='talk' from gm.pw_demands order by id desc limit 1) then perform pg_temp.ok('npc strike',pg_temp.d('박대표','union','{"act":"strike"}')); end if; exit when not exists(select 1 from gm.pw_demands where state in('talk','strike')); end loop; raise notice 'npc union: %',(select pct||' -> '||offer||' '||note from gm.pw_demands order by id desc limit 1); end $$; select pg_temp.sound();

\echo '== 5 공급'
select pg_temp.d('박대표','quit','{}'); update gm.players set cash=900000000 where name in('박대표','최백수'); select pg_temp.ok('found',pg_temp.d('박대표','found','{"firm":"박쇼핑","ind":"shop"}')); update gm.firms set vault=50000000,office=3 where name='박쇼핑'; select pg_temp.d('박대표','firm',jsonb_build_object('act','switch','id',pg_temp.f('박쇼핑')));
select pg_temp.ok('sup null',pg_temp.d('한사장','supply','{"act":"propose"}'),false); select pg_temp.ok('sup self',pg_temp.d('한사장','supply',jsonb_build_object('act','propose','role','sell','firm',pg_temp.f('한소프트'),'price',300000,'months',3)),false);
select pg_temp.ok('propose',pg_temp.d('한사장','supply',jsonb_build_object('act','propose','role','sell','firm',pg_temp.f('박쇼핑'),'price',(select est/2 from gm.pw_quote('it','shop',pg_temp.f('한소프트'),pg_temp.f('박쇼핑'))),'months',3)));
create temp table dd as select max(id) id from gm.pw_deals; select pg_temp.ok('turn',pg_temp.d('한사장','supply',jsonb_build_object('act','sign','id',(select id from dd))),false); select pg_temp.ok('stranger',pg_temp.d('오전무','supply',jsonb_build_object('act','sign','id',(select id from dd))),false);
select pg_temp.ok('counter',pg_temp.d('박대표','supply',jsonb_build_object('act','counter','id',(select id from dd),'price',200000,'months',2)));
create temp table r5 as select (gm.firm_rate(pg_temp.f('박쇼핑'))).rev b,(gm.firm_rate(pg_temp.f('한소프트'))).rev s; select pg_temp.ok('sign',pg_temp.d('한사장','supply',jsonb_build_object('act','sign','id',(select id from dd))));
select pg_temp.is('buyer up 10%',abs((gm.firm_rate(pg_temp.f('박쇼핑'))).rev/(select b from r5)-1.1)<0.001); select pg_temp.is('seller income',abs((gm.firm_rate(pg_temp.f('한소프트'))).rev-(select s from r5)-(select price/14400.0 from gm.pw_deals where id=(select id from dd)))<0.01);
select pg_temp.ok('break',pg_temp.d('박대표','supply',jsonb_build_object('act','break','id',(select id from dd)))); select pg_temp.is('penalty got',exists(select 1 from gm.notes where pid=pg_temp.id('한사장') and body like '%위약금 20만원%')); select pg_temp.sound();
select pg_temp.ok('npc buy',pg_temp.d('박대표','supply',jsonb_build_object('act','propose','role','buy','cid','quick','price',(select est from gm.pw_quote('logistics','shop',null,pg_temp.f('박쇼핑'))),'months',4))); update dd set id=(select max(id) from gm.pw_deals) where true; select pg_temp.ok('npc sign',pg_temp.d('박대표','supply',jsonb_build_object('act','sign','id',(select id from dd))));
update gm.pw_deals set state='gone' where state='open'; select pg_temp.ok('npc sell low',pg_temp.d('한사장','supply',jsonb_build_object('act','propose','role','sell','cid','bank','price',(select est*2 from gm.pw_quote('it','finance',pg_temp.f('한소프트'),null)),'months',2))); update dd set id=(select max(id) from gm.pw_deals) where true; select pg_temp.ok('npc sell sign',pg_temp.d('한사장','supply',jsonb_build_object('act','sign','id',(select id from dd))));
do $$ declare i int; begin for i in 1..2000 loop perform gm.pw_supply_tick(60); exit when exists(select 1 from gm.pw_deals where state='open' and lim is not null); end loop; end $$; select pg_temp.is('npc offer',exists(select 1 from gm.pw_deals where state='open' and lim is not null));
update gm.pw_deals set ends=gm.day() where id=(select id from dd); select pg_temp.pass(3); select pg_temp.is('expired',(select state='done' from gm.pw_deals where id=(select id from dd))); select left(pg_temp.v('박대표','supply')::text,300);
select pg_temp.ok('close firm',pg_temp.d('박대표','firm','{"act":"close"}')); select pg_temp.is('deals gone',not exists(select 1 from gm.pw_deals d join gm.firms f on f.id in(d.sf,d.bf) where f.closed and d.state in('open','on'))); select pg_temp.sound();

\echo '== 6 지점'
select pg_temp.ok('b bad',pg_temp.d('한사장','branch','{"act":"up","area":"moon"}'),false); select pg_temp.ok('b none',pg_temp.d('한사장','branch','{"act":"promo","area":"old"}'),false);
create temp table r6 as select (gm.firm_rate(pg_temp.f('한소프트'))).rev v; update gm.firms set vault=300000000 where name in('한소프트','오전산');
select pg_temp.ok('open',pg_temp.d('한사장','branch','{"act":"up","area":"old"}')); select pg_temp.is('user top',(select firm=pg_temp.f('한소프트') from gm.pw_tops where area='old')); select 'rev x'||round((gm.firm_rate(pg_temp.f('한소프트'))).rev/(select v from r6),3);
select pg_temp.d('오전무','branch','{"act":"up","area":"old"}') from generate_series(1,4); select pg_temp.is('stolen',(select firm=pg_temp.f('오전산') from gm.pw_tops where area='old') and exists(select 1 from gm.notes where pid=pg_temp.id('한사장') and body like '%빼앗겼어요!'));
select pg_temp.ok('hit',pg_temp.d('한사장','branch',jsonb_build_object('act','hit','area','old','firm',pg_temp.f('오전산')))); select pg_temp.ok('hit2',pg_temp.d('한사장','branch',jsonb_build_object('act','hit','area','old','firm',pg_temp.f('오전산'))),false); select pg_temp.ok('hit npc',pg_temp.d('한사장','branch','{"act":"hit","area":"old","name":"원조국밥"}')); select pg_temp.ok('promo',pg_temp.d('한사장','branch','{"act":"promo","area":"old"}'));
select left(pg_temp.v('한사장','branch')::text,900); select pg_temp.ok('close',pg_temp.d('오전무','branch','{"act":"close","area":"old"}')); select pg_temp.pass(5) from generate_series(1,10); select pg_temp.sound();

\echo '== 7 특허'
create temp table pt as select id from gm.pw_patents where ind='it' and tier=1;
select pg_temp.ok('p money',pg_temp.d('한사장','patent',jsonb_build_object('act','start','id',(select id from pt),'money',1000)),false); select pg_temp.ok('p other ind',pg_temp.d('한사장','patent',jsonb_build_object('act','start','id',(select id from gm.pw_patents where ind='farm' limit 1),'money',2000000)),false);
select pg_temp.ok('start',pg_temp.d('한사장','patent',jsonb_build_object('act','start','id',(select id from pt),'money',1500000))); select pg_temp.ok('start2',pg_temp.d('오전무','patent',jsonb_build_object('act','start','id',(select id from pt),'money',3000000))); select pg_temp.ok('twice',pg_temp.d('오전무','patent',jsonb_build_object('act','start','id',(select id from pt),'money',3000000)),false);
select pg_temp.ok('rush',pg_temp.d('한사장','patent','{"act":"rush"}')) from generate_series(1,3); select pg_temp.ok('rush4',pg_temp.d('한사장','patent','{"act":"rush"}'),false); select left(pg_temp.v('한사장','patent')::text,700);
delete from gm.pw_research where npc is not null; update gm.pw_research set chance=1,done_at=now() where firm=pg_temp.f('한소프트'); select pg_temp.pass(2); select pg_temp.is('registered',(select firm=pg_temp.f('한소프트') from gm.pw_patents where id=(select id from pt))); select pg_temp.is('late refund',(select state='late' from gm.pw_research where firm=pg_temp.f('오전산')));
select 'holder '||array_to_string(gm.pw_patent_firm(pg_temp.f('한소프트')),',')||' payer '||array_to_string(gm.pw_patent_firm(pg_temp.f('오전산')),',');
select pg_temp.ok('sue self',pg_temp.d('한사장','patent',jsonb_build_object('act','sue','id',(select id from pt))),false); select pg_temp.ok('sue',pg_temp.d('오전무','patent',jsonb_build_object('act','sue','id',(select id from pt)))); select pg_temp.ok('sue once',pg_temp.d('오전무','patent',jsonb_build_object('act','sue','id',(select id from pt))),false);
select pg_temp.ok('defend',pg_temp.d('한사장','patent',jsonb_build_object('act','defend','id',(select max(id) from gm.pw_suits)))); update gm.pw_suits set chance=1,closes=now() where true; select pg_temp.pass(2); select pg_temp.is('void',(select firm is null from gm.pw_patents where id=(select id from pt))); select pg_temp.sound();

\echo '== 8 스톡옵션과 공약'
select pg_temp.d('한사장','offer','{"to":"민사원","terms":{"wage":1900000,"bonus":10,"months":12}}'); do $$ begin if not exists(select 1 from gm.jobs where pid=pg_temp.id('민사원')) then perform pg_temp.d('민사원','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','accept')); end if; end $$;
select pg_temp.ok('grant npc',pg_temp.d('한사장','option','{"act":"grant","to":"최백수","qty":10,"strike":10000}'),false); select pg_temp.ok('grant much',pg_temp.d('한사장','option','{"act":"grant","to":"민사원","qty":999999,"strike":10000}'),false);
select pg_temp.ok('grant',pg_temp.d('한사장','option',jsonb_build_object('act','grant','to','민사원','qty',300,'strike',(pg_temp.co()).last_price))); select pg_temp.ok('early use',pg_temp.d('민사원','option','{"act":"use","id":1}'),false); update gm.pw_options set vest=gm.day() where true;
select pg_temp.ok('not mine',pg_temp.d('최백수','option','{"act":"use","id":1}'),false); select pg_temp.ok('use',pg_temp.d('민사원','option','{"act":"use","id":1}')); select pg_temp.ok('use2',pg_temp.d('민사원','option','{"act":"use","id":1}'),false); select pg_temp.sound();
select pg_temp.ok('unlisted grant none',pg_temp.d('오전무','option','{"act":"grant","to":"민사원","qty":10,"strike":10000}'),false);
-- 공약: 민사원이 해임안을 내고, 한사장이 배당 약속을 건다
select pg_temp.is('propose',(public.gm_propose((select t from u where n='민사원'),(select cid from h))->>'ok')::boolean); select pg_temp.ok('oath bad',pg_temp.d('한사장','option',jsonb_build_object('act','oath','cid',(select cid from h),'kind','div','val',99)),false);
select pg_temp.ok('oath stranger',pg_temp.d('오전무','option',jsonb_build_object('act','oath','cid',(select cid from h),'kind','div','val',10)),false);
select pg_temp.ok('oath '||k,pg_temp.d('한사장','option',jsonb_build_object('act','oath','cid',(select cid from h),'kind',k,'val',v))) from (values('div',10),('wage',5),('equip',2),('hold',1),('gift',200000)) z(k,v); select pg_temp.v('한사장','meeting',(select cid from h))->'vote'->>'pledge_no';
update gm.votes set closes_at=now() where not closed; select pg_temp.pass(2); select pg_temp.pass(2); select pg_temp.is('due',(select count(*)=5 from gm.pw_oaths where state='due'));
select pg_temp.ok('dividend',pg_temp.d('한사장','firm',jsonb_build_object('act','dividend','amount',(select vault/9 from gm.firms where name='한소프트')))); select pg_temp.ok('raise',pg_temp.d('한사장','option','{"act":"raise","pct":5}')); select pg_temp.ok('gift',pg_temp.d('한사장','option',jsonb_build_object('act','gift','cid',(select cid from h),'amount',200000)));
select left(pg_temp.v('한사장','option')::text,1500); select pg_temp.pass(2); select pg_temp.is('kept3',(select count(*)=3 from gm.pw_oaths where state='kept')); create temp table cr as select credit from gm.players where name='한사장'; update gm.pw_oaths set due=now() where state='due'; select pg_temp.pass(2);
select pg_temp.is('broken',(select state='broken' from gm.pw_oaths where kind='equip') and (select state='kept' from gm.pw_oaths where kind='hold') and (select credit from gm.players where name='한사장')=(select credit-45 from cr)); select pg_temp.is('news',exists(select 1 from gm.feed where body like '[공약 파기]%')); select pg_temp.sound();
-- 합병하면 지점과 특허가 따라온다. 상장사가 비상장사를 산다. 그다음 폐업과 환생
select pg_temp.ok('b',pg_temp.d('오전무','branch','{"act":"up","area":"campus"}')); update gm.pw_patents set firm=pg_temp.f('오전산'),reg=reg+1,ends=gm.day()+5 where ind='it' and tier=2; update gm.firms set vault=300000000 where name in('한소프트','오전산'); update gm.pw_mergers set at=at-interval '1 day' where true;
select pg_temp.ok('merge2',pg_temp.d('한사장','merge',jsonb_build_object('act','propose','firm',pg_temp.f('오전산'),'price',250000000,'wage',2000000))); create temp table z as select max(id) id,pg_temp.f('오전산') f from gm.pw_mergers; select pg_temp.ok('merge2 ok',pg_temp.d('오전무','merge',jsonb_build_object('act','accept','id',(select id from z),'stay',true)));
select pg_temp.is('moved',(select firm=pg_temp.f('한소프트') from gm.pw_patents where ind='it' and tier=2) and exists(select 1 from gm.pw_branches where firm=pg_temp.f('한소프트') and area='campus') and not exists(select 1 from gm.pw_branches where firm=(select f from z))); select pg_temp.sound();
select pg_temp.ok('reborn ceo',pg_temp.d('한사장','reborn','{}')); select pg_temp.is('worth0',gm.worth(pg_temp.id('한사장'))=0); select pg_temp.pass(30) from generate_series(1,5); select pg_temp.sound(); select pg_temp.is('orphan',(select owner is null from gm.firms where name='한소프트'));
\echo 'ALL OK'
