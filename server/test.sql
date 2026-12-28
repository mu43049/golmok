\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
create or replace function pg_temp.ck(b boolean,m text) returns text language plpgsql as $$ begin if b is distinct from true then raise exception '실패: %',m; end if; return '통과: '||m; end $$;
create temp table t(n text primary key,k text,id bigint);
insert into t select n,(public.gm_join(n,'secret1')->>'token') from unnest(array['도윤','서아','유진','민호']) n;
update t set id=gm.who(k);
create or replace function pg_temp.k(x text) returns text language sql as $$ select k from t where n=x $$;
create or replace function pg_temp.o(x text,s text,p int,q int,m text) returns jsonb language sql as $$ select public.gm_order((select k from t where n=x),'saebyeok',s,p,q,m) $$;
select pg_temp.ck(not(public.gm_join('도윤','secret1')->>'ok')::bool,'이름 중복 거절');
select pg_temp.ck((public.gm_login('도윤','secret1')->>'ok')::bool and not(public.gm_login('도윤','wrong12')->>'ok')::bool,'로그인');
select public.gm_login('민호','bad') from generate_series(1,5) \g /dev/null
select pg_temp.ck(not(public.gm_login('민호','secret1')->>'ok')::bool,'5번 틀리면 잠금');
update gm.meta set last_step=now()+interval '1 day'; delete from gm.orders; update gm.goods set price=x.p,fair=x.p,base=x.p from (values('paper',120),('scrap',400),('copper',2400),('fan',2000),('card',300)) x(i,p) where id=x.i;
select pg_temp.ck((public.gm_state(pg_temp.k('서아'))->'me'->>'cash')='0','0원 시작');
select pg_temp.ck(not(public.gm_state('nope')->>'ok')::bool,'가짜 토큰 거절');
-- 수색
create temp table r as select public.gm_scavenge_start(pg_temp.k('서아')) j;
update gm.runs set items='[1,1,4,2]',started_at=now()-interval '20 seconds';
select pg_temp.ck(public.gm_scavenge_finish(pg_temp.k('도윤'),(select (j->>'run')::uuid from r),'[]')->>'ok'='false','남의 수색 거절');
select pg_temp.ck((public.gm_scavenge_finish(pg_temp.k('서아'),(select (j->>'run')::uuid from r),'[[0,0,0],[1,2,0],[2,0,2],[3,1,2]]')->>'pay')::int=1080*2+2400+600,'수색 정산');
select pg_temp.ck(public.gm_scavenge_finish(pg_temp.k('서아'),(select (j->>'run')::uuid from r),'[]')->>'ok'='false','두 번 정산 거절');
truncate r; insert into r select public.gm_scavenge_start(pg_temp.k('서아')); update gm.runs set items='[1,1,4,2]',started_at=now()-interval '20 seconds' where not done;
select pg_temp.ck(public.gm_scavenge_finish(pg_temp.k('서아'),(select (j->>'run')::uuid from r),'[[0,0,0],[1,1,1]]')->>'msg'='물건이 겹쳤어요.','겹침 거절');
-- 거래: 호가를 비우고 숫자를 고정한다
delete from gm.orders; update gm.players set cash=1000000 where not npc;
update gm.companies set last_price=2000,ref_price=2000,ref_day=gm.day() where id='saebyeok';
update gm.holdings set qty=qty-300 where pid=2 and cid='saebyeok'; insert into gm.holdings(cid,pid,qty) values('saebyeok',(select id from t where n='서아'),300) on conflict(cid,pid) do update set qty=300;
select pg_temp.ck(pg_temp.o('서아','sell',2000,100,'cash')->>'filled'='0','매도 걸기');
select pg_temp.ck(pg_temp.o('서아','sell',2000,300,'cash')->>'ok'='false','보유보다 많이 매도 거절');
select pg_temp.ck(pg_temp.o('도윤','buy',2100,60,'cash')->>'filled'='60','유저끼리 체결');
select pg_temp.ck((select cash from gm.players where name='도윤')=880000 and (select cash from gm.players where name='서아')=1119760,'좋은 가격 체결과 거래세 0.2%');
select public.gm_cancel(pg_temp.k('서아'),'saebyeok') \g /dev/null
select pg_temp.ck(pg_temp.o('도윤','buy',3000,1,'cash')->>'ok'='false','상한 30%');
-- 신용: 400주를 2,000원에
update gm.players set cash=400000 where name='유진'; insert into gm.orders(cid,pid,side,mode,price,qty) values('saebyeok',2,'sell','cash',2000,400);
select pg_temp.ck(pg_temp.o('유진','buy',2000,400,'margin')->>'filled'='400','신용 2배 매수');
select pg_temp.ck((select cash from gm.players where name='유진')=0 and (select loan from gm.holdings where pid=(select id from t where n='유진'))=400000,'대출 40만원');
update gm.companies set last_price=1290,ref_price=1290 where id='saebyeok'; select gm.check_margin('saebyeok') \g /dev/null
select pg_temp.ck((select called_at is not null and loan>0 from gm.holdings where pid=(select id from t where n='유진')),'1,300원 아래면 유예 시작');
update gm.holdings set called_at=now()-interval '13 hours' where called_at is not null; select gm.check_margin('saebyeok') \g /dev/null
select pg_temp.ck((select loan=0 and qty>0 from gm.holdings where pid=(select id from t where n='유진')),'유예가 끝나면 빚만큼 반대매매');
-- 공매도
delete from gm.orders; update gm.companies set last_price=2000,ref_price=2000 where id='saebyeok'; update gm.players set cash=300000 where name='민호';
insert into gm.orders(cid,pid,side,mode,price,qty) values('saebyeok',2,'buy','cash',2000,300);
select pg_temp.ck(pg_temp.o('민호','sell',2000,300,'short')->>'filled'='300','공매도 300주');
select pg_temp.ck(gm.free_cash((select id from t where n='민호'))=0,'매도 대금과 증거금 묶임');
insert into gm.orders(cid,pid,side,mode,price,qty) values('saebyeok',2,'sell','cash',1400,300); update gm.companies set last_price=1400,ref_price=1400 where id='saebyeok';
select pg_temp.ck(pg_temp.o('민호','buy',1400,300,'cash')->>'filled'='300','환매');
select pg_temp.ck((select cash from gm.players where name='민호')=300000+180000-1200,'공매도 이익');
-- 투표
select pg_temp.ck(public.gm_propose(pg_temp.k('민호'),'saebyeok')->>'ok'='false','주식 없으면 안건 거절');
select pg_temp.ck(public.gm_propose(pg_temp.k('서아'),'saebyeok')->>'ok'='true','안건 내기');
select pg_temp.ck(public.gm_vote(pg_temp.k('민호'),'saebyeok','yes')->>'ok'='false','기준일 주주만 투표');
select pg_temp.ck(public.gm_vote(pg_temp.k('도윤'),'saebyeok','no')->>'ok'='true' and public.gm_vote(pg_temp.k('도윤'),'saebyeok','yes')->>'ok'='true','마감 전 변경');
select pg_temp.ck((select v->>'yes' from (select public.gm_state(pg_temp.k('도윤'))->'vote' v) x)::int=300,'집계');
update gm.votes set closes_at=now();
select public.gm_state(pg_temp.k('도윤')) \g /dev/null
select pg_temp.ck((select passed from gm.votes) and (select ceo from gm.companies where id='saebyeok')=(select id from t where n='서아'),'가결되면 대표가 바뀐다');
select pg_temp.ck(public.gm_chat(pg_temp.k('도윤'),'안녕')->>'ok'='true' and public.gm_chat(pg_temp.k('도윤'),'또')->>'ok'='false','채팅과 도배 방지');
-- 살아 있는 시장: 유저 넷이 아무 종목이나 마구 거래하는 동안 시장을 6,000초 돌린다
update gm.companies set fair=last_price,base=last_price,ref_price=last_price,mom=0,prev=last_price;
do $$ declare i int; nn text; cc gm.companies; s text; m text; pr int; j jsonb; bad int; t0 timestamptz:=clock_timestamp(); begin
 update gm.players set cash=3000000 where not npc;
 for i in 1..400 loop
  update gm.meta set last_step=now()-interval '1 second'; perform gm.advance((select id from gm.companies order by random() limit 1));
  if i%3=0 then
   select t.n into nn from t order by random() limit 1; select * into cc from gm.companies order by random() limit 1;
   m:=(array['cash','cash','margin','short'])[1+floor(random()*4)]; s:=case m when 'margin' then 'buy' when 'short' then 'sell' else (array['buy','sell'])[1+floor(random()*2)] end;
   pr:=greatest(cc.tick,(round(cc.last_price*(0.97+random()*0.06)/cc.tick)*cc.tick)::int);
   j:=public.gm_order((select k from t where t.n=nn limit 1),cc.id,s,pr,1+floor(random()*400000/cc.last_price)::int,m);
   if random()<0.05 then perform public.gm_cancel((select k from t order by random() limit 1)); end if;
   if random()<0.03 then update gm.holdings set interest_at=interest_at-interval '5 hours',called_at=called_at-interval '7 hours' where loan>0 or short_qty>0; end if;
  end if;
  if i%50=0 then
   select count(*) into bad from (select cid from gm.holdings group by cid having sum(qty)<>(select total from gm.companies where id=cid)) x; if bad>0 then raise exception '주식 수가 맞지 않음 (%회)',i; end if;
   select count(*) into bad from gm.players where not npc and cash<0; if bad>0 then raise exception '현금 음수'; end if;
   select count(*) into bad from t, gm.companies c where gm.free_shares(t.id,c.id)<0; if bad>0 then raise exception '주문이 보유보다 많음'; end if;
  end if;
 end loop;
 raise notice '400초 시뮬레이션 % 초 걸림', round(extract(epoch from clock_timestamp()-t0)::numeric,1);
end $$;
select '통과: 400초 시장, 체결 누적 '||(select sum(volume) from gm.companies)||', 소식 '||(select count(*) from gm.feed where kind='news')||'건, 최저 여유 현금 '||(select min(gm.free_cash(id)) from t);
select count(*)||' 종목, 평균 변동 '||round(avg(abs(last_price-ref_price)*100.0/ref_price),2)||'%, 최대 '||round(max(abs(last_price-ref_price)*100.0/ref_price),1)||'%, 봉 '||(select count(*) from gm.candles) from gm.companies;
select name||' '||ref_price||' > '||price from gm.goods order by ord;
select n||' 순자산 '||gm.worth(id) from t;
select '강제 정리 '||count(*) from gm.feed where body like '%반대매매%' or body like '%강제 환매%';
select 'state '||length(public.gm_state(pg_temp.k('도윤'),'nyang',false)::text)||' / 목록 '||length(public.gm_state(pg_temp.k('도윤'),'',false)::text)||' / full '||length(public.gm_state(pg_temp.k('도윤'),'nyang',true)::text)||' 글자';
