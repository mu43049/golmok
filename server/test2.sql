\set ON_ERROR_STOP 1
create temp table u(n text,t text); grant all on u to public;
create or replace function pg_temp.d(n_ text,f text,p jsonb) returns jsonb language sql as $$ select public.gm_do((select t from u where n=n_),f,p) $$;
create or replace function pg_temp.v(n_ text,vw text,a text default '') returns jsonb language sql as $$ select public.gm_sync((select t from u where n=n_),'-',true,vw,a)->'data' $$;
create or replace function pg_temp.ok(l text,r jsonb,want boolean default true) returns void language plpgsql as $$ begin if (r->>'ok')::boolean is distinct from want then raise exception '% : %',l,r; end if; raise notice 'ok % %',l,r->>'msg'; end $$;
insert into u select n,public.gm_join(n,'pass123')->>'token' from unnest('{한사장,민사원,박대표,최백수}'::text[]) n;
select pg_temp.ok('stat sum',pg_temp.d('한사장','setup','{"stats":{"dev":9},"passive":"sense","path":"founder","firm":"한소프트","ind":"it"}'),false);
select pg_temp.ok('no setup',pg_temp.d('한사장','bank','{"act":"borrow","amount":1000}'),false);
select pg_temp.ok('setup1',pg_temp.d('한사장','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"sense","path":"founder","firm":"한소프트","ind":"it"}'));
select pg_temp.ok('setup dup',pg_temp.d('박대표','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"network","path":"founder","firm":"한소프트","ind":"it"}'),false);
select pg_temp.ok('setup3',pg_temp.d('박대표','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"network","path":"founder","firm":"박컴","ind":"it"}'));
select pg_temp.ok('setup2',pg_temp.d('민사원','setup','{"stats":{"dev":9,"sales":3,"craft":0,"num":4,"talk":3,"body":1},"passive":"worker","path":"employee"}'));
select pg_temp.ok('setup4',pg_temp.d('최백수','setup','{"stats":{"dev":1,"sales":3,"craft":6,"num":4,"talk":3,"body":3},"passive":"heart","path":"employee"}'));
do $$ begin if (select cash from gm.players where name='한사장')<>8200000 then raise exception 'grant'; end if; end $$;
-- 모든 화면을 연다
select vw,left(pg_temp.v('한사장',vw,case vw when 'offer' then '1' when 'profile' then '민사원' when 'rank' then 'worth' when 'futures' then 'saebyeok' else '' end)::text,60) from unnest('{setup,home,life,jobs,offer,company,bids,futures,estate,meeting,messenger,bank,news,ipo,rank,profile}'::text[]) vw;
-- 매출: 1시간 뒤 금고
update gm.firms set acc_at=now()-interval '1 hour' where name='한소프트'; select pg_temp.v('한사장','company')->'firm';
do $$ begin if (select vault from gm.firms where name='한소프트')<400000 then raise exception 'no revenue'; end if; if exists(select 1 from gm.errs) then raise exception 'errs %',(select string_agg(fn||msg,' | ') from gm.errs); end if; end $$;
-- 고용 협상: 유저 사이
select pg_temp.ok('offer',pg_temp.d('한사장','offer','{"to":"민사원","terms":{"wage":1800000,"bonus":10,"stock":20,"title":1,"months":3,"fee":500000}}'));
select pg_temp.ok('founder cant',pg_temp.d('한사장','offer','{"to":"박대표","terms":{}}'),false);
select pg_temp.ok('wrong turn',pg_temp.d('한사장','offer_act','{"id":1,"act":"accept"}'),false);
select pg_temp.ok('others',pg_temp.d('최백수','offer_act','{"id":1,"act":"accept"}'),false);
select pg_temp.ok('counter',pg_temp.d('민사원','offer_act','{"id":1,"act":"counter","msg":"팀장 시켜 주세요","terms":{"wage":2100000,"bonus":10,"stock":20,"title":4,"months":3,"fee":500000}}'));
select pg_temp.v('한사장','offer','1'); select pg_temp.ok('accept',pg_temp.d('한사장','offer_act','{"id":1,"act":"accept"}'));
do $$ declare j gm.jobs; begin select * into j from gm.jobs where pid=(select id from gm.players where name='민사원'); if j.wage<>2100000 or j.title<>4 then raise exception 'terms'; end if; end $$;
select pg_temp.ok('apps',pg_temp.d('한사장','firm','{"act":"apps"}')); select pg_temp.ok('hire npc',pg_temp.d('한사장','firm','{"act":"hire","n":0}')); select pg_temp.ok('desk full',pg_temp.d('한사장','firm','{"act":"hire","n":0}'),false);
select pg_temp.ok('inject',pg_temp.d('한사장','firm','{"act":"inject","amount":7000000}')); select pg_temp.ok('office',pg_temp.d('한사장','firm','{"act":"office","n":2}')); select pg_temp.ok('equip',pg_temp.d('한사장','firm','{"act":"equip"}'));
-- 스카우트 → 이직과 위약금
select pg_temp.ok('scout',pg_temp.d('박대표','offer','{"to":"민사원","terms":{"wage":2500000}}'));
do $$ begin if not exists(select 1 from gm.notes where kind='scout') then raise exception 'no scout alert'; end if; end $$;
-- NPC 회사 협상
select pg_temp.ok('apply npc',pg_temp.d('최백수','offer','{"cid":"saebyeok"}'));
select pg_temp.ok('npc counter',pg_temp.d('최백수','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','counter','terms','{"wage":2600000,"bonus":30,"title":1,"months":12}'::jsonb)));
select pg_temp.v('최백수','offer',(select max(id)::text from gm.offers)); select pg_temp.ok('npc accept',pg_temp.d('최백수','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','accept')));
-- 월급날
create temp table bf as select cash from gm.players where name='민사원';
update gm.firms set acc_at=now()-interval '3 hours',month=month-1 where name='한소프트'; update gm.jobs set month=month-1,acc_at=now()-interval '3 hours' where true; update gm.players set rent_day=rent_day-1 where not npc;
select pg_temp.v('한사장','home')->'firm'->'good_months'; select pg_temp.v('최백수','home')->'job';
do $$ begin if exists(select 1 from gm.errs) then raise exception 'errs %',(select string_agg(fn||' '||msg,' | ') from gm.errs); end if;
 if (select cash from gm.players where name='민사원')-(select cash from bf)<1500000 then raise exception 'wage % ',(select cash from gm.players where name='민사원'); end if;
 if (select qty from gm.stakes s join gm.players p on p.id=s.pid where p.name='민사원')<>20 then raise exception 'stock'; end if; end $$;
