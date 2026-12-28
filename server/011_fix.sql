-- 소수 자릿수가 끝없이 늘어나 서버가 느려지는 것을 막는다: 정해지지 않은 numeric 열을 모두 소수 8자리로
do $$ declare c record; begin
  for c in select a.attrelid::regclass t,a.attname n from pg_attribute a join pg_class k on k.oid=a.attrelid join pg_namespace s on s.oid=k.relnamespace where s.nspname='gm' and k.relkind='r' and a.atttypid='numeric'::regtype and a.atttypmod=-1 and a.attnum>0 and not a.attisdropped loop
    execute format('alter table %s alter column %I type numeric(24,8)',c.t,c.n);
  end loop; end $$;

-- 무상증자로 주식이 두 배가 되면 담보로 맡긴 주식과 빌려준 주식도 같이 두 배로
create or replace function gm.pw_split(f bigint,c text) returns void language sql set search_path='' as $$
  update gm.pw_options set qty=qty*2,strike=greatest(1,strike/2) where firm=f and state='on'; update gm.pw_oaths set base=base*2 where cid=c and kind='hold' and state='due';
  update gm.ploans set cqty=cqty*2 where cid=c and state in('live','late'); update gm.slends set qty=qty*2 where cid=c $$;
revoke all on all functions in schema gm from public;
-- 짧은 조회가 많아서 jit이 오히려 느리게 한다
alter function public.gm_sync(text,text,boolean,text,text) set jit=off; alter function public.gm_do(text,text,jsonb) set jit=off; alter function public.gm_state(text,text,boolean) set jit=off;
