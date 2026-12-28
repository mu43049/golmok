\set ON_ERROR_STOP 1
create temp table u(n text,t text); insert into u select n,public.gm_join(n,'pass123')->>'token' from unnest('{사장,직원,동료}'::text[]) n;
create function pg_temp.d(n_ text,f text,p jsonb) returns jsonb language sql as $$ select public.gm_do((select t from u where n=n_),f,p) $$;
create function pg_temp.v(n_ text,vw text) returns jsonb language sql as $$ select public.gm_sync((select t from u where n=n_),'-',true,vw,'')->'data' $$;
create function pg_temp.ok(l text,r jsonb,want boolean default true) returns void language plpgsql as $$ begin if (r->>'ok')::boolean is distinct from want then raise exception '% : %',l,r; end if; raise notice 'ok % %',l,r->>'msg'; end $$;
select pg_temp.d('사장','setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"sense","path":"founder","firm":"일터","ind":"it"}');
select pg_temp.d(n,'setup','{"stats":{"dev":8,"sales":4,"craft":0,"num":4,"talk":3,"body":1},"passive":"sense","path":"employee"}') from unnest('{직원,동료}'::text[]) n;
select pg_temp.d('직원','offer','{"cid":"saebyeok"}'); select pg_temp.d('직원','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','accept'));
select jsonb_pretty(pg_temp.v('직원','work'));
create function pg_temp.work(n_ text,s int) returns jsonb language plpgsql as $$ declare i int; begin update gm.jobs set task_at=now()-interval '20 minutes' where true; i:=(pg_temp.v(n_,'work')->'tasks'->0->>'id')::int; perform pg_temp.ok('start',pg_temp.d(n_,'work',jsonb_build_object('act','start','id',i))); perform pg_temp.ok('fast',pg_temp.d(n_,'work',jsonb_build_object('act','done','id',i,'score',s)),false); update gm.jobs set t_at=now()-interval '9 seconds' where true; return pg_temp.d(n_,'work',jsonb_build_object('act','done','id',i,'score',s)); end $$;
select pg_temp.ok('done',pg_temp.work('직원',100)) from generate_series(1,7);
do $$ begin if (select title from gm.jobs where pid=(select id from gm.players where name='직원'))<>2 then raise exception 'no promo'; end if; end $$;
select pg_temp.ok('ghost',pg_temp.d('직원','work','{"act":"done","id":5,"score":100}'),false);
select pg_temp.ok('slack',pg_temp.d('직원','work','{"act":"slack","k":"nap"}')); select pg_temp.ok('slack2',pg_temp.d('직원','work','{"act":"slack","k":"nap"}'),false); select pg_temp.ok('end early',pg_temp.d('직원','work','{"act":"slack_end"}'),false);
update gm.jobs set slack_at=now()-interval '25 seconds' where true; select pg_temp.d('직원','work','{"act":"slack_end"}');
-- 유저 회사
select pg_temp.ok('hire',pg_temp.d('사장','offer','{"to":"동료","terms":{"wage":1800000,"bonus":20}}')); select pg_temp.ok('sign',pg_temp.d('동료','offer_act',jsonb_build_object('id',(select max(id) from gm.offers),'act','accept')));
select pg_temp.ok('done',pg_temp.work('동료',100)) from generate_series(1,7);
select pg_temp.ok('sl',pg_temp.d('동료','work','{"act":"slack","k":"game"}')); select pg_temp.v('사장','company')->'staff';
select pg_temp.ok('stranger',pg_temp.d('직원','work',jsonb_build_object('act','catch','id',(select max(id) from gm.jobs))),false); select pg_temp.ok('catch',pg_temp.d('사장','work',jsonb_build_object('act','catch','id',(select max(id) from gm.jobs)))); select pg_temp.ok('caught',pg_temp.d('동료','work','{"act":"slack_end"}'),false);
select pg_temp.ok('w',pg_temp.work('동료',100)) from generate_series(1,2); select pg_temp.ok('promote',pg_temp.d('사장','work',jsonb_build_object('act','promote','id',(select max(id) from gm.jobs)))); select pg_temp.ok('promote2',pg_temp.d('사장','work',jsonb_build_object('act','promote','id',(select max(id) from gm.jobs))),false);
-- 이달의 사원
update gm.work_pts set month=month-1,pts=500 where true; update gm.jobs set month=month-1 where true; update gm.firms set month=month-1 where true; select pg_temp.v('직원','home')->'more',pg_temp.v('사장','home')->'more';
select body from gm.notes where kind='work'; select fn,msg from gm.errs; do $$ begin if (select count(*) from gm.ledger where reason='이달의 사원 상금')<>2 then raise exception 'prize'; end if; if exists(select 1 from gm.errs) then raise exception 'errs'; end if; end $$;
select pg_temp.ok('reborn',pg_temp.d('동료','reborn','{}')); select pg_temp.v('직원','work');