-- 생활, 은행, 메신저
select pg_temp.ok('act',pg_temp.d('민사원','act','{"id":"code","score":90}')); select pg_temp.ok('borrow',pg_temp.d('민사원','bank','{"act":"borrow","amount":1000000}')); select pg_temp.ok('over',pg_temp.d('민사원','bank','{"act":"borrow","amount":999999999}'),false);
select pg_temp.ok('save',pg_temp.d('민사원','bank','{"act":"save","amount":500000}')); select pg_temp.ok('repay',pg_temp.d('민사원','bank','{"act":"repay","amount":99999999}')); select pg_temp.ok('neg',pg_temp.d('민사원','bank','{"act":"save","amount":-5}'),false);
select pg_temp.ok('dm',pg_temp.d('민사원','dm','{"to":"최백수","amount":10000,"body":"밥값"}')); select pg_temp.v('최백수','messenger','민사원'); select pg_temp.v('최백수','messenger');
-- 선물
select pg_temp.ok('fut',pg_temp.d('민사원','fut','{"cid":"saebyeok","side":"long","lev":10,"margin":100000}')); select pg_temp.v('민사원','futures','saebyeok');
update gm.futs set entry=entry*2 where true; update gm.meta set last_econ=now()-interval '2 seconds' where true; select pg_temp.v('민사원','futures','saebyeok');
do $$ begin if exists(select 1 from gm.futs) then raise exception 'not liquidated'; end if; end $$;
-- 입찰
insert into gm.projects(ind,client,title,budget,need,closes) values('it','한강전자','앱 개편',5000000,6,now()+interval '1 minute');
select pg_temp.ok('bid',pg_temp.d('한사장','bid',jsonb_build_object('id',(select max(id) from gm.projects),'price',4500000))); select pg_temp.ok('bid2',pg_temp.d('박대표','bid',jsonb_build_object('id',(select max(id) from gm.projects),'price',4300000))); select pg_temp.ok('bid high',pg_temp.d('한사장','bid',jsonb_build_object('id',(select max(id) from gm.projects),'price',4400000)),false);
select pg_temp.v('한사장','bids'); update gm.projects set closes=now()-interval '1 second' where state='open'; select gm.projects_tick(); do $$ begin if not exists(select 1 from gm.projects where state='work') then raise exception 'bid'; end if; end $$;
update gm.projects set done_at=now() where state='work'; select gm.projects_tick();
-- 경매
update gm.players set cash=cash+100000000 where name in('한사장','박대표');
insert into gm.auctions(kind,bld,title,value,start,lim,closes) values('court',8,'구도심 꼬마빌딩',75000000,50000000,1,now()+interval '1 minute');
select pg_temp.ok('auc1',pg_temp.d('한사장','estate',jsonb_build_object('act','bid','id',(select max(id) from gm.auctions),'amount',50000000))); select pg_temp.ok('auc2',pg_temp.d('박대표','estate',jsonb_build_object('act','bid','id',(select max(id) from gm.auctions),'amount',52000000)));
select pg_temp.v('한사장','estate'); update gm.auctions set closes=now()-interval '1 second' where bld=8; select gm.estate_tick(1);
do $$ begin if (select owner from gm.buildings where id=8) is distinct from (select id from gm.players where name='박대표') then raise exception 'auction'; end if; end $$;
select pg_temp.ok('rent in',pg_temp.d('민사원','estate','{"act":"rent_in","id":8}')); select pg_temp.ok('pct',pg_temp.d('박대표','estate','{"act":"pct","id":8,"pct":120}')); update gm.buildings set month=0 where id=8; update gm.players set rent_day=1 where name='민사원'; select gm.estate_tick(1); select pg_temp.v('민사원','home')->'home';
do $$ begin if not exists(select 1 from gm.ledger where reason='월세 수입') then raise exception 'rent flow'; end if; end $$;
insert into gm.auctions(kind,title,data,value,start,lim,closes) values('storage','창고','{"items":[{"n":"기타","v":100000},{"n":"시계","v":900000}],"peek":{}}',1000000,100000,1,now()+interval '1 minute');
select pg_temp.ok('peek',pg_temp.d('한사장','estate',jsonb_build_object('act','peek','id',(select max(id) from gm.auctions)))); select pg_temp.v('한사장','estate')->'auctions';
-- 소문
select pg_temp.ok('rumor',pg_temp.d('최백수','rumor','{"cid":"gimbap","good":true,"body":"신메뉴 대박이래"}')); select pg_temp.ok('rumor vote',pg_temp.d('한사장','rumor',jsonb_build_object('act','vote','id',(select max(id) from gm.rumors),'believe',true))); select pg_temp.v('한사장','news')->'rumors'; update gm.rumors set ends=now() where true; insert into gm.earnings(cid,good,hint,at) values('gimbap',true,true,now()); select gm.talk_tick();
-- 상장
select pg_temp.ok('ipo early',pg_temp.d('한사장','ipo','{}'),false); update gm.firms set good_months=3,vault=20000000 where name='한소프트'; select pg_temp.d('한사장','firm','{"act":"apps"}'); select pg_temp.d('한사장','firm','{"act":"hire","n":0}'),pg_temp.d('한사장','firm','{"act":"hire","n":0}');
select pg_temp.ok('ipo',pg_temp.d('한사장','ipo','{}')); select pg_temp.v('박대표','ipo'); select pg_temp.ok('sub',pg_temp.d('박대표','ipo',jsonb_build_object('act','sub','id',(select max(id) from gm.ipos),'qty',3000)));
update gm.ipos set closes=now() where true; select gm.ipo_tick(); select id,name,total,last_price,(select sum(qty) from gm.holdings where cid=companies.id) held from gm.companies where sector='user';
do $$ declare c gm.companies; begin select * into c from gm.companies where sector='user'; if (select sum(qty) from gm.holdings where cid=c.id)<>c.total then raise exception 'shares'; end if; end $$;
select gm.step_one((select id from gm.companies where sector='user'),1) from generate_series(1,50);
select pg_temp.ok('div',pg_temp.d('한사장','firm','{"act":"dividend","amount":1000000}'));
-- 경영권: 박대표가 지분을 모아 대표를 갈아치운다
update gm.holdings set qty=qty-8000 where cid=(select id from gm.companies where sector='user') and pid=(select id from gm.players where name='한사장'); update gm.holdings set qty=qty+8000 where cid=(select id from gm.companies where sector='user') and pid=(select id from gm.players where name='박대표');
select pg_temp.ok('propose',public.gm_propose((select t from u where n='박대표'),(select id from gm.companies where sector='user'))); select pg_temp.ok('pledge',pg_temp.d('박대표','vote',jsonb_build_object('act','pledge','cid',(select id from gm.companies where sector='user'),'body','배당 두 배 약속'))); select pg_temp.v('한사장','meeting',(select id from gm.companies where sector='user'));
update gm.votes set closes_at=now() where true; select pg_temp.v('박대표','company')->'my_firms'; select pg_temp.v('한사장','company')->'none';
do $$ begin if (select owner from gm.firms where name='한소프트') is distinct from (select id from gm.players where name='박대표') then raise exception 'takeover'; end if; if exists(select 1 from gm.errs) then raise exception 'errs %',(select string_agg(fn||' '||msg,' | ') from gm.errs); end if; end $$;
select pg_temp.ok('close',pg_temp.d('박대표','firm','{"act":"switch","id":2}')); select pg_temp.ok('close2',pg_temp.d('박대표','firm','{"act":"close"}')); select pg_temp.ok('quit',pg_temp.d('최백수','quit','{}')); update gm.players set cash=0 where name='민사원' or name='최백수' or name='박대표'; select pg_temp.ok('found',pg_temp.d('최백수','found','{"firm":"최공방","ind":"interior"}'),false);
select vw,left(pg_temp.v(w,vw,case vw when 'offer' then '1' when 'profile' then '박대표' when 'rank' then k else '' end)::text,40) from unnest('{한사장,민사원,박대표,최백수}'::text[]) w,unnest('{setup,home,life,jobs,offer,company,bids,futures,estate,meeting,messenger,bank,news,ipo,rank,profile}'::text[]) vw,unnest('{worth,firm,wage,rev,hire,estate,stock,div,day}'::text[]) k where vw='rank' or k='worth';
-- 초마다 월급, 환생
select public.gm_join('새사원','pass123')->>'token' tk \gset
select pg_temp.ok('emp setup',public.gm_do(:'tk','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"sense","path":"employee"}'));
do $$ begin if (select cash from gm.players where name='새사원')<>1000000 then raise exception 'seed'; end if; end $$;
select pg_temp.ok('apply',public.gm_do(:'tk','offer','{"cid":"saebyeok"}')); select pg_temp.ok('sign',public.gm_do(:'tk','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','accept')));
update gm.jobs set acc_at=now()-interval '100 seconds' where pid=(select id from gm.players where name='새사원'); select public.gm_sync(:'tk','-',true,'home',''); update gm.jobs set acc_at=now()-interval '100 seconds' where pid=(select id from gm.players where name='새사원'); select public.gm_sync(:'tk','-',true,'home','');
do $$ declare c bigint; n int; a bigint; begin select cash,(select count(*) from gm.ledger where pid=p.id and reason='월급'),(select sum(amount) from gm.ledger where pid=p.id) into c,n,a from gm.players p where name='새사원'; if c<1015000 or n<>1 or a<>c then raise exception 'stream % % %',c,n,a; end if; raise notice 'ok stream %',c; end $$;
select pg_temp.ok('reborn',public.gm_do(:'tk','reborn')); select pg_temp.ok('reborn cd',public.gm_do(:'tk','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"sense","path":"founder","firm":"두번째","ind":"it"}')); select pg_temp.ok('reborn again',public.gm_do(:'tk','reborn'),false); select pg_temp.ok('send block',public.gm_do(:'tk','dm','{"to":"최백수","amount":1000}'),false);
do $$ begin if (select cash from gm.players where name='새사원')<>8200000 or exists(select 1 from gm.errs) then raise exception 'reborn state'; end if; end $$;
