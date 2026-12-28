-- 지분전쟁 5부: 회사원의 일. 업무 처리, 승진 점수, 이달의 사원, 딴짓과 잡기
alter table gm.jobs add column tasks jsonb not null default '[]', add column task_at timestamptz not null default now()-interval '6 minutes', add column t_id int, add column t_at timestamptz,
  add column pts int not null default 0, add column done int not null default 0, add column slack_at timestamptz, add column slack_k text, add column slack_n int not null default 0;
create table gm.work_pts(month bigint not null, co text not null, pid bigint not null references gm.players on delete cascade, pts int not null default 0, at timestamptz not null default now(), primary key(month,co,pid));
create index on gm.work_pts(pid); alter table gm.work_pts enable row level security;

create function gm.co_key(j gm.jobs) returns text language sql immutable set search_path='' as $$ select coalesce('f'||j.firm,j.cid) $$;
create function gm.job_ind(j gm.jobs) returns text language sql stable set search_path='' as $$ select coalesce((select ind from gm.firms where id=j.firm),(select gm.co_ind(c) from gm.companies c where id=j.cid)) $$;
create function gm.pts_need(t int) returns int language sql immutable set search_path='' as $$ select case t when 1 then 60 when 2 then 150 when 3 then 300 when 4 then 500 end $$; -- 임원(5)은 더 오를 곳이 없다

-- 할 일은 3분에 하나씩, 다섯 개까지 쌓인다. 급한 일은 2.5배를 주지만 5분 안에 해야 한다
create function gm.work_fill(jid bigint) returns void language plpgsql set search_path='' as $$
declare j gm.jobs; n int; q jsonb; s text; t text; big boolean; i int; at_ timestamptz; pool text[]; g text; hw text;
begin
  select * into j from gm.jobs where id=jid;
  select coalesce(jsonb_agg(e),'[]') into q from jsonb_array_elements(j.tasks) e where (e->>'exp') is null or (e->>'exp')::timestamptz>now();
  n:=floor(extract(epoch from now()-j.task_at)/180)::int;
  if n<=0 then if jsonb_array_length(q)<>jsonb_array_length(j.tasks) then update gm.jobs set tasks=q where id=jid; end if; return; end if;
  select s1 into s from gm.inds where id=gm.job_ind(j);
  for i in greatest(1,n-4)..n loop
    exit when jsonb_array_length(q)>=5;
    if random()<0.3 then t:=(array['dev','sales','craft','num','talk','body'])[1+floor(random()*6)::int]; else t:=coalesce(s,'num'); end if;
    pool:=case t when 'dev' then array['로그인 오류 잡기','새벽 배포 준비','꼬인 코드 풀기','고객 버그 재현하기'] when 'sales' then array['거래처 돌기','견적서 들이밀기','떠난 단골 잡아 오기','신제품 설명회'] when 'craft' then array['멈춘 기계 고치기','도면대로 조립하기','불량품 골라내기','급한 수리 요청'] when 'num' then array['장부 숫자 맞추기','세금 계산서 정리','예산표 다시 짜기','영수증 산 치우기'] when 'talk' then array['화난 고객 달래기','발표 자료 외우기','전화 응대 몰아서 하기','회의 진행하기'] else array['창고 재고 옮기기','택배 상자 나르기','행사장 짐 나르기','사무실 이사 돕기'] end;
    g:=case t when 'dev' then 'code' when 'craft' then 'license' when 'talk' then 'speech' when 'sales' then 'network' else 'code' end;
    hw:=case t when 'num' then '빨리 더하기' when 'body' then '박자 맞추기' when 'dev' then (array['짝 맞추기','빨리 더하기'])[1+floor(random()*2)::int] when 'craft' then (array['짝 맞추기','박자 맞추기'])[1+floor(random()*2)::int] else (array['순서 외우기','순서 외우기','빨리 더하기'])[1+floor(random()*3)::int] end;
    big:=random()<0.18; at_:=now()+interval '5 minutes';
    q:=q||jsonb_build_array(jsonb_build_object('id',j.done*10+floor(random()*1000000)::int,'t',pool[1+floor(random()*4)::int],'s',t,'g',g,'how',hw,'big',big)||case when big then jsonb_build_object('exp',at_) else '{}' end);
  end loop;
  update gm.jobs set tasks=q,task_at=task_at+n*interval '180 seconds' where id=jid;
