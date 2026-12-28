-- 지분전쟁 3부: 월급은 초마다 통장으로, 월급쟁이 시작금 100만원, 환생
alter table gm.jobs add column paid bigint not null default 0, add column pay_row bigint;
alter table gm.players add column lives int not null default 1, add column reborn_at timestamptz;

-- 쌓인 월급을 통장에 넣는다. 거래 내역은 달마다 한 줄에 이어서 더한다
create function gm.wage_in(jid bigint) returns void language plpgsql set search_path='' as $$
declare j gm.jobs; n bigint; r bigint;
begin
  select * into j from gm.jobs where id=jid; if j.pid is null then return; end if;
  n:=trunc(j.accrued)::bigint-j.paid; if n<=0 then return; end if;
  update gm.players set cash=cash+n where id=j.pid;
  update gm.ledger set amount=amount+n,at=now() where id=j.pay_row and pid=j.pid returning id into r;
  if r is null then insert into gm.ledger(pid,amount,reason) values(j.pid,n,'월급') returning id into r; end if;
  update gm.jobs set paid=paid+n,pay_row=r where id=jid;
end $$;

-- 있던 함수의 한 부분만 바꾼다. 바꿀 곳이 없으면 멈춘다
create or replace function pg_temp.patch(f text,a text,b text) returns void language plpgsql as $$
declare s text; begin select pg_get_functiondef(f::regprocedure) into s; if position(a in s)=0 then raise exception 'patch % : %',f,a; end if; execute replace(s,a,b); end $$;
select pg_temp.patch('gm.drop_job(bigint,text)','if x.pid is not null and x.accrued>=1 then perform gm.pay(x.pid,trunc(x.accrued)::bigint,''정산 급여''); end if;','perform gm.wage_in(j);');
select pg_temp.patch('gm.firm_tick(bigint)','x.m_net:=x.m_net+(r.rev-r.cost)*dt;','for j in select * from gm.jobs where firm=f and pid is not null loop perform gm.wage_in(j.id); end loop; x.m_net:=x.m_net+(r.rev-r.cost)*dt;');
select pg_temp.patch('gm.job_tick(bigint)','if j.month<>gm.day()','perform gm.wage_in(j.id); if j.month<>gm.day()');
select pg_temp.patch('gm.job_month(bigint)','if pay_>0 then perform gm.pay(j.pid,pay_,''월급''); end if;','perform gm.wage_in(jid);');
select pg_temp.patch('gm.job_month(bigint)','''월급 ''||gm.won2(pay_)||'' 들어왔어요.''','''한 달 동안 월급으로 ''||gm.won2(pay_)||'' 벌었어요.''');
select pg_temp.patch('gm.job_month(bigint)','set accrued=0','set paid=0,pay_row=null,accrued=0');
select pg_temp.patch('gm.hire(gm.offers,jsonb)','+trunc(j.accrued)::bigint','');
select pg_temp.patch('gm.do_quit(bigint,jsonb)','+trunc(j.accrued)::bigint','');
select pg_temp.patch('gm.do_setup(bigint,jsonb)','perform gm.news(x.name||'', 취업 시장에 나왔다.'');','perform gm.pay(me,1000000,''사회 초년생 정착금''); perform gm.news(x.name||'', 취업 시장에 나왔다.'');');

