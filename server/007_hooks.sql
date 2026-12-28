-- 지분전쟁 4부: 뒤에 붙는 기능들이 서로 건드리지 않고 끼어들 자리
create table gm.hooks(kind text not null check(kind in('act','view','tick','worth','firm','firm_month','firm_close','reborn','events')), name text not null, fn text not null, ord int not null default 0, primary key(kind,name));
alter table gm.hooks enable row level security;

create function gm.hook_act(me bigint,f text,p jsonb) returns jsonb language plpgsql set search_path='' as $$ -- fn(me bigint,p jsonb) returns jsonb
declare n text; r jsonb; begin select fn into n from gm.hooks where kind='act' and name=f; if n is null then return gm.fail('알 수 없는 요청이에요.'); end if; execute format('select gm.%I($1,$2)',n) into r using me,p; return r; end $$;
create function gm.hook_view(me bigint,v text,a text) returns jsonb language plpgsql set search_path='' as $$ -- fn(me bigint,arg text) returns jsonb
declare n text; r jsonb; begin select fn into n from gm.hooks where kind='view' and name=v; execute format('select gm.%I($1,$2)',n) into r using me,a; return coalesce(r,'{}'); end $$;
create function gm.hook_tick(dt numeric) returns void language plpgsql set search_path='' as $$ -- fn(dt numeric) returns void. 하나가 틀려도 나머지는 돈다
declare h record; begin for h in select fn from gm.hooks where kind='tick' order by ord,name loop begin execute format('select gm.%I($1)',h.fn) using dt; exception when others then insert into gm.errs(fn,msg) values(h.fn,sqlerrm); end; end loop; end $$;
create function gm.hook_worth(p bigint) returns bigint language plpgsql stable set search_path='' as $$ -- fn(p bigint) returns bigint
declare h record; s bigint:=0; v bigint; begin for h in select fn from gm.hooks where kind='worth' loop execute format('select gm.%I($1)',h.fn) into v using p; s:=s+coalesce(v,0); end loop; return s; end $$;
create function gm.hook_firm(f bigint,out mul numeric,out rev numeric,out cost numeric) language plpgsql stable set search_path='' as $$ -- fn(f bigint) returns numeric[] {매출 배수, 초당 더할 매출, 초당 더할 비용}
declare h record; a numeric[]; begin mul:=1; rev:=0; cost:=0; for h in select fn from gm.hooks where kind='firm' loop execute format('select gm.%I($1)',h.fn) into a using f; if a is not null then mul:=mul*a[1]; rev:=rev+a[2]; cost:=cost+a[3]; end if; end loop; end $$;
create function gm.hook_run(k text,i bigint) returns void language plpgsql set search_path='' as $$ -- firm_month, firm_close, reborn: fn(id bigint) returns void
declare h record; begin for h in select fn from gm.hooks where kind=k order by ord,name loop execute format('select gm.%I($1)',h.fn) using i; end loop; end $$;
create function gm.hook_events(me bigint) returns jsonb language plpgsql stable set search_path='' as $$ -- fn(me bigint) returns jsonb 배열 [{kind,title,left,link}]
declare h record; r jsonb:='[]'; a jsonb; begin for h in select fn from gm.hooks where kind='events' order by ord,name loop execute format('select gm.%I($1)',h.fn) into a using me; r:=r||coalesce(a,'[]'); end loop; return r; end $$;

create or replace function pg_temp.patch(f text,a text,b text) returns void language plpgsql as $$
declare s text; begin select pg_get_functiondef(f::regprocedure) into s; if position(a in s)=0 then raise exception 'patch % : %',f,a; end if; execute replace(s,a,b); end $$;
select pg_temp.patch('public.gm_do(text,text,jsonb)','else gm.fail(''알 수 없는 요청이에요.'') end;','else gm.hook_act(me,p_fn,p) end;');
select pg_temp.patch('gm.view(bigint,text,text)','begin
  select * into x','begin
  if exists(select 1 from gm.hooks where kind=''view'' and name=vw) then return gm.hook_view(me,vw,arg); end if;
  select * into x');
select pg_temp.patch('gm.view(bigint,text,text)','return r||jsonb_build_object(''events'',(','return r||jsonb_build_object(''more'',gm.hook_events(me),''events'',(');
select pg_temp.patch('gm.econ()','perform gm.ipo_tick();','perform gm.ipo_tick(); perform gm.hook_tick(dt);');
select pg_temp.patch('gm.worth(bigint)','select (x.cash+','select (gm.hook_worth(x.id)+x.cash+');
select pg_temp.patch('gm.firm_rate(bigint)','bn numeric; pj numeric;','bn numeric; pj numeric; hk record;');
select pg_temp.patch('gm.firm_rate(bigint)','cost:=rent+wages;','select * into hk from gm.hook_firm(f); rev:=rev*hk.mul+hk.rev; cost:=rent+wages+hk.cost;');

select pg_temp.patch('gm.firm_tick(bigint)','for j in select * from gm.jobs where firm=f and month<>md loop','perform gm.hook_run(''firm_month'',f); for j in select * from gm.jobs where firm=f and month<>md loop');
select pg_temp.patch('gm.do_firm(bigint,jsonb)','left_:=f.vault+f.deposit;','perform gm.hook_run(''firm_close'',f.id); select * into f from gm.firms where id=f.id; left_:=f.vault+f.deposit;');
select pg_temp.patch('gm.do_reborn(bigint)','-- 직장과 협상','perform gm.hook_run(''reborn'',me);
  -- 직장과 협상');
revoke all on all functions in schema gm from public;