end $$;

-- 회사 안 경쟁자. 유저가 적어도 싸울 상대가 있게 NPC 동료의 점수는 달이 가면서 오른다
create function gm.work_rivals(co_ text,md bigint,fr numeric) returns table(name text,pts int) language plpgsql stable set search_path='' as $$
#variable_conflict use_column
begin
  if co_ like 'f%' and co_ ~ '^f[0-9]+$' then
    return query select j.npc,floor((35+(('x'||substr(md5(j.id::text||md),1,4))::bit(16)::int%90))*fr)::int from gm.jobs j where j.firm=substr(co_,2)::bigint and j.pid is null order by j.id limit 5;
  else
    return query select (array['김','이','박','최','정','강','조','윤','장','임'])[1+('x'||substr(md5(co_||k),1,4))::bit(16)::int%10]||(array['대리','주임','선배','동기','과장','인턴'])[1+('x'||substr(md5(co_||k),5,4))::bit(16)::int%6],floor((40+k*22+(('x'||substr(md5(co_||k||md),9,4))::bit(16)::int%70))*fr)::int from generate_series(1,3) k;
  end if;
end $$;

create function gm.work_add(j gm.jobs,n int) returns void language sql set search_path='' as $$
  insert into gm.work_pts(month,co,pid,pts) values(gm.day(),gm.co_key(j),j.pid,greatest(0,n)) on conflict(month,co,pid) do update set pts=greatest(0,gm.work_pts.pts+n),at=case when n>0 then now() else gm.work_pts.at end $$;

-- 달이 바뀔 때: 지난달 1등이면 상금
create function gm.work_month(j gm.jobs) returns void language plpgsql set search_path='' as $$
declare k text:=gm.co_key(j); me int; w bigint; npc_ int; c bigint; cn text;
begin
  update gm.jobs set slack_n=0 where id=j.id;
  select pts into me from gm.work_pts where month=j.month and co=k and pid=j.pid; if coalesce(me,0)<=0 then return; end if;
  select pid into w from gm.work_pts where month=j.month and co=k order by pts desc,at limit 1; select max(pts) into npc_ from gm.work_rivals(k,j.month,1);
  cn:=coalesce((select name from gm.firms where id=j.firm),(select name from gm.companies where id=j.cid));
  if w=j.pid and me>=coalesce(npc_,0) then c:=j.wage/5; perform gm.pay(j.pid,c,'이달의 사원 상금'); perform gm.note(j.pid,'work','이달의 사원이 됐어요! 상금 '||gm.won2(c)||'이 들어왔어요.','work'); perform gm.news(cn||' 이달의 사원에 '||gm.pname(j.pid)||'.');
  else perform gm.note(j.pid,'work','지난달 사내 점수는 '||me||'점이었어요. 이달의 사원은 '||case when w<>j.pid and (select pts from gm.work_pts where month=j.month and co=k and pid=w)>=coalesce(npc_,0) then gm.pname(w) else (select name from gm.work_rivals(k,j.month,1) order by pts desc limit 1) end||'.','work'); end if;
  delete from gm.work_pts where month<gm.day()-6;
end $$;

create function gm.promote(jid bigint) returns text language plpgsql set search_path='' as $$
declare j gm.jobs; begin update gm.jobs set title=title+1,wage=round(wage*1.12/10000)*10000,pts=0 where id=jid and title<5 returning * into j; if j.id is null then return ''; end if;
  perform gm.note(j.pid,'work',gm.title_n(j.title)||'(으)로 승진했어요! 기본급이 월 '||gm.won2(j.wage)||'이 됐어요.','work'); perform gm.news(gm.pname(j.pid)||', '||coalesce((select name from gm.firms where id=j.firm),(select name from gm.companies where id=j.cid))||' '||gm.title_n(j.title)||' 승진.'); return gm.title_n(j.title)||'(으)로 승진했어요!'; end $$;