-- 환생: 가진 것을 모두 내려놓고 능력치 고르기부터 다시 한다. 이름과 비밀번호, 나눈 대화만 남는다
create function gm.do_reborn(me bigint) returns jsonb language plpgsql set search_path='' as $$
declare x gm.players; f gm.firms; j gm.jobs; s record; k int;
begin
  select * into x from gm.players where id=me for update;
  if x.reborn_at>now()-interval '1 hour' then return gm.fail('환생은 한 시간에 한 번이에요. '||ceil(extract(epoch from x.reborn_at+interval '1 hour'-now())/60)||'분 뒤에 할 수 있어요.'); end if;
  -- 표결: 내가 낸 안건은 접고, 내 표는 일반 주주에게 넘긴다
  update gm.votes set closed=true,passed=false where proposer=me and not closed;
  for s in select b.vote_id,b.shares from gm.ballots b join gm.votes v on v.id=b.vote_id where b.pid=me and not v.closed loop
    insert into gm.ballots(vote_id,pid,shares) values(s.vote_id,2,s.shares) on conflict(vote_id,pid) do update set shares=gm.ballots.shares+s.shares; end loop;
  delete from gm.ballots where pid=me; delete from gm.pledges where pid=me;
  -- 직장과 협상
  select * into j from gm.jobs where pid=me;
  if found then if j.firm is not null then perform gm.note((select owner from gm.firms where id=j.firm),'staff',x.name||'이(가) 환생해서 회사를 떠났어요.','company'); end if; delete from gm.jobs where id=j.id; end if;
  update gm.offers set status='gone' where status='open' and (pid=me or firm in(select id from gm.firms where owner=me));
  -- 회사: 비상장은 폐업해 남의 몫을 돌려주고, 상장사는 대표 자리를 비운다
  for f in select * from gm.firms where owner=me and not closed loop
    if f.cid is null then
      for s in select b.pid,b.paid from gm.subs b join gm.ipos i on i.id=b.ipo where i.firm=f.id and not i.done loop perform gm.pay(s.pid,s.paid,'청약금 환불'); perform gm.note(s.pid,'ipo',f.name||' 상장이 취소돼 청약금을 돌려받았어요.','bank'); end loop;
      update gm.ipos set done=true where firm=f.id and not done;
      update gm.players set firm_id=f.id where id=me; perform gm.do_firm(me,'{"act":"close"}');
      if exists(select 1 from gm.firms where id=f.id and not closed) then raise exception 'reborn: firm % still open',f.id; end if;
    else update gm.firms set owner=null where id=f.id; update gm.companies set ceo=null where id=f.cid and ceo=me; perform gm.news(f.name||' 대표 자리가 비었다. 주주총회에서 이기면 새 대표가 된다.'); end if;
  end loop;
  update gm.companies set ceo=null where ceo=me;
  -- 재산
  delete from gm.orders where pid=me;
  for s in select cid,qty from gm.holdings where pid=me and qty>0 loop insert into gm.holdings(cid,pid,qty) values(s.cid,2,s.qty) on conflict(cid,pid) do update set qty=gm.holdings.qty+s.qty; end loop;
  delete from gm.holdings where pid=me; delete from gm.futs where pid=me; delete from gm.subs b using gm.ipos i where i.id=b.ipo and not i.done and b.pid=me;
  for s in select b.firm,b.qty,g.owner from gm.stakes b join gm.firms g on g.id=b.firm where b.pid=me and b.qty>0 loop -- 남의 회사 지분은 그 대표에게 간다
    if s.owner is null then update gm.firms set total=total-s.qty where id=s.firm;
    else insert into gm.stakes values(s.firm,s.owner,s.qty) on conflict(firm,pid) do update set qty=gm.stakes.qty+s.qty; end if; end loop;
  delete from gm.stakes where pid=me;
  update gm.players set landlord=null,bld=null where landlord=me or bld in(select id from gm.buildings where owner=me);
  update gm.buildings set owner=null,bought=null,bought_at=null,npc=0,pct=100 where owner=me;
  update gm.auctions set top=null,top_pid=null where top_pid=me and not done;
  delete from gm.notes where pid=me; delete from gm.ledger where pid=me; delete from gm.runs where pid=me; delete from gm.rumor_votes where pid=me;
  update gm.players set cash=0,loan=0,deposit=0,credit=600,home=1,home_deposit=0,landlord=null,bld=null,rent_day=0,rent_miss=0,act_day=0,acts=0,rumor_at=null,runs_day=0,runs=0,
    path=null,stats='{}',passive=null,firm_id=null,lives=lives+1,reborn_at=now() where id=me returning lives into k;
  perform gm.news(x.name||', 모든 것을 내려놓고 환생했다. '||k||'번째 인생이다.');
  return gm.ok(k||'번째 인생을 시작해요.');
end $$;
select pg_temp.patch('public.gm_do(text,text,jsonb)','when ''vote'' then gm.do_vote(me,p)','when ''vote'' then gm.do_vote(me,p) when ''reborn'' then gm.do_reborn(me)');
-- 환생할 때마다 받는 시작금을 남에게 몰아주지 못하게 한 달 동안 송금과 주식 선물을 막는다
select pg_temp.patch('gm.do_dm(bigint,jsonb)','if q>0 then','if (q>0 or n>0) and (select reborn_at from gm.players where id=me)>now()-interval ''4 hours'' then return gm.fail(''환생하고 4시간 동안은 돈과 주식을 보낼 수 없어요.''); end if;
  if q>0 then');
revoke all on all functions in schema gm from public;

-- 이미 취직으로 시작한 유저에게도 시작금을 준다
do $$ declare s record; begin for s in select id from gm.players where path='employee' and not npc loop perform gm.pay(s.id,1000000,'사회 초년생 정착금'); perform gm.note(s.id,'pay','정착금 100만원이 들어왔어요. 이제 월급도 초마다 통장에 쌓여요.','bank'); end loop; end $$;