create function gm.do_work(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; j gm.jobs; t jsonb; s numeric:=greatest(0,least(100,coalesce((p->>'score')::numeric,0))); m numeric; b bigint; q int; r text:=''; ow bigint; k text; v numeric; g numeric; x gm.players; pr numeric; o gm.jobs;
begin
  if a in('catch','promote') then -- 사장(이나 같은 회사 동료)이 하는 일
    select * into o from gm.jobs where id=(p->>'id')::bigint; if o.id is null or o.pid is null then return gm.fail('없는 직원이에요.'); end if; select owner into ow from gm.firms where id=o.firm;
    if a='promote' then
      if ow is distinct from me then return gm.fail('우리 직원이 아니에요.'); end if; if o.title>=5 or o.pts<gm.pts_need(o.title) then return gm.fail('아직 승진 점수가 모자라요.'); end if; perform gm.promote(o.id); return gm.ok(gm.pname(o.pid)||'을(를) 승진시켰어요.');
    end if;
    select * into j from gm.jobs where pid=me; if ow is distinct from me and (j.id is null or gm.co_key(j)<>gm.co_key(o) or o.pid=me) then return gm.fail('같은 회사 사람이 아니에요.'); end if;
    if o.slack_at is null or o.slack_k is null or o.slack_k='caught' or o.slack_at<now()-interval '20 seconds' then return gm.fail('늦었어요. 일하는 척하고 있어요.'); end if;
    update gm.jobs set slack_k='caught' where id=o.id; b:=least(greatest(0,gm.free_cash(o.pid)),trunc(gm.job_pay(o)*300)::bigint);
    if b>0 then perform gm.pay(o.pid,-b,'딴짓 벌금'); if o.firm is not null then update gm.firms set vault=vault+b where id=o.firm; end if; end if;
    update gm.jobs set pts=greatest(0,pts-10) where id=o.id; perform gm.work_add(o,-10);
    perform gm.note(o.pid,'work',gm.pname(me)||case when ow=me then '이(가) 딴짓을 잡았어요!' else '이(가) 딴짓을 일러바쳤어요!' end||' 월급 '||gm.won2(b)||' 깎임.','work');
    if ow is distinct from me then update gm.jobs set pts=pts+5 where id=j.id; perform gm.work_add(j,5); return gm.ok('일러바쳤어요! 승진 점수 +5'); end if;
    return gm.ok('잡았다! 벌금 '||gm.won2(b)||'이 금고로 들어왔어요.');
  end if;
  select * into j from gm.jobs where pid=me; if not found then return gm.fail('다니는 회사가 없어요.'); end if;
  if a='start' then
    if not exists(select 1 from jsonb_array_elements(j.tasks) e where (e->>'id')::int=(p->>'id')::int) then return gm.fail('이미 사라진 일이에요.'); end if;
    if j.slack_at>now()-interval '20 seconds' and j.slack_k<>'caught' then return gm.fail('딴짓이 끝나야 일할 수 있어요.'); end if;
    update gm.jobs set t_id=(p->>'id')::int,t_at=now() where id=j.id; return gm.ok();
  elsif a='done' then
    select e into t from jsonb_array_elements(j.tasks) e where (e->>'id')::int=(p->>'id')::int; if t is null or j.t_id is distinct from (p->>'id')::int then return gm.fail('시간이 지나 사라진 일이에요.'); end if;
    if j.t_at>now()-interval '4 seconds' then return gm.fail('너무 빨라요. 다시 해 주세요.'); end if;
    m:=case when (t->>'big')::boolean then 2.5 else 1 end; b:=trunc(gm.job_pay(j)*150*(0.2+0.008*s)*m)::bigint; q:=greatest(1,round(s/10*case when m>1 then 2 else 1 end))::int;
    update gm.jobs set tasks=(select coalesce(jsonb_agg(e),'[]') from jsonb_array_elements(j.tasks) e where (e->>'id')::int<>j.t_id),t_id=null,pts=pts+q,done=done+1 where id=j.id returning * into j;
    perform gm.pay(me,b,'업무 보너스'); perform gm.work_add(j,q);
    if j.firm is not null then update gm.firms set vault=vault+trunc(b*1.5)::bigint,m_net=m_net+trunc(b*1.5) where id=j.firm; end if; -- 직원이 일하면 회사도 번다
    if j.title<5 and j.pts>=gm.pts_need(j.title) then
      if j.firm is null then r:=' '||gm.promote(j.id);
      elsif j.pts-q<gm.pts_need(j.title) then select owner into ow from gm.firms where id=j.firm; perform gm.note(ow,'work',gm.pname(me)||'의 승진 점수가 다 찼어요. 직원 화면에서 승진시킬 수 있어요.','company'); r:=' 승진 점수가 다 찼어요. 사장이 승인하면 승진해요.'; end if;
    end if;
    return gm.ok('보너스 '||gm.won2(b)||', 승진 점수 +'||q||r)||jsonb_build_object('bonus',b,'pts',q);
  elsif a='slack' then
    if j.slack_at>now()-interval '4 minutes' then return gm.fail('방금 딴짓했어요. 눈치가 보여요.'); end if; if coalesce(p->>'k','') not in('stock','game','nap','chat') then return gm.fail('무슨 딴짓을 할지 골라 주세요.'); end if;
    update gm.jobs set slack_at=now(),slack_k=p->>'k',slack_n=slack_n+1 where id=j.id; select owner into ow from gm.firms where id=j.firm;
    if ow is not null then perform gm.note(ow,'work',gm.pname(me)||'이(가) 딴짓 중이에요! 20초 안에 잡으세요.','company'); end if; return gm.ok('들키지 마세요. 20초만 버티면 돼요.');
  elsif a='slack_end' then
    if j.slack_k is null then return gm.fail('딴짓 중이 아니에요.'); end if; if j.slack_k='caught' then update gm.jobs set slack_k=null where id=j.id; return gm.fail('들켰어요...'); end if;
    if j.slack_at>now()-interval '19 seconds' then return gm.fail('아직 하는 중이에요.'); end if; k:=j.slack_k; update gm.jobs set slack_k=null where id=j.id; select owner into ow from gm.firms where id=j.firm;
    pr:=case when ow is not null and exists(select 1 from gm.players where id=ow and seen_at>now()-interval '60 seconds') then 0 else least(0.6,0.12+0.1*(j.slack_n-1)) end; -- 사장이 지켜보면 사장 몫, 아니면 부장이 돌아다닌다
    if random()<pr then b:=least(greatest(0,gm.free_cash(me)),trunc(gm.job_pay(j)*300)::bigint); if b>0 then perform gm.pay(me,-b,'딴짓 벌금'); end if; update gm.jobs set pts=greatest(0,pts-10) where id=j.id; perform gm.work_add(j,-10);
      return gm.fail('부장한테 걸렸어요! 월급 '||gm.won2(b)||' 깎이고 승진 점수 10점을 잃었어요.'); end if;
    k:=case k when 'stock' then 'num' when 'game' then 'dev' when 'nap' then 'body' else 'talk' end; select * into x from gm.players where id=me; v:=coalesce((x.stats->>k)::numeric,0); g:=round(1.0/(8+v),2);
    update gm.players set stats=stats||jsonb_build_object(k,v+g) where id=me; return gm.ok('안 들켰어요! '||gm.stat_n(k)||' 능력이 '||g||' 올랐어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.view_work(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
declare j gm.jobs; k text; fr numeric:=1-gm.month_left()/14400.0; x gm.players;
begin
  select * into j from gm.jobs where pid=me; select * into x from gm.players where id=me; if not found or j.id is null then return jsonb_build_object('none',true,'path',x.path); end if;
  perform gm.work_fill(j.id); select * into j from gm.jobs where id=j.id; k:=gm.co_key(j);
  return jsonb_build_object('company',coalesce((select name from gm.firms where id=j.firm),(select name from gm.companies where id=j.cid)),'cid',j.cid,'ind',gm.job_ind(j),'user_firm',j.firm is not null,'title',gm.title_n(j.title),'title_n',j.title,'next_title',case when j.title<5 then gm.title_n(j.title+1) end,
   'wage',j.wage,'bonus',j.bonus,'rate',round(gm.job_pay(j),2),'unit_pay',trunc(gm.job_pay(j)*150),'pts',j.pts,'need',gm.pts_need(j.title),'done',j.done,'month_left',gm.month_left(),'prize',j.wage/5,
   'tasks',(select coalesce(jsonb_agg((e-'exp')||jsonb_build_object('left',case when e ? 'exp' then gm.secs((e->>'exp')::timestamptz) else -1 end)),'[]') from jsonb_array_elements(j.tasks) e),
   'next_in',case when jsonb_array_length(j.tasks)<5 then gm.secs(j.task_at+interval '180 seconds') end,
   'slack',jsonb_build_object('k',j.slack_k,'left',case when j.slack_k is not null then gm.secs(j.slack_at+interval '20 seconds') end,'cool',coalesce(gm.secs(j.slack_at+interval '4 minutes'),0),'n',j.slack_n,'risk',round(100*least(0.6,0.12+0.1*j.slack_n)),'fine',trunc(gm.job_pay(j)*300)),
   'board',(select jsonb_agg(b order by (b->>'pts')::int desc) from (
     select jsonb_build_object('id',q.id,'name',p.name,'pts',coalesce(w.pts,0),'user',true,'me',q.pid=me,'title',gm.title_n(q.title),'online',p.seen_at>now()-interval '90 seconds','slack',q.pid<>me and q.slack_k is not null and q.slack_k<>'caught' and q.slack_at>now()-interval '20 seconds') b from gm.jobs q join gm.players p on p.id=q.pid left join gm.work_pts w on w.month=gm.day() and w.co=k and w.pid=q.pid where q.firm=j.firm or q.cid=j.cid
     union all select jsonb_build_object('name',r.name,'pts',r.pts,'user',false,'me',false) from gm.work_rivals(k,gm.day(),fr) r) z));
end $$;
create function gm.ev_work(me bigint) returns jsonb language sql stable set search_path='' as $$
  select coalesce((select jsonb_build_array(jsonb_build_object('kind','work','title','책상에 할 일이 '||n||'개 있어요. 하면 바로 보너스','left',-1,'link','work')) from (select least(5,jsonb_array_length(tasks)+floor(extract(epoch from now()-task_at)/180)::int) n from gm.jobs where pid=me) z where n>0),'[]') $$;
create function gm.rb_work(me bigint) returns void language sql set search_path='' as $$ delete from gm.work_pts where pid=me $$;
insert into gm.hooks(kind,name,fn) values('act','work','do_work'),('view','work','view_work'),('events','work','ev_work'),('reborn','work','rb_work');

create or replace function pg_temp.patch(f text,a text,b text) returns void language plpgsql as $$
declare s text; begin select pg_get_functiondef(f::regprocedure) into s; if position(a in s)=0 then raise exception 'patch % : %',f,a; end if; execute replace(s,a,b); end $$;
select pg_temp.patch('gm.job_month(bigint)','if j.cid is not null and j.title<5 and random()<','if false and random()<'); -- 승진은 운이 아니라 점수로
select pg_temp.patch('gm.job_month(bigint)','pay_:=trunc(j.accrued)::bigint;','pay_:=trunc(j.accrued)::bigint; perform gm.work_month(j);');
select pg_temp.patch('gm.view(bigint,text,text)','''staff'',coalesce((select jsonb_agg(jsonb_build_object(''id'',q.id,','''staff'',coalesce((select jsonb_agg(jsonb_build_object(''id'',q.id,''pts'',q.pts,''need'',gm.pts_need(q.title),''slack'',case when q.slack_k<>''caught'' and q.slack_at>now()-interval ''20 seconds'' then gm.secs(q.slack_at+interval ''20 seconds'') else 0 end,');
revoke all on all functions in schema gm from public;
