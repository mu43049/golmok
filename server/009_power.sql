-- 지분전쟁 5부: 회사와 경영권. 공개매수, 합병, 자사주·증자, 노조, 공급 계약, 지점, 특허, 스톡옵션과 공약
-- 새 테이블은 모두 gm.pw_* 이고, 007의 gm.hooks로만 끼어든다. 묶인 돈은 지갑에서 먼저 빼 두고 끝나면 돌려준다.
-- 자사주와 NPC 큰손도 주주라서 gm.players에 NPC 줄을 하나씩 둔다. 이름에 #은 유저가 쓸 수 없어 겹치지 않는다.
insert into gm.players(name,name_key,npc) values('자사주','#treasury',true),('큰손 한여사','#whale',true),('사모펀드 해밀','#fund',true);
create function gm.pw_tr() returns bigint language sql stable set search_path='' as $$ select id from gm.players where name_key='#treasury' $$;
create or replace function pg_temp.patch(f text,a text,b text) returns void language plpgsql as $$
declare s text; begin select pg_get_functiondef(f::regprocedure) into s; if position(a in s)=0 then raise exception 'patch % : %',f,a; end if; execute replace(s,a,b); end $$;
create function gm.pw_hook(k text,n text,f text,o int default 50) returns void language sql set search_path='' as $$ insert into gm.hooks(kind,name,fn,ord) values(k,n,f,o) $$;

-- 공통 도우미
create function gm.pw_share(c text,p bigint) returns int language sql stable set search_path='' as $$ select coalesce((select qty from gm.holdings where cid=c and pid=p),0) $$;
create function gm.pw_give(c text,a bigint,b bigint,q int) returns void language plpgsql set search_path='' as $$ -- 주식을 옮긴다. 총량은 그대로
begin
  if q<=0 or a=b then return; end if;
  update gm.holdings set qty=qty-q where cid=c and pid=a;
  insert into gm.holdings(cid,pid,qty) values(c,b,q) on conflict(cid,pid) do update set qty=gm.holdings.qty+q;
end $$;
create function gm.pw_issue(c text,p bigint,q int) returns void language plpgsql set search_path='' as $$ -- 새 주식. 회사 총량도 같이 는다
begin
  if q<=0 then return; end if;
  insert into gm.holdings(cid,pid,qty) values(c,p,q) on conflict(cid,pid) do update set qty=gm.holdings.qty+q;
  update gm.companies set total=total+q where id=c; update gm.firms set total=total+q where cid=c;
end $$;
create function gm.pw_sale(c text,p bigint,n bigint,why text) returns void language plpgsql set search_path='' as $$ -- 주식 판 돈. 신용 빚이 있으면 먼저 갚는다
declare ln bigint; begin
  select least(loan,n) into ln from gm.holdings where cid=c and pid=p; ln:=coalesce(ln,0);
  if ln>0 then update gm.holdings set loan=loan-ln where cid=c and pid=p; end if;
  if (select npc from gm.players where id=p) then return; end if;
  perform gm.pay(p,n-ln,why);
end $$;
create function gm.pw_txt(t text,n int) returns text language sql immutable set search_path='' as $$ select left(btrim(regexp_replace(coalesce(t,''),'[[:cntrl:]]+',' ','g')),n) $$;
create function gm.pw_user(t text) returns gm.players language sql stable set search_path='' as $$ select * from gm.players where name_key=lower(btrim(coalesce(t,''))) and not npc and path is not null $$;
create function gm.pw_on(p bigint) returns boolean language sql stable set search_path='' as $$ select coalesce((select seen_at>now()-interval '90 seconds' from gm.players where id=p),false) $$;
create function gm.pw_name(p bigint,c text) returns text language sql stable set search_path='' as $$ select case when p in(2,3) then '일반 주주' else gm.pname(p) end $$;
-- dt 가운데 실제로 열려 있던 시간. 아무도 없던 동안 한꺼번에 돌아도 마감 뒤까지 세지 않는다
create function gm.pw_span(a timestamptz,b timestamptz,dt numeric) returns numeric language sql stable set search_path='' as $$ select greatest(0,extract(epoch from least(now(),b)-greatest(a,now()-dt*interval '1 second')))::numeric $$;

-- 1. 공개매수 ----------------------------------------------------------
-- 산 주식은 바로 넘어온다. 남은 돈 price*(want-got)은 묶여 있다가 끝나면 돌아온다
create table gm.pw_tenders(id bigint generated always as identity primary key, cid text not null references gm.companies, pid bigint not null references gm.players, npc boolean not null default false, side text not null default 'attack' check(side in('attack','defend')),
  price int not null check(price>0), ref int not null, want int not null check(want>0), got int not null default 0, hold bigint not null check(hold>=0), at timestamptz not null default now(), closes timestamptz not null, state text not null default 'open' check(state in('open','won','full','end','gone')), rival boolean not null default false, check(got<=want));
create index on gm.pw_tenders(state,cid); create index on gm.pw_tenders(pid);
create table gm.pw_knights(id bigint generated always as identity primary key, cid text not null references gm.companies, ceo bigint not null, pid bigint not null references gm.players on delete cascade, src text not null check(src in('own','new')), qty int not null check(qty>0), price int not null check(price>0), state text not null default 'open', at timestamptz not null default now(), expires timestamptz not null);
create index on gm.pw_knights(pid,state); create index on gm.pw_knights(cid,at);
create table gm.pw_chutes(cid text primary key references gm.companies, pid bigint not null references gm.players on delete cascade, amount bigint not null check(amount>0), at timestamptz not null default now());

-- 대표 자리가 넘어갈 때 황금낙하산을 편다. 금고에서 먼저, NPC 회사처럼 금고가 없으면 새 대표가 낸다
create function gm.pw_chute(c text,newp bigint) returns void language plpgsql set search_path='' as $$
declare x gm.pw_chutes; f gm.firms; n bigint;
begin
  delete from gm.pw_chutes where cid=c and pid is distinct from newp returning * into x; if x.cid is null then return; end if;
  select * into f from gm.firms where cid=c;
  if f.id is not null then n:=least(x.amount,f.vault); update gm.firms set vault=vault-n where id=f.id;
  elsif not (select npc from gm.players where id=newp) then n:=least(x.amount,greatest(0,gm.free_cash(newp))); if n>0 then perform gm.pay(newp,-n,'황금낙하산 지급'); end if;
  else n:=x.amount/2; end if;
  if n>0 then perform gm.pay(x.pid,n,'황금낙하산'); perform gm.note(x.pid,'fight','황금낙하산이 펴졌어요. '||gm.won2(n)||'을(를) 받고 물러나요.','bank');
    perform gm.news(gm.pname(x.pid)||', 황금낙하산 '||gm.won2(n)||' 챙기고 '||(select name from gm.companies where id=c)||'에서 물러났다.'); end if;
end $$;
select pg_temp.patch('gm.take_firm(text,bigint)','begin
','begin
  if p is not null then perform gm.pw_chute(c,p); end if;
');

create function gm.pw_top(c text) returns int language sql stable set search_path='' as $$ select max(price) from gm.pw_tenders where cid=c and state='open' $$;
create function gm.pw_end(t bigint,why text) returns void language plpgsql set search_path='' as $$ -- 끝내고 남은 돈을 돌려준다
declare x gm.pw_tenders; cn text;
begin
  select * into x from gm.pw_tenders where id=t and state='open' for update; if not found then return; end if; select name into cn from gm.companies where id=x.cid;
  update gm.pw_tenders set state=why,hold=0 where id=t;
  if not x.npc and x.hold>0 then perform gm.pay(x.pid,x.hold,'공개매수 남은 돈'); end if;
  if why in('end','full') then
    perform gm.note(x.pid,'fight',cn||' 공개매수가 끝났어요. '||gm.won(x.got)||'주를 샀'||case when x.hold>0 then '고 남은 '||gm.won2(x.hold)||'을(를) 돌려받았어요.' else '어요.' end,'tender:'||x.cid);
    if x.side='attack' then perform gm.news('[공개매수] '||gm.pname(x.pid)||', '||cn||' '||gm.won(x.got)||'주 확보'||case when gm.pw_share(x.cid,x.pid)*2>(select total from gm.companies where id=x.cid) then '.' else '. 과반에는 못 미쳤다.' end); end if;
  end if;
end $$;

-- 공개매수로 과반을 넘기면 바로 대표가 된다
create function gm.pw_crown(c text,p bigint) returns boolean language plpgsql set search_path='' as $$
declare co gm.companies; old bigint; n boolean;
begin
  select * into co from gm.companies where id=c; if co.ceo is not distinct from p or gm.pw_share(c,p)<co.total/2+1 then return false; end if;
  old:=co.ceo; select npc into n from gm.players where id=p;
  update gm.companies set ceo=p where id=c; update gm.votes set closed=true,passed=false where cid=c and not closed;
  update gm.pw_tenders set side=case when pid=p then 'defend' else 'attack' end where cid=c and state='open';
  perform gm.take_firm(c,p); if n then update gm.firms set owner=null where cid=c; end if; -- NPC가 이기면 운영자는 빈자리
  if old is not null and not exists(select 1 from gm.firms where cid=c) then perform gm.note(old,'fight',co.name||' 대표 자리에서 밀려났어요. 과반을 빼앗겼어요.','tender:'||c); end if;
  if not exists(select 1 from gm.firms where cid=c) then perform gm.note(p,'fight',co.name||' 대표가 됐어요! 주식 과반을 모았어요.','tender:'||c); end if;
  insert into gm.notes(pid,kind,body,link) select h.pid,'fight',gm.josa(co.name||'의 주인이 '||gm.pname(p)||'(으)로 바뀌었어요.'),'tender:'||c from gm.holdings h join gm.players q on q.id=h.pid where h.cid=c and h.qty>0 and not q.npc and h.pid<>p and h.pid is distinct from old;
  perform gm.news('[경영권] '||gm.pname(p)||', 공개매수로 '||co.name||' 과반 확보. '||coalesce(gm.pname(old)||' 대표가 밀려났다.','새 대표가 됐다.'));
  return true;
end $$;

-- 주식 q주를 공개매수 값에 넘긴다
create function gm.pw_sell(t bigint,p bigint,q int) returns int language plpgsql set search_path='' as $$
declare x gm.pw_tenders; n int; k bigint; cv int; s gm.holdings;
begin
  select * into x from gm.pw_tenders where id=t and state='open' for update; if not found then return 0; end if;
  n:=least(q,x.want-x.got,gm.free_shares(p,x.cid)); if n<=0 or p=x.pid then return 0; end if; k:=x.price::bigint*n;
  perform gm.pw_give(x.cid,p,x.pid,n); update gm.pw_tenders set got=got+n,hold=case when npc then 0 else hold-k end where id=t;
  perform gm.pw_sale(x.cid,p,k,'공개매수에 판 돈'); update gm.companies set volume=volume+n where id=x.cid;
  return n;
end $$;

create function gm.do_tender(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; c gm.companies; t gm.pw_tenders; q int; pr int; n bigint; k int; y gm.players; f gm.firms; kn gm.pw_knights; fee bigint; top int; nm text:=gm.pname(me); s text; b bigint;
begin
  if a='open' then
    select * into c from gm.companies where id=p->>'cid' and kind='stock'; if not found then return gm.fail('공개매수를 걸 회사를 골라 주세요.'); end if;
    q:=(p->>'qty')::int; pr:=(p->>'price')::int; top:=gm.pw_top(c.id);
    if exists(select 1 from gm.pw_tenders where cid=c.id and pid=me and state='open') then return gm.fail('이미 걸어 둔 공개매수가 있어요. 값을 올릴 수 있어요.'); end if;
    if (select count(*) from gm.pw_tenders where pid=me and state='open')>=2 then return gm.fail('공개매수는 한 번에 두 곳까지예요.'); end if;
    if exists(select 1 from gm.pw_tenders where cid=c.id and pid=me and state<>'open' and closes>now()-interval '10 minutes') then return gm.fail('같은 회사는 끝나고 10분 뒤에 다시 걸 수 있어요.'); end if;
    if exists(select 1 from gm.holdings where cid=c.id and pid=me and short_qty>0) then return gm.fail('공매도한 주식을 먼저 갚아 주세요.'); end if;
    if q is null or q<greatest(1,c.total/100) then return gm.fail('적어도 '||gm.won(greatest(1,c.total/100))||'주(1%)는 사겠다고 해야 해요.'); end if;
    if q>c.total-gm.pw_share(c.id,me) then return gm.fail('남이 가진 주식보다 많아요.'); end if;
    if pr is null or pr<ceil(c.last_price*1.05) then return gm.fail('시세보다 5% 이상 비싸게 '||gm.won(ceil(c.last_price*1.05)::bigint)||'원부터 부를 수 있어요.'); end if;
    if pr>c.last_price::bigint*3 then return gm.fail('시세의 세 배까지만 부를 수 있어요.'); end if;
    if top is not null and pr<ceil(top*1.02) then return gm.fail('지금 가장 높은 값보다 비싸게 '||gm.won(ceil(top*1.02)::bigint)||'원부터 맞붙을 수 있어요.'); end if;
    n:=pr::bigint*q; fee:=greatest(50000,n*5/1000); if gm.free_cash(me)<n+fee then return gm.fail(gm.won2(n+fee)||'이 필요해요. 묶이는 돈 '||gm.won2(n)||'과 신고비 '||gm.won2(fee)||'이에요.'); end if;
    s:=case when c.ceo=me then 'defend' else 'attack' end;
    perform gm.pay(me,-n,'공개매수로 묶은 돈'); perform gm.pay(me,-fee,'공개매수 신고비');
    insert into gm.pw_tenders(cid,pid,side,price,ref,want,hold,closes) values(c.id,me,s,pr,coalesce((select ref from gm.pw_tenders where cid=c.id and state='open' order by id limit 1),c.last_price),q,n,now()+interval '10 minutes') returning id into b;
    update gm.pw_tenders set closes=greatest(closes,now()+interval '2 minutes') where cid=c.id and state='open' and id<>b;
    update gm.companies set fair=fair*(1+least(0.06,(pr::numeric/c.last_price-1)*0.2)) where id=c.id;
    if s='attack' then perform gm.note(c.ceo,'fight',nm||'이(가) '||c.name||' 주식을 주당 '||gm.won(pr)||'원에 사 모으고 있어요! 10분 안에 막아야 해요.','tender:'||c.id); end if;
    insert into gm.notes(pid,kind,body,link) select h.pid,'fight',gm.josa(nm||'이(가) '||c.name||' 주식을 주당 '||gm.won(pr)||'원에 사겠대요. 시세보다 '||round((pr::numeric/c.last_price-1)*100)||'% 비싸요.'),'tender:'||c.id from gm.holdings h join gm.players z on z.id=h.pid where h.cid=c.id and h.qty>0 and not z.npc and h.pid<>me and h.pid is distinct from c.ceo;
    perform gm.news('['||case s when 'attack' then '공개매수' else '맞불' end||'] '||nm||', '||c.name||' 주식 '||gm.won(q)||'주를 주당 '||gm.won(pr)||'원에 사들인다.');
    return gm.ok('공개매수를 시작했어요. 10분 동안 주주들이 팔러 와요.')||jsonb_build_object('id',b);
  elsif a='raise' then
    select * into t from gm.pw_tenders where id=(p->>'id')::bigint and pid=me and state='open' for update; if not found or t.closes<=now() then return gm.fail('이미 끝난 공개매수예요.'); end if;
    select * into c from gm.companies where id=t.cid; pr:=(p->>'price')::int; select max(price) into top from gm.pw_tenders where cid=t.cid and state='open' and id<>t.id;
    q:=coalesce((p->>'qty')::int,t.want); if q<t.want or q-t.got>c.total-gm.pw_share(c.id,me) then return gm.fail('살 주식 수는 늘리기만 할 수 있고, 남이 가진 주식까지만이에요.'); end if;
    if pr is null or pr<t.price or (pr=t.price and q=t.want) or (pr>t.price and pr<ceil(greatest(t.price*1.01,coalesce(top,0)*1.02))) then return gm.fail(gm.won(ceil(greatest(t.price*1.01,coalesce(top,0)*1.02))::bigint)||'원부터 올릴 수 있어요.'); end if;
    if pr>t.ref::bigint*4 then return gm.fail('너무 높은 값이에요.'); end if;
    n:=pr::bigint*(q-t.got)-t.hold; if gm.free_cash(me)<n then return gm.fail(gm.won2(n)||'이 더 필요해요.'); end if;
    if n>0 then perform gm.pay(me,-n,'공개매수 값 올림'); end if;
    update gm.pw_tenders set price=pr,want=q,hold=hold+n,closes=greatest(closes,now()+interval '2 minutes') where id=t.id; update gm.pw_tenders set closes=greatest(closes,now()+interval '1 minute') where cid=t.cid and state='open' and id<>t.id;
    insert into gm.notes(pid,kind,body,link) select distinct q2.pid,'fight',gm.josa(nm||'이(가) '||c.name||' 공개매수를 주당 '||gm.won(pr)||'원, '||gm.won(q)||'주로 올렸어요!'),'tender:'||c.id from (select pid from gm.pw_tenders where cid=c.id and state='open' and not npc union select c.ceo union select h.pid from gm.holdings h where h.cid=c.id and h.qty>0) q2 join gm.players z on z.id=q2.pid where not z.npc and z.id<>me;
    return gm.ok('주당 '||gm.won(pr)||'원, '||gm.won(q)||'주로 올렸어요.');
  elsif a='accept' then
    select * into t from gm.pw_tenders where id=(p->>'id')::bigint and state='open'; if not found or t.closes<=now() then return gm.fail('이미 끝난 공개매수예요.'); end if;
    if t.pid=me then return gm.fail('내가 건 공개매수예요.'); end if; q:=(p->>'qty')::int; if q is null or q<1 then return gm.fail('몇 주 팔지 정해 주세요.'); end if;
    if gm.free_shares(me,t.cid)<q then return gm.fail('팔 수 있는 주식은 '||gm.won(greatest(0,gm.free_shares(me,t.cid)))||'주예요.'); end if;
    k:=gm.pw_sell(t.id,me,q); if k<=0 then return gm.fail('사겠다는 주식이 다 찼어요.'); end if; select name into s from gm.companies where id=t.cid;
    perform gm.note(t.pid,'fight',nm||'이(가) '||s||' '||gm.won(k)||'주를 넘겼어요!','tender:'||t.cid);
    if t.side='attack' then perform gm.note((select ceo from gm.companies where id=t.cid),'fight',nm||'이(가) 공격 쪽에 '||gm.won(k)||'주를 팔았어요.','tender:'||t.cid); end if;
    perform gm.pw_crown(t.cid,t.pid); return gm.ok(gm.won(k)||'주를 '||gm.won2(t.price::numeric*k)||'에 팔았어요.');
  elsif a='cancel' then
    select * into t from gm.pw_tenders where id=(p->>'id')::bigint and pid=me and state='open'; if not found then return gm.fail('이미 끝난 공개매수예요.'); end if;
    if t.at>now()-interval '2 minutes' then return gm.fail('시작하고 2분이 지나야 거둘 수 있어요.'); end if;
    perform gm.pw_end(t.id,'end'); return gm.ok('공개매수를 거뒀어요.');
  elsif a in('knight','chute') then
    select * into c from gm.companies where id=p->>'cid' and ceo=me; if not found then return gm.fail('대표만 할 수 있어요.'); end if; select * into f from gm.firms where cid=c.id;
    if a='chute' then
      if exists(select 1 from gm.pw_chutes where cid=c.id and pid=me) then return gm.fail('황금낙하산은 한 번만 걸 수 있어요.'); end if;
      n:=(p->>'amount')::bigint; b:=c.last_price::bigint*c.total/10; if n is null or n<100000 or n>b then return gm.fail('10만원부터 회사 값의 10%인 '||gm.won2(b)||'까지예요.'); end if;
      insert into gm.pw_chutes(cid,pid,amount) values(c.id,me,n) on conflict(cid) do update set pid=excluded.pid,amount=excluded.amount,at=now();
      insert into gm.notes(pid,kind,body,link) select pid,'fight',gm.josa(c.name||'에 황금낙하산이 걸렸어요. 대표를 몰아내면 '||gm.won2(n)||'이(가) 나가요.'),'tender:'||c.id from gm.pw_tenders where cid=c.id and state='open' and pid<>me and not npc;
      perform gm.news('[방어] '||c.name||' '||nm||' 대표, 황금낙하산 '||gm.won2(n)||' 설정.'); return gm.ok('황금낙하산을 걸었어요. 자리를 빼앗기면 '||gm.won2(n)||'을(를) 받아요.');
    end if;
    if not exists(select 1 from gm.pw_tenders where cid=c.id and state='open' and pid<>me) then return gm.fail('공격받고 있을 때만 백기사를 부를 수 있어요.'); end if;
    y:=gm.pw_user(p->>'to'); if y.id is null then return gm.fail('그런 사람이 없어요.'); end if; if y.id=me then return gm.fail('나는 백기사가 될 수 없어요.'); end if;
    if exists(select 1 from gm.pw_tenders where cid=c.id and state='open' and pid=y.id) then return gm.fail('지금 공격하고 있는 사람이에요.'); end if;
    if exists(select 1 from gm.pw_knights where cid=c.id and pid=y.id and state='open') then return gm.fail('이미 답을 기다리고 있어요.'); end if;
    q:=(p->>'qty')::int; pr:=(p->>'price')::int; s:=coalesce(p->>'src','new'); if s not in('own','new') then return gm.fail('자사주와 새 주식 가운데 골라 주세요.'); end if;
    if pr is null or pr<ceil(c.last_price*0.7) or pr>c.last_price::bigint*2 then return gm.fail('값은 시세의 70%인 '||gm.won(ceil(c.last_price*0.7)::bigint)||'원부터예요.'); end if;
    if s='own' then k:=gm.pw_share(c.id,gm.pw_tr())-coalesce((select sum(qty) from gm.pw_knights where cid=c.id and src='own' and state='open'),0)::int;
    else k:=c.total/5-coalesce((select sum(qty) from gm.pw_knights where cid=c.id and src='new' and (state='open' or (state='done' and at>now()-interval '4 hours'))),0)::int; end if;
    if q is null or q<1 or q>k then return gm.fail(case s when 'own' then '줄 수 있는 자사주는 ' else '새 주식은 한 달에 20%까지, 지금은 ' end||gm.won(greatest(0,k))||'주예요.'); end if;
    insert into gm.pw_knights(cid,ceo,pid,src,qty,price,expires) values(c.id,me,y.id,s,q,pr,now()+interval '10 minutes');
    perform gm.note(y.id,'fight',nm||' 대표가 백기사가 되어 달래요! '||c.name||' '||gm.won(q)||'주를 주당 '||gm.won(pr)||'원에 줘요.','tender:'||c.id);
    return gm.ok(y.name||'에게 백기사를 부탁했어요.');
  elsif a in('ride','pass') then
    select * into kn from gm.pw_knights where id=(p->>'id')::bigint and pid=me and state='open' for update; if not found or kn.expires<=now() then return gm.fail('이미 끝난 부탁이에요.'); end if; select * into c from gm.companies where id=kn.cid;
    if a='pass' then update gm.pw_knights set state='no' where id=kn.id; perform gm.note(kn.ceo,'fight',nm||'이(가) 백기사를 거절했어요.','tender:'||c.id); return gm.ok('거절했어요.'); end if;
    if c.ceo is distinct from kn.ceo then update gm.pw_knights set state='gone' where id=kn.id; return gm.fail('대표가 이미 바뀌었어요.'); end if;
    if exists(select 1 from gm.holdings where cid=c.id and pid=me and short_qty>0) then return gm.fail('공매도한 주식을 먼저 갚아 주세요.'); end if;
    n:=kn.price::bigint*kn.qty; if gm.free_cash(me)<n then return gm.fail(gm.won2(n)||'이 필요해요.'); end if;
    if kn.src='own' then if gm.pw_share(c.id,gm.pw_tr())<kn.qty then return gm.fail('회사에 자사주가 모자라요.'); end if; perform gm.pw_give(c.id,gm.pw_tr(),me,kn.qty);
    else perform gm.pw_issue(c.id,me,kn.qty); update gm.companies set base=base*(c.total::numeric*c.last_price+n)/((c.total+kn.qty)::numeric*c.last_price) where id=c.id; end if;
    perform gm.pay(me,-n,'백기사로 산 주식'); update gm.firms set vault=vault+n where cid=c.id; update gm.pw_knights set state='done' where id=kn.id;
    insert into gm.notes(pid,kind,body,link) select pid,'fight',gm.josa('백기사 '||nm||'이(가) 나타났어요! '||c.name||' 과반까지 더 멀어졌어요.'),'tender:'||c.id from gm.pw_tenders where cid=c.id and state='open' and side='attack' and not npc;
    perform gm.note(kn.ceo,'fight','백기사 '||nm||'이(가) '||gm.won(kn.qty)||'주를 받아 갔어요.','tender:'||c.id); perform gm.news('[방어] 백기사 '||nm||', '||c.name||' '||gm.won(kn.qty)||'주 인수.');
    return gm.ok('백기사가 됐어요. '||gm.won(kn.qty)||'주를 받았어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.pw_tender_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare t gm.pw_tenders; c gm.companies; pm numeric; sp numeric; q int; k int; s record; w bigint; pr int; tot int;
begin
  for t in select * from gm.pw_tenders where state='open' order by price desc,id loop
    select * into c from gm.companies where id=t.cid; tot:=0;
    if t.price=gm.pw_top(t.cid) then -- NPC 주주는 가장 비싼 쪽에만 판다. 웃돈 10%면 10분에 20%, 25%면 58%, 40%면 83%쯤 나온다
      pm:=greatest(0,least(1,t.price::numeric/t.ref-1)); sp:=gm.pw_span(t.at,t.closes,dt);
      for s in select h.pid from gm.holdings h join gm.players z on z.id=h.pid where h.cid=t.cid and h.qty>0 and z.npc and h.pid<>t.pid and h.pid<>gm.pw_tr() and h.pid is distinct from c.ceo or (h.cid=t.cid and h.pid=c.ceo and z.npc and h.pid>3 and h.pid<>t.pid and pm>=0.15 and h.qty>0) loop
        w:=greatest(0,gm.free_shares(s.pid,t.cid)); sp:=greatest(sp,0); pr:=floor(w*(1-exp(-7*power(pm,1.5)*sp/600))*(0.6+random()*0.8)+random())::int;
        if pr>0 then k:=gm.pw_sell(t.id,s.pid,pr); tot:=tot+k; end if;
      end loop;
    end if;
    if tot>0 and gm.pw_crown(t.cid,t.pid) then null; end if;
    select * into t from gm.pw_tenders where id=t.id; if t.state<>'open' then continue; end if;
    if t.got>=t.want then perform gm.pw_end(t.id,'full'); continue; elsif t.closes<=now() then perform gm.pw_end(t.id,'end'); continue; end if;
    -- 유저 대표가 없는 회사는 사모펀드가 한 번 맞불을 놓기도 한다
    if t.side='attack' and not t.npc and not t.rival and gm.pw_share(t.cid,t.pid)*4>c.total then
      update gm.pw_tenders set rival=true where id=t.id;
      if random()<0.35 and (c.ceo is null or c.ceo<=3) and not exists(select 1 from gm.pw_tenders where cid=t.cid and npc and state='open') then
        select id into w from gm.players where name_key='#fund'; pr:=ceil(t.price*(1.03+random()*0.05))::int;
        insert into gm.pw_tenders(cid,pid,npc,price,ref,want,hold,closes) values(t.cid,w,true,pr,t.ref,greatest(1,c.total*(8+floor(random()*8)::int)/100),0,now()+interval '4 minutes');
        perform gm.note(t.pid,'fight','사모펀드 해밀이 '||c.name||' 주식을 '||gm.won(pr)||'원에 사겠다고 끼어들었어요! 값을 올리지 않으면 주주들이 그쪽으로 가요.','tender:'||t.cid); perform gm.news('[공개매수] 사모펀드 해밀, '||c.name||' 쟁탈전에 뛰어들었다. 주당 '||gm.won(pr)||'원.');
      end if;
    end if;
  end loop;
  update gm.pw_knights set state='gone' where state='open' and expires<=now();
  -- NPC 큰손: 접속 중인 유저 대표의 상장사를 세 시간에 한 번꼴로 노린다
  for c in select co.* from gm.companies co join gm.firms f on f.cid=co.id where f.owner is not null and random()<least(dt,60)/10800 and gm.pw_on(f.owner) loop
    select id into w from gm.players where name_key='#whale'; if exists(select 1 from gm.pw_tenders where cid=c.id and (state='open' or (npc and at>now()-interval '2 hours'))) then continue; end if;
    pr:=ceil(c.last_price*(1.08+random()*0.17))::int; q:=least(c.total-gm.pw_share(c.id,w),case when gm.pw_share(c.id,c.ceo)*2<c.total and random()<0.5 then c.total/2+1 else c.total*(10+floor(random()*15)::int)/100 end); if q<1 then continue; end if;
    insert into gm.pw_tenders(cid,pid,npc,price,ref,want,hold,closes) values(c.id,w,true,pr,c.last_price,q,0,now()+interval '10 minutes');
    insert into gm.notes(pid,kind,body,link) select h.pid,'fight',gm.josa('큰손 한여사가 '||c.name||' 주식을 주당 '||gm.won(pr)||'원에 사 모으기 시작했어요!'),'tender:'||c.id from gm.holdings h join gm.players z on z.id=h.pid where h.cid=c.id and h.qty>0 and not z.npc;
    perform gm.news('[공개매수] 큰손 한여사, '||c.name||' '||gm.won(q)||'주 공개매수 선언.');
  end loop;
  -- 큰손과 사모펀드가 가진 주식은 대표가 아니면 조금씩 시장으로 돌아간다
  if random()<0.02 then for s in select h.* from gm.holdings h join gm.players z on z.id=h.pid join gm.companies c2 on c2.id=h.cid where z.name_key in('#whale','#fund') and h.qty>0 and c2.ceo is distinct from h.pid and not exists(select 1 from gm.pw_tenders where cid=h.cid and state='open') loop perform gm.pw_give(s.cid,s.pid,3,greatest(1,s.qty/50)); end loop; end if;
  delete from gm.pw_tenders where state<>'open' and closes<now()-interval '1 day'; delete from gm.pw_knights where state<>'open' and at<now()-interval '1 day';
end $$;

create function gm.view_tender(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare c gm.companies; f gm.firms; r jsonb;
begin
  r:=jsonb_build_object('free',greatest(0,gm.free_cash(me)),'live',coalesce((select jsonb_agg(jsonb_build_object('cid',x.cid,'name',x.name,'n',x.n,'top',x.top,'last',x.last_price,'left',x.lf,'ceo',gm.pname(x.ceo),'hot',x.hot) order by x.lf) from (select t.cid,c1.name,c1.last_price,c1.ceo,count(*) n,max(t.price) top,min(gm.secs(t.closes)) lf,round(max(100.0*gm.pw_share(t.cid,t.pid)/c1.total),1) hot from gm.pw_tenders t join gm.companies c1 on c1.id=t.cid where t.state='open' group by 1,2,3,4) x),'[]'));
  if coalesce(arg,'')='' then
    return r||jsonb_build_object('mine',coalesce((select jsonb_agg(jsonb_build_object('cid',q.id,'name',q.name,'last',q.last_price,'ref',q.ref_price,'qty',h.qty,'pct',round(100.0*h.qty/q.total,1),'ceo',gm.pname(q.ceo),'ceo_me',q.ceo=me) order by h.qty::numeric/q.total desc) from gm.holdings h join gm.companies q on q.id=h.cid where h.pid=me and h.qty>0 and q.kind='stock'),'[]'),
      'targets',(select jsonb_agg(z.e order by z.o1,z.v) from (select case when q.sector='user' then 0 else 1 end o1,q.last_price::numeric*q.total v,jsonb_build_object('cid',q.id,'name',q.name,'last',q.last_price,'ref',q.ref_price,'user',q.sector='user','ceo',gm.pname(q.ceo),'need',greatest(0,q.total/2+1-gm.pw_share(q.id,me)),'cost',round(greatest(0,q.total/2+1-gm.pw_share(q.id,me))*q.last_price*1.25)) e from gm.companies q where q.kind='stock' and q.ceo is distinct from me order by 1,2 limit 24) z));
  end if;
  select * into c from gm.companies where id=arg and kind='stock'; if not found then return r||jsonb_build_object('gone',true); end if; select * into f from gm.firms where cid=c.id;
  return r||jsonb_build_object('co',jsonb_build_object('cid',c.id,'name',c.name,'last',c.last_price,'ref',c.ref_price,'total',c.total,'half',c.total/2+1,'ceo',gm.pname(c.ceo),'ceo_me',coalesce(c.ceo=me,false),'user',c.sector='user','mine',gm.pw_share(c.id,me),'can_sell',greatest(0,gm.free_shares(me,c.id)),'min',greatest(ceil(c.last_price*1.05),ceil(coalesce(gm.pw_top(c.id),0)*1.02)),'min_qty',greatest(1,c.total/100),'treasury',gm.pw_share(c.id,gm.pw_tr()),'vault',case when c.ceo=me then f.vault end,'chute',(select amount from gm.pw_chutes where cid=c.id),
      'new_left',greatest(0,c.total/5-coalesce((select sum(qty) from gm.pw_knights where cid=c.id and src='new' and (state='open' or (state='done' and at>now()-interval '4 hours'))),0))),
    'holders',(select jsonb_agg(jsonb_build_object('name',z.nm,'pct',round(100.0*z.q/c.total,1),'me',z.nm=gm.pname(me)) order by z.q desc) from (select gm.pw_name(pid,c.id) nm,sum(qty) q from gm.holdings where cid=c.id and qty>0 group by 1 order by 2 desc limit 6) z),
    'list',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'who',gm.pname(t.pid),'npc',t.npc,'mine',t.pid=me,'side',t.side,'price',t.price,'pm',round((t.price::numeric/t.ref-1)*100),'want',t.want,'got',t.got,'hold',t.hold,'have',gm.pw_share(c.id,t.pid),'left',gm.secs(t.closes),'can_cancel',t.at<now()-interval '2 minutes','top',t.price=gm.pw_top(c.id)) order by t.price desc) from gm.pw_tenders t where t.cid=c.id and t.state='open'),'[]'),
    'asks',coalesce((select jsonb_agg(jsonb_build_object('id',id,'ceo',gm.pname(ceo),'src',src,'qty',qty,'price',price,'left',gm.secs(expires))) from gm.pw_knights where cid=c.id and pid=me and state='open' and expires>now()),'[]'),
    'sent',case when c.ceo=me then coalesce((select jsonb_agg(jsonb_build_object('name',gm.pname(pid),'qty',qty,'price',price,'state',state,'left',gm.secs(expires)) order by id desc) from (select * from gm.pw_knights where cid=c.id and at>now()-interval '1 hour' order by id desc limit 4) k2),'[]') else '[]' end,
    'people',case when c.ceo=me then coalesce((select jsonb_agg(jsonb_build_object('name',name,'online',gm.pw_on(id))) from (select id,name from gm.players p where not npc and path is not null and id<>me and not exists(select 1 from gm.pw_tenders where pid=p.id and cid=c.id and state='open') order by seen_at desc limit 8) p2),'[]') else '[]' end);
end $$;

create function gm.pw_tender_worth(p bigint) returns bigint language sql stable set search_path='' as $$ select coalesce(sum(hold),0)::bigint from gm.pw_tenders where pid=p and state='open' $$;
create function gm.pw_tender_events(me bigint) returns jsonb language sql stable set search_path='' as $$
  select coalesce((select jsonb_agg(e order by l) from (select gm.secs(t.closes) l,jsonb_build_object('kind','fight','title',c.name||' 공개매수 · '||gm.pname(t.pid)||' '||round(100.0*gm.pw_share(t.cid,t.pid)/c.total)||'% / 과반','left',gm.secs(t.closes),'link','tender:'||t.cid) e from gm.pw_tenders t join gm.companies c on c.id=t.cid where t.state='open' and t.side='attack' order by t.price desc limit 4) z),'[]')
    ||coalesce((select jsonb_agg(jsonb_build_object('kind','fight','title',c.name||' 백기사 부탁 · '||gm.won(k.qty)||'주를 싸게','left',gm.secs(k.expires),'link','tender:'||k.cid)) from gm.pw_knights k join gm.companies c on c.id=k.cid where k.pid=me and k.state='open' and k.expires>now()),'[]') $$;
create function gm.pw_tender_reborn(p bigint) returns void language plpgsql set search_path='' as $$
declare t bigint; begin
  for t in select id from gm.pw_tenders where pid=p and state='open' loop perform gm.pw_end(t,'gone'); end loop;
  update gm.pw_knights set state='gone' where state='open' and (pid=p or ceo=p); delete from gm.pw_chutes where pid=p;
end $$;
select gm.pw_hook('act','tender','do_tender'),gm.pw_hook('view','tender','view_tender'),gm.pw_hook('tick','tender','pw_tender_tick'),gm.pw_hook('worth','tender','pw_tender_worth'),gm.pw_hook('events','tender','pw_tender_events',10),gm.pw_hook('reborn','tender','pw_tender_reborn');

-- 2. 합병·인수 ----------------------------------------------------------
-- 사는 쪽: 유저 회사(bfirm) 또는 유저가 대표인 NPC 상장사(bcid, 값은 대표 지갑에서) 또는 NPC 상장사(bcid, buyer 없음)
create table gm.pw_mergers(id bigint generated always as identity primary key, bfirm bigint references gm.firms on delete cascade, bcid text references gm.companies, buyer bigint references gm.players on delete cascade, tfirm bigint not null references gm.firms on delete cascade,
  price bigint not null check(price>0), wage bigint not null default 0, lim bigint, turn text not null check(turn in('buy','sell')), round int not null default 1, msgs jsonb not null default '[]', state text not null default 'open', at timestamptz not null default now(), expires timestamptz not null, check(bfirm is not null or bcid is not null));
create index on gm.pw_mergers(tfirm,state); create index on gm.pw_mergers(bfirm,state); create index on gm.pw_mergers(state,expires);
-- 매물로 나온 NPC 작은 회사. 상대 유저가 없어도 인수할 것이 있다
create table gm.pw_smalls(id bigint generated always as identity primary key, name text not null, ind text not null references gm.inds, equip int not null, vault bigint not null, staff jsonb not null, ask bigint not null, floor_ bigint not null, tries jsonb not null default '{}', say text not null default '', state text not null default 'open', closes timestamptz not null);
create index on gm.pw_smalls(state,closes);

create function gm.pw_mname(m gm.pw_mergers) returns text language sql stable set search_path='' as $$ select coalesce((select name from gm.firms where id=m.bfirm),(select name from gm.companies where id=m.bcid)) $$;
create function gm.pw_line(ms jsonb,w text,b text) returns jsonb language sql immutable set search_path='' as $$ select coalesce(jsonb_agg(e order by n),'[]') from (select e,n from jsonb_array_elements(ms||jsonb_build_array(jsonb_build_object('who',w,'body',gm.josa(b)))) with ordinality q(e,n) order by n desc limit 10) z $$;
create function gm.pw_eq(a int,b int) returns int language sql immutable set search_path='' as $$ select least(30,greatest(a,b,floor(power(power(a,2.55)+power(b-1,2.55),1/2.55)+0.35)::int)) $$; -- 들인 돈을 합친 만큼의 설비 단계
create function gm.pw_boss(m gm.pw_mergers) returns bigint language sql stable set search_path='' as $$ select case when m.bfirm is not null then (select owner from gm.firms where id=m.bfirm) else m.buyer end $$;

-- 계약이 되면: 값은 상대 주주에게 지분대로, 직원·설비·금고는 사는 회사로
create function gm.pw_merge_do(mid bigint,stay boolean) returns jsonb language plpgsql set search_path='' as $$
declare m gm.pw_mergers; t gm.firms; b gm.firms; c gm.companies; s record; ow bigint; j gm.jobs; v numeric; n int; bn text; nx bigint; hv int; cap int; st boolean:=false; ft int; i text;
begin
  select * into m from gm.pw_mergers where id=mid for update; if m.state<>'open' or m.expires<=now() then return gm.fail('이미 끝난 협상이에요.'); end if;
  perform gm.firm_tick(m.tfirm); select * into t from gm.firms where id=m.tfirm; ow:=t.owner; bn:=gm.pw_mname(m);
  if t.closed or t.owner is null or t.cid is not null then update gm.pw_mergers set state='gone' where id=mid; return gm.fail('이제 살 수 없는 회사예요.'); end if;
  if exists(select 1 from gm.ipos where firm in(m.tfirm,m.bfirm) and not done) then return gm.fail('공모주 청약이 끝난 뒤에 할 수 있어요.'); end if;
  if m.bfirm is not null then
    perform gm.firm_tick(m.bfirm); select * into b from gm.firms where id=m.bfirm; if b.closed or b.owner is null or b.owner=ow then update gm.pw_mergers set state='gone' where id=mid; return gm.fail('사는 회사가 사라졌어요.'); end if;
    if b.vault<m.price then return gm.fail(b.name||' 금고에 돈이 모자라요. '||gm.won2(m.price)||'이 필요해요.'); end if;
    update gm.firms set vault=vault-m.price where id=b.id;
  else
    select * into c from gm.companies where id=m.bcid;
    if m.buyer is not null then if c.ceo is distinct from m.buyer then update gm.pw_mergers set state='gone' where id=mid; return gm.fail('대표가 바뀌어 협상이 끝났어요.'); end if;
      if gm.free_cash(m.buyer)<m.price then return gm.fail(gm.pname(m.buyer)||' 대표의 현금이 모자라요.'); end if; perform gm.pay(m.buyer,-m.price,'회사 인수 '||t.name); end if;
  end if;
  update gm.pw_mergers set state='done' where id=mid; update gm.pw_mergers set state='gone' where state='open' and (tfirm=t.id or bfirm=t.id);
  for s in select pid,qty from gm.stakes where firm=t.id and qty>0 loop perform gm.pay(s.pid,trunc(m.price::numeric*s.qty/t.total)::bigint,'회사 판 돈 '||t.name);
    if s.pid<>ow then perform gm.note(s.pid,'deal',t.name||'이(가) '||bn||'에 팔려 '||gm.won2(trunc(m.price::numeric*s.qty/t.total))||'을 받았어요.','bank'); end if; end loop;
  if m.bfirm is not null then
    insert into gm.notes(pid,kind,body,link) select pid,'job',gm.josa(t.name||'이(가) '||bn||'에 합쳐졌어요. 조건은 그대로 이어져요.'),'jobs' from gm.jobs where firm=t.id and pid is not null;
    perform gm.pw_absorb(t.id,b.id); update gm.jobs set firm=b.id where firm=t.id; update gm.projects set firm=b.id where firm=t.id;
    update gm.firms set vault=vault+t.vault+t.deposit,equip=gm.pw_eq(b.equip,t.equip),rep=round((b.rep*2+t.rep)/3,3) where id=b.id;
  else -- NPC 상장사로 들어가면 유저 직원은 그 회사 직원이 되고 회사 값이 오른다
    v:=least(0.3,(t.vault+t.deposit+t.equip*400000)::numeric/(c.last_price::numeric*c.total)+0.01); update gm.companies set base=base*(1+v),fair=fair*(1+v*0.6) where id=c.id;
    for j in select * from gm.jobs where firm=t.id and pid is not null loop perform gm.wage_in(j.id); update gm.jobs set firm=null,cid=c.id,stock=0,title=least(title,4),wage=least(wage,gm.co_wage(c)*3),fee=0 where id=j.id; perform gm.note(j.pid,'job',t.name||'이(가) '||bn||'에 팔려 이제 '||bn||' 직원이에요.','jobs'); end loop;
    delete from gm.jobs where firm=t.id;
  end if;
  update gm.firms set vault=0,deposit=0 where id=t.id; perform gm.hook_run('firm_close',t.id);
  update gm.firms set closed=true,vault=0,deposit=0,name_key=name_key||'#'||id,owner=null where id=t.id; delete from gm.stakes where firm=t.id; update gm.offers set status='gone' where firm=t.id and status='open'; update gm.projects set state='gone',firm=null where firm=t.id and state in('open','work');
  update gm.players set firm_id=(select id from gm.firms where owner=ow and not closed limit 1) where id=ow returning firm_id into nx;
  if nx is null then
    update gm.players set path='employee' where id=ow;
    if stay and m.wage>0 and not exists(select 1 from gm.jobs where pid=ow) then
      i:=coalesce(b.ind,gm.co_ind(c)); ft:=gm.fit((select stats from gm.players where id=ow),i); if b.id is not null then select o.cap into cap from gm.office_t(b.office) o; end if;
      insert into gm.jobs(pid,firm,cid,wage,bonus,title,ends,luck,month) values(ow,m.bfirm,case when m.bfirm is null then m.bcid end,m.wage,20,case when m.bfirm is null then 3 else 5 end,gm.day()+6,gm.new_luck(ft,(select passive from gm.players where id=ow)),gm.day()); st:=true;
    end if;
  end if;
  perform gm.note(gm.pw_boss(m),'deal',t.name||' 인수가 끝났어요! 직원과 설비, 금고가 우리 것이 됐어요.','company');
  perform gm.news('[인수] '||bn||', '||t.name||'을(를) '||gm.won2(m.price)||'에 삼켰다. '||gm.pname(ow)||' 전 대표는 '||case when st then '직원으로 남는다.' when nx is not null then '다른 회사를 이끈다.' else '구직 시장으로.' end);
  return gm.ok(t.name||'을(를) '||gm.won2(m.price)||'에 넘겼어요.'||case when st then ' 이제 '||bn||' 임원이에요.' else '' end);
end $$;

create function gm.do_merge(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; f gm.firms:=gm.my_firm(me); t gm.firms; c gm.companies; m gm.pw_mergers; n bigint:=(p->>'price')::bigint; w bigint:=greatest(0,least(100000000,coalesce((p->>'wage')::bigint,0)))/10000*10000; v numeric; side text; ow bigint; ot bigint; b text:=gm.pw_txt(p->>'msg',60); nm text:=gm.pname(me); r jsonb; id_ bigint; s gm.pw_smalls; k int; e jsonb; cap int;
begin
  if a='propose' then
    if p ? 'cid' then select * into c from gm.companies where id=p->>'cid' and ceo=me and kind='stock'; if not found then return gm.fail('내가 대표인 상장사가 아니에요.'); end if; if exists(select 1 from gm.firms where cid=c.id) then select * into f from gm.firms where cid=c.id; c:=null; else f:=null; end if; end if;
    if f.id is null and c.id is null then return gm.fail('회사가 있어야 다른 회사를 살 수 있어요.'); end if;
    select * into t from gm.firms where id=(p->>'firm')::bigint and not closed; if not found or t.owner is null then return gm.fail('살 수 없는 회사예요.'); end if;
    if t.owner=me then return gm.fail('내 회사예요.'); end if; if t.cid is not null then return gm.fail('상장한 회사는 공개매수로만 살 수 있어요.'); end if;
    v:=gm.firm_value(t.id); if n is null or n<v*0.1 or n<100000 or n>v*5 then return gm.fail(gm.won2(greatest(100000,v*0.1))||'부터 '||gm.won2(v*5)||'까지 부를 수 있어요.'); end if;
    if f.id is not null and f.vault<n then return gm.fail('회사 금고에 '||gm.won2(n)||'이 있어야 해요.'); end if; if c.id is not null and gm.free_cash(me)<n then return gm.fail('이 회사는 금고가 없어서 내 현금 '||gm.won2(n)||'이 필요해요.'); end if;
    if exists(select 1 from gm.pw_mergers where state='open' and tfirm=t.id and (bfirm=f.id or bcid=c.id)) then return gm.fail('이미 협상 중이에요.'); end if; if exists(select 1 from gm.pw_mergers where tfirm=t.id and buyer=me and state='no' and at>now()-interval '5 minutes') then return gm.fail('거절당했어요. 5분 뒤에 다시 제안할 수 있어요.'); end if;
    if (select count(*) from gm.pw_mergers where buyer=me and state='open')>=3 then return gm.fail('인수 협상은 한 번에 세 곳까지예요.'); end if;
    insert into gm.pw_mergers(bfirm,bcid,buyer,tfirm,price,wage,turn,expires,msgs) values(f.id,c.id,me,t.id,n,w,'sell',now()+interval '4 hours',gm.pw_line('[]',nm,case when b='' then gm.won2(n)||'에 회사를 넘겨주세요.' else b end)) returning id into id_;
    perform gm.note(t.owner,'deal',coalesce(f.name,c.name)||'이(가) '||t.name||'을(를) '||gm.won2(n)||'에 사겠대요!','merge:'||id_); return gm.ok('인수를 제안했어요.')||jsonb_build_object('id',id_);
  elsif a='small' then
    if f.id is null then return gm.fail('회사가 있어야 살 수 있어요.'); end if; select * into s from gm.pw_smalls where id=(p->>'id')::bigint and state='open' for update; if not found or s.closes<=now() then return gm.fail('이미 떠난 매물이에요.'); end if;
    if n is null or n<=0 then return gm.fail('값을 적어 주세요.'); end if; n:=least(n,s.ask); perform gm.firm_tick(f.id); select * into f from gm.firms where id=f.id; if f.vault<n then return gm.fail('회사 금고에 '||gm.won2(n)||'이 필요해요.'); end if;
    k:=coalesce((s.tries->>(f.id::text))::int,0); if k>=4 then return gm.fail('사장이 더는 이야기하지 않겠대요.'); end if;
    if n<s.floor_ then update gm.pw_smalls set tries=tries||jsonb_build_object(f.id::text,k+1),ask=greatest(floor_,(ask-(ask-greatest(n,floor_))*0.4)::bigint/10000*10000),say=case when n<floor_*0.7 then '농담하십니까? 그 값에는 못 넘깁니다.' when k>=2 then '마지막입니다. 더는 못 깎아요.' else '조금만 더 쳐 주세요. 직원들이 좋습니다.' end where id=s.id returning ask into n;
      return gm.ok('사장이 '||gm.won2(n)||'까지 내렸어요. 남은 흥정 '||(3-k)||'번.'); end if;
    update gm.pw_smalls set state='sold' where id=s.id; select o.cap into cap from gm.office_t(f.office) o; select count(*) into k from gm.jobs where firm=f.id; id_:=k;
    for e in select value from jsonb_array_elements(s.staff) loop if k>=cap then continue; end if; k:=k+1;
      insert into gm.jobs(npc,stats,trait,firm,wage,ends,month,luck) values(e->>'name',e->'stats',e->>'trait',f.id,(e->>'wage')::bigint,gm.day()+999,gm.day(),gm.new_luck(gm.fit(e->'stats',f.ind),null)); end loop;
    update gm.firms set vault=vault-n+s.vault,equip=gm.pw_eq(equip,s.equip) where id=f.id; perform gm.news('[인수] '||f.name||', '||s.name||'을(를) '||gm.won2(n)||'에 인수했다.'); return gm.ok(s.name||'을(를) 샀어요! 직원 '||(k-id_)||'명이 왔어요.');
  end if;
  select * into m from gm.pw_mergers where id=(p->>'id')::bigint for update; if not found then return gm.fail('없는 협상이에요.'); end if; select * into t from gm.firms where id=m.tfirm; ow:=gm.pw_boss(m);
  side:=case when t.owner=me then 'sell' when ow=me then 'buy' end; if side is null then return gm.fail('내 협상이 아니에요.'); end if; if m.state<>'open' or m.expires<=now() then return gm.fail('이미 끝난 협상이에요.'); end if; ot:=case side when 'sell' then ow else t.owner end;
  if a='reject' then update gm.pw_mergers set state='no',at=now() where id=m.id; perform gm.note(ot,'deal',nm||'이(가) 인수 협상을 끝냈어요.','merge'); return gm.ok('협상을 끝냈어요.');
  elsif a='say' then if b='' then return gm.fail('할 말을 적어 주세요.'); end if; update gm.pw_mergers set msgs=gm.pw_line(msgs,nm,b) where id=m.id; perform gm.note(ot,'deal',nm||': '||b,'merge:'||m.id); return gm.ok();
  elsif m.turn<>side then return gm.fail('상대가 답할 차례예요.');
  elsif a='accept' then r:=gm.pw_merge_do(m.id,side='buy' or coalesce((p->>'stay')::boolean,false)); return r;
  elsif a='counter' then
    if n is null or n<100000 or n>gm.firm_value(t.id)*5 then return gm.fail('10만원부터 '||gm.won2(gm.firm_value(t.id)*5)||'까지 부를 수 있어요.'); end if;
    if side='buy' then if m.bfirm is not null and (select vault from gm.firms where id=m.bfirm)<n then return gm.fail('회사 금고에 '||gm.won2(n)||'이 있어야 해요.'); elsif m.bfirm is null and gm.free_cash(me)<n then return gm.fail('현금 '||gm.won2(n)||'이 있어야 해요.'); end if; end if;
    r:=gm.pw_line(m.msgs,nm,case when b='' then gm.won2(n)||case when w>0 then ', 내 월급 '||gm.won2(w) else '' end||case side when 'sell' then '은 받아야겠어요.' else ', 어떠세요?' end else b end);
    if m.buyer is null then -- NPC 회사는 바로 답한다
      w:=least(w,gm.co_wage((select q from gm.companies q where q.id=m.bcid))*2);
      if n<=m.lim then update gm.pw_mergers set price=n,wage=w,round=round+1,msgs=gm.pw_line(r,gm.pw_mname(m),'좋습니다. 그 값에 하시죠. 도장만 찍으면 됩니다.') where id=m.id; return gm.ok('받아들였어요. 수락하면 팔려요.');
      elsif m.round>=4 or n>m.lim*1.8 then update gm.pw_mergers set state='no',msgs=gm.pw_line(r,gm.pw_mname(m),'그 값이면 저희는 빠지겠습니다.') where id=m.id; return gm.ok(gm.pw_mname(m)||'이(가) 협상을 끝냈어요.');
      else n:=((m.price+m.lim)/2)/10000*10000; update gm.pw_mergers set price=greatest(price,n),wage=w,round=round+1,msgs=gm.pw_line(r,gm.pw_mname(m),gm.won2(n)||'까지는 됩니다.') where id=m.id; return gm.ok('수정안이 왔어요.'); end if;
    end if;
    update gm.pw_mergers set price=n,wage=w,round=round+1,turn=case side when 'buy' then 'sell' else 'buy' end,msgs=r where id=m.id; perform gm.note(ot,'deal',nm||'이(가) '||t.name||' 값을 '||gm.won2(n)||'으로 다시 불렀어요.','merge:'||m.id); return gm.ok('수정안을 보냈어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.pw_small_new() returns void language plpgsql set search_path='' as $$
declare i gm.inds; st jsonb:='[]'; q int; s jsonb; k int; pw numeric; tot numeric:=0; e int:=1+floor(random()*4)::int; v bigint; a bigint;
begin
  select * into i from gm.inds order by random()*(1+3*(exists(select 1 from gm.firms where ind=gm.inds.id and not closed and owner is not null))::int) desc limit 1;
  for k in 1..2+floor(random()*3)::int loop q:=4+floor(random()*5)::int; s:=jsonb_build_object('dev',floor(random()*3),'sales',floor(random()*3),'craft',floor(random()*3),'num',floor(random()*3),'talk',floor(random()*3),'body',floor(random()*3))||jsonb_build_object(i.s1,q,i.s2,greatest(1,q-floor(random()*4)::int)); pw:=gm.power(s,i.id); tot:=tot+pw;
    st:=st||jsonb_build_array(jsonb_build_object('name',(array['김','이','박','최','정','강','조','윤'])[1+floor(random()*8)::int]||(array['영호','순자','동수','미경','재훈','은지','성민','혜진'])[1+floor(random()*8)::int],'stats',s,'power',pw,'trait',(array['베테랑','손이 빠름','단골이 많음','묵묵한 일꾼'])[1+floor(random()*4)::int],'wage',(round(pw*gm.unit(i.id)*14400*(0.4+random()*0.25)/10000)*10000)::bigint)); end loop;
  v:=(random()*3000000)::bigint/10000*10000; a:=(round((v+e*600000+tot*gm.unit(i.id)*14400*1.6)/100000)*100000)::bigint;
  insert into gm.pw_smalls(name,ind,equip,vault,staff,ask,floor_,closes,say) values((array['동네','푸른','한마음','제일','새롬','우직한','번개','옛날'])[1+floor(random()*8)::int]||' '||split_part(split_part(i.name,'·',1),' ',1),i.id,e,v,st,a,(a*(72+floor(random()*20)::int)/1000000)*10000,now()+(12+random()*14)*interval '1 minute','제가 은퇴할 때가 됐습니다. 좋은 분께 넘기고 싶어요.');
end $$;
create function gm.pw_merge_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare f gm.firms; c text; v numeric; id_ bigint; n bigint; m gm.pw_mergers;
begin
  for m in update gm.pw_mergers set state='gone' where state='open' and expires<=now() returning * loop perform gm.note(gm.pw_boss(m),'deal','인수 협상이 시간이 지나 끝났어요.','merge'); end loop;
  update gm.pw_smalls set state='gone' where state='open' and closes<=now();
  if (select count(*) from gm.pw_smalls where state='open')<2 and random()<least(dt,60)/200 then perform gm.pw_small_new(); end if;
  -- NPC 상장사의 인수 제안: 흑자인 비상장 유저 회사에 세 시간에 한 번꼴
  for f in select * from gm.firms g where cid is null and not closed and owner is not null and good_months>=1 and created_at<now()-interval '4 hours' and random()<least(dt,60)/10800 and gm.pw_on(owner) and not exists(select 1 from gm.pw_mergers where tfirm=g.id and (state='open' or at>now()-interval '3 hours')) loop
    select q.id into c from gm.companies q where kind='stock' and sector<>'user' and ceo is null order by (gm.co_ind(q)=f.ind) desc,random() limit 1;
    select f.vault+f.deposit+f.equip*300000+greatest(0,rev-cost)*14400*3 into v from gm.firm_rate(f.id); n:=(v*(0.75+random()*0.25)/100000)::bigint*100000; if c is null or n<1000000 then continue; end if;
    insert into gm.pw_mergers(bcid,tfirm,price,wage,lim,turn,expires,msgs) values(c,f.id,n,gm.co_wage((select q from gm.companies q where q.id=c)),(v*(1.05+random()*0.35))::bigint,'sell',now()+interval '30 minutes',gm.pw_line('[]',(select name from gm.companies where id=c),'회사를 눈여겨봤습니다. '||gm.won2(n)||'에 저희와 합치시죠.')) returning id into id_;
    perform gm.note(f.owner,'deal',(select name from gm.companies where id=c)||'이(가) '||f.name||'을(를) '||gm.won2(n)||'에 사고 싶대요.','merge:'||id_);
  end loop;
  if random()<0.01 then delete from gm.pw_mergers where state<>'open' and at<now()-interval '1 day'; delete from gm.pw_smalls where state<>'open' and closes<now()-interval '1 hour'; end if;
end $$;

create function gm.pw_firm_tiny(f gm.firms) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',f.id,'name',f.name,'ind',f.ind,'ind_name',i.name,'owner',gm.pname(f.owner),'online',gm.pw_on(f.owner),'staff',r.heads,'equip',f.equip,'rev',round(r.rev),'net',round(r.rev-r.cost),'value',trunc(gm.firm_value(f.id)),'office',f.office,'listed',f.cid is not null) from gm.inds i,gm.firm_rate(f.id) r where i.id=f.ind $$;
create function gm.view_merge(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare f gm.firms:=gm.my_firm(me); m gm.pw_mergers; t gm.firms; b gm.firms; side text;
begin
  if coalesce(arg,'')<>'' then
    select * into m from gm.pw_mergers where id=arg::bigint; select * into t from gm.firms where id=m.tfirm; if m.id is null or (t.owner is distinct from me and gm.pw_boss(m) is distinct from me) then return jsonb_build_object('gone',true); end if; select * into b from gm.firms where id=m.bfirm; side:=case when t.owner=me then 'sell' else 'buy' end;
    return jsonb_build_object('deal',jsonb_build_object('id',m.id,'side',side,'turn',m.turn,'mine',m.turn=side,'state',m.state,'price',m.price,'wage',m.wage,'round',m.round,'left',gm.secs(m.expires),'msgs',m.msgs,'npc',m.buyer is null,'buyer',gm.pw_mname(m),'boss',coalesce(gm.pname(gm.pw_boss(m)),'인수팀'),'have',case when side='buy' then coalesce(b.vault,gm.free_cash(me)) end,'my_pct',(select round(100.0*qty/t.total,1) from gm.stakes where firm=t.id and pid=me),'new_equip',gm.pw_eq(b.equip,t.equip)),'t',gm.pw_firm_tiny(t)||jsonb_build_object('vault',t.vault+t.deposit),'b',case when b.id is not null then gm.pw_firm_tiny(b) else (select jsonb_build_object('name',q.name,'ind',gm.co_ind(q),'ind_name',(select name from gm.inds where id=gm.co_ind(q)),'npc',true) from gm.companies q where id=m.bcid) end);
  end if;
  return jsonb_build_object('me',case when f.id is not null then gm.pw_firm_tiny(f)||jsonb_build_object('vault',f.vault,'cap',(select cap from gm.office_t(f.office))) end,'npc_cos',coalesce((select jsonb_agg(jsonb_build_object('cid',id,'name',name)) from gm.companies q where ceo=me and sector<>'user'),'[]'),'free',gm.free_cash(me),
    'deals',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'t',(select name from gm.firms where id=q.tfirm),'b',gm.pw_mname(q),'sell',g.owner=me,'mine',(q.turn='sell')=(g.owner=me),'price',q.price,'left',gm.secs(q.expires)) order by q.id desc) from gm.pw_mergers q join gm.firms g on g.id=q.tfirm where q.state='open' and (g.owner=me or gm.pw_boss(q)=me)),'[]'),
    'targets',coalesce((select jsonb_agg(gm.pw_firm_tiny(g) order by g.id) from (select * from gm.firms where cid is null and not closed and owner is not null and owner<>me order by acc_at desc limit 12) g),'[]'),
    'smalls',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',q.name,'ind',q.ind,'ind_name',i.name,'equip',q.equip,'vault',q.vault,'ask',q.ask,'say',q.say,'tries',coalesce((q.tries->>(f.id::text))::int,0),'left',gm.secs(q.closes),'staff',(select jsonb_agg(jsonb_build_object('name',e->>'name','trait',e->>'trait','stats',e->'stats','power',round(gm.power(e->'stats',coalesce(f.ind,q.ind)),1),'wage',(e->>'wage')::bigint)) from jsonb_array_elements(q.staff) e)) order by q.closes) from gm.pw_smalls q join gm.inds i on i.id=q.ind where q.state='open' and q.closes>now()),'[]'));
end $$;
create function gm.pw_merge_events(me bigint) returns jsonb language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind','deal','title',case when g.owner=me then gm.pw_mname(q)||'의 인수 제안 · ' else g.name||' 인수 협상 · ' end||gm.won2(q.price),'left',-1,'link','merge:'||q.id)),'[]') from gm.pw_mergers q join gm.firms g on g.id=q.tfirm where q.state='open' and ((q.turn='sell' and g.owner=me) or (q.turn='buy' and gm.pw_boss(q)=me)) $$;
create function gm.pw_merge_close(f bigint) returns void language sql set search_path='' as $$ update gm.pw_mergers set state='gone' where state='open' and (tfirm=f or bfirm=f) $$;
create function gm.pw_merge_reborn(p bigint) returns void language sql set search_path='' as $$ update gm.pw_mergers set state='gone' where state='open' and (buyer=p or tfirm in(select id from gm.firms where owner=p) or bfirm in(select id from gm.firms where owner=p)) $$;
select gm.pw_hook('act','merge','do_merge'),gm.pw_hook('view','merge','view_merge'),gm.pw_hook('tick','merge','pw_merge_tick'),gm.pw_hook('events','merge','pw_merge_events',11),gm.pw_hook('firm_close','merge','pw_merge_close'),gm.pw_hook('reborn','merge','pw_merge_reborn');

-- 3. 자사주·증자 (상장한 유저 회사) ------------------------------------------
create table gm.pw_caps(id bigint generated always as identity primary key, cid text not null references gm.companies, kind text not null check(kind in('buy','burn','rights','bonus')), qty int not null, amount bigint not null default 0, day bigint not null, at timestamptz not null default now());
create index on gm.pw_caps(cid,day);
create table gm.pw_rights(id bigint generated always as identity primary key, cid text not null references gm.companies, price int not null check(price>0), disc int not null, qty int not null check(qty>0), snap jsonb not null, stotal int not null, closes timestamptz not null, state text not null default 'open', sold int not null default 0);
create index on gm.pw_rights(state,closes);
create table gm.pw_rsubs(rid bigint references gm.pw_rights on delete cascade, pid bigint references gm.players on delete cascade, qty int not null check(qty>0), paid bigint not null, primary key(rid,pid)); create index on gm.pw_rsubs(pid);

create function gm.pw_burn(c text,n int) returns void language plpgsql set search_path='' as $$ -- 자사주 소각. 발행 주식이 줄어 한 주의 값이 오른다
declare t int; begin
  select total into t from gm.companies where id=c; update gm.holdings set qty=qty-n where cid=c and pid=gm.pw_tr();
  update gm.companies set total=total-n,base=base*t/(t-n),fair=fair*t/(t-n) where id=c; update gm.firms set total=total-n where cid=c;
  insert into gm.pw_caps(cid,kind,qty,day) values(c,'burn',n,gm.day());
end $$;

create function gm.do_capital(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; f gm.firms:=gm.my_firm(me); c gm.companies; q int:=(p->>'qty')::int; px int; tr bigint:=gm.pw_tr(); c0 bigint; used bigint; r int; k int; got int; ent int; g gm.pw_rights; n bigint; lim int; pc int; i int; tk int; op int; ha bigint;
begin
  if a='sub' then
    select * into g from gm.pw_rights where id=(p->>'id')::bigint and state='open' for update; if not found or g.closes<=now() then return gm.fail('청약이 끝났어요.'); end if; if q is null or q<1 or q>g.qty then return gm.fail('1주부터 '||gm.won(g.qty)||'주까지예요.'); end if;
    if exists(select 1 from gm.pw_rsubs where rid=g.id and pid=me) then return gm.fail('이미 청약했어요.'); end if; if exists(select 1 from gm.holdings where cid=g.cid and pid=me and short_qty>0) then return gm.fail('공매도한 주식을 먼저 갚아 주세요.'); end if;
    n:=g.price::bigint*q; if gm.free_cash(me)<n then return gm.fail(gm.won2(n)||'이 필요해요.'); end if; perform gm.pay(me,-n,'유상증자 청약'); insert into gm.pw_rsubs values(g.id,me,q,n);
    return gm.ok('청약했어요. 못 받은 몫은 돈으로 돌아와요.');
  end if;
  if f.id is null or f.cid is null then return gm.fail('상장한 내 회사가 있어야 해요.'); end if; perform gm.firm_tick(f.id); select * into f from gm.firms where id=f.id; select * into c from gm.companies where id=f.cid;
  if a='buyback' then
    lim:=c.total*5/100-coalesce((select sum(qty) from gm.pw_caps where cid=c.id and kind='buy' and day=gm.day()),0)::int; if q is null or q<1 or q>lim then return gm.fail('자사주는 한 달에 전체의 5%까지, 지금은 '||gm.won(greatest(0,lim))||'주 살 수 있어요.'); end if;
    px:=least((c.last_price/c.tick+3)*c.tick,floor(c.ref_price*1.3/c.tick)::int*c.tick); if f.vault<px::bigint*q then return gm.fail('회사 금고에 '||gm.won2(px::bigint*q)||'이 필요해요.'); end if;
    select cash into c0 from gm.players where id=tr; r:=gm.match(tr,c.id,'buy',px,q,'cash');
    if r>0 then k:=least(r,gm.free_shares(3,c.id)); if k>0 then perform gm.settle(c.id,tr,'cash',3,'cash',px,k); r:=r-k; end if; end if;
    got:=q-r; select c0-cash into used from gm.players where id=tr; update gm.players set cash=c0 where id=tr; delete from gm.ledger where pid=tr; if got<=0 then return gm.fail('지금 시장에 팔려는 주식이 없어요.'); end if;
    update gm.firms set vault=vault-used where id=f.id; insert into gm.pw_caps(cid,kind,qty,amount,day) values(c.id,'buy',got,used,gm.day()); update gm.companies set fair=fair*(1+least(0.05,got::numeric/c.total)),base=base*(1+least(0.03,got::numeric/c.total*0.6)) where id=c.id;
    perform gm.news('[자사주] '||f.name||', 자사주 '||gm.won(got)||'주 매입. '||gm.won2(used)||' 투입.'); return gm.ok(gm.won(got)||'주를 '||gm.won2(used)||'에 샀어요.');
  elsif a='burn' then
    k:=gm.pw_share(c.id,tr)-coalesce((select sum(qty) from gm.pw_knights where cid=c.id and src='own' and state='open'),0)::int; if q is null or q<1 or q>k then return gm.fail('없앨 수 있는 자사주는 '||gm.won(greatest(0,k))||'주예요.'); end if; if c.total-q<1000 then return gm.fail('주식이 너무 적어져요.'); end if;
    perform gm.pw_burn(c.id,q); perform gm.pw_kept(c.id,'buyback',100.0*q/c.total); insert into gm.notes(pid,kind,body,link) select h.pid,'deal',gm.josa(f.name||'이(가) 자사주 '||gm.won(q)||'주를 없앴어요. 내 지분이 저절로 커졌어요.'),'stock:'||c.id from gm.holdings h join gm.players z on z.id=h.pid where h.cid=c.id and h.qty>0 and not z.npc and h.pid<>me;
    perform gm.news('[소각] '||f.name||', 자사주 '||gm.won(q)||'주 소각. 주주 가치가 올랐다.'); return gm.ok(gm.won(q)||'주를 없앴어요. 남은 주식의 값어치가 올라요.');
  elsif a in('rights','bonus') then
    if exists(select 1 from gm.pw_rights where cid=c.id and state='open') then return gm.fail('유상증자 청약이 진행 중이에요.'); end if;
    if exists(select 1 from gm.pw_caps where cid=c.id and kind=a and day>gm.day()-case a when 'rights' then 1 else 3 end) then return gm.fail(case a when 'rights' then '유상증자는 한 달에 한 번이에요.' else '무상증자는 석 달에 한 번이에요.' end); end if;
    if a='rights' then
      pc:=(p->>'disc')::int; if pc is null or pc not between 10 and 30 then return gm.fail('할인은 10%부터 30%까지예요.'); end if; if q is null or q<c.total/50 or q>c.total*3/10 then return gm.fail(gm.won(greatest(1,c.total/50))||'주부터 '||gm.won(c.total*3/10)||'주까지 낼 수 있어요.'); end if; if c.total>20000000 then return gm.fail('주식이 이미 너무 많아요.'); end if;
      px:=greatest(1,c.last_price::bigint*(100-pc)/100)::int; insert into gm.pw_rights(cid,price,disc,qty,snap,stotal,closes) values(c.id,px,pc,q,(select jsonb_object_agg(pid,qty) from gm.holdings where cid=c.id and qty>0 and pid<>tr),c.total-gm.pw_share(c.id,tr),now()+interval '3 minutes') returning id into n;
      insert into gm.pw_caps(cid,kind,qty,day) values(c.id,'rights',q,gm.day()); update gm.companies set fair=fair*(1-least(0.08,q::numeric/c.total*pc/100*1.5)) where id=c.id;
      insert into gm.notes(pid,kind,body,link) select z.id,'deal',gm.josa(f.name||'이(가) 새 주식을 '||pc||'% 싸게 '||gm.won(px)||'원에 내놨어요. 3분 동안, 주주가 먼저 받아요!'),'capital:'||n from gm.players z where not z.npc and z.id<>me and (exists(select 1 from gm.holdings where cid=c.id and pid=z.id and qty>0) or gm.pw_on(z.id));
      perform gm.news('[유상증자] '||f.name||', 새 주식 '||gm.won(q)||'주를 주당 '||gm.won(px)||'원에 발행. 청약 3분.'); return gm.ok('청약을 열었어요. 3분 뒤에 돈이 금고로 들어와요.');
    end if;
    if c.last_price<200 then return gm.fail('주가가 200원은 넘어야 나눌 수 있어요.'); end if; if c.total>10000000 then return gm.fail('주식이 이미 너무 많아요.'); end if;
    if exists(select 1 from gm.votes where cid=c.id and not closed) or exists(select 1 from gm.pw_tenders where cid=c.id and state='open') then return gm.fail('표결이나 공개매수가 끝난 뒤에 할 수 있어요.'); end if;
    -- 1:1 무상증자. 주식은 두 배, 값은 절반. 걸린 주문은 모두 거둔다. 공매도 수량도 두 배가 되어 빚의 크기는 같다
    delete from gm.orders where cid=c.id; update gm.pw_knights set state='gone' where cid=c.id and state='open'; op:=c.last_price; tk:=gm.ptick(op/2.0); px:=greatest(tk,round(op/2.0/tk)::int*tk);
    update gm.holdings set qty=qty*2,short_qty=short_qty*2 where cid=c.id;
    update gm.companies set total=total*2,last_price=px,ref_price=greatest(tk,(ref_price/2/tk)*tk),high=greatest(px,high/2),low=greatest(1,least(px,low/2)),prev=greatest(1,prev/2),qmid=0,tick=tk,fair=fair/2,base=base/2 where id=c.id; update gm.firms set total=total*2 where id=f.id;
    update gm.candles set o=greatest(1,o/2),h=greatest(1,h/2),l=greatest(1,l/2),c=greatest(1,gm.candles.c/2) where cid=c.id; update gm.trades set price=greatest(1,price/2) where cid=c.id; perform gm.pw_split(f.id,c.id);
    insert into gm.pw_caps(cid,kind,qty,day) values(c.id,'bonus',c.total,gm.day()); insert into gm.notes(pid,kind,body,link) select h.pid,'deal',gm.josa(f.name||' 무상증자! 주식이 두 배가 되고 값은 절반이 됐어요.'),'stock:'||c.id from gm.holdings h join gm.players z on z.id=h.pid where h.cid=c.id and h.qty>0 and not z.npc and h.pid<>me;
    perform gm.news('[무상증자] '||f.name||', 한 주당 한 주를 공짜로 나눠 줬다. 주가는 '||gm.won(px)||'원으로 조정.'); return gm.ok('주식이 두 배가 됐어요. 주가는 '||gm.won(px)||'원으로 맞췄어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.pw_ent(g gm.pw_rights,p bigint) returns int language sql stable set search_path='' as $$ select floor(g.qty::numeric*coalesce((g.snap->>(p::text))::int,0)/greatest(1,g.stotal))::int $$; -- 주주 몫
create function gm.pw_rights_close(rid_ bigint) returns void language plpgsql set search_path='' as $$
declare g gm.pw_rights; s record; c gm.companies; lf int; ex bigint; e int; x int; npc_ int; sold int:=0; m jsonb:='{}'; q2 bigint; tot int; money bigint;
begin
  select * into g from gm.pw_rights where id=rid_ and state='open' for update; if not found then return; end if; select * into c from gm.companies where id=g.cid; lf:=g.qty;
  -- 주주는 자기 몫을 먼저 받고, 남은 주식은 더 신청한 만큼 나눈다. 그래도 남으면 일반 주주가 할인만큼 사 간다
  for s in select * from gm.pw_rsubs where rid=g.id loop e:=least(s.qty,gm.pw_ent(g,s.pid)); m:=m||jsonb_build_object(s.pid::text,e); lf:=lf-e; end loop;
  npc_:=0; for s in select z.id from gm.players z where z.npc and g.snap ? z.id::text loop npc_:=npc_+gm.pw_ent(g,s.id); end loop; npc_:=least(lf,floor(npc_*(0.3+g.disc*0.02))::int); lf:=lf-npc_;
  select coalesce(sum(qty-(m->>(pid::text))::int),0) into ex from gm.pw_rsubs where rid=g.id; tot:=lf;
  for s in select * from gm.pw_rsubs where rid=g.id loop e:=(m->>(s.pid::text))::int; x:=case when ex<=tot then s.qty-e else floor((s.qty-e)::numeric*tot/ex)::int end; e:=e+x; lf:=lf-x;
    if e>0 then perform gm.pw_issue(g.cid,s.pid,e); sold:=sold+e; end if; if s.paid>e::bigint*g.price then perform gm.pay(s.pid,s.paid-e::bigint*g.price,'증자 청약금 환불'); end if; perform gm.note(s.pid,'deal',c.name||' 새 주식 '||gm.won(e)||'주를 받았어요.','stock:'||g.cid); end loop;
  npc_:=npc_+floor(lf*(0.2+g.disc*0.02))::int; if npc_>0 then perform gm.pw_issue(g.cid,2,npc_/2); perform gm.pw_issue(g.cid,3,npc_-npc_/2); sold:=sold+npc_; end if;
  money:=sold::bigint*g.price*97/100; update gm.firms set vault=vault+money where cid=g.cid;
  update gm.pw_rights r set state='done',sold=(select total from gm.companies where id=g.cid)-c.total where r.id=g.id;
  if sold>0 then update gm.companies set base=base*(c.total::numeric*c.last_price+sold::numeric*g.price)/((c.total+sold)::numeric*c.last_price),fair=fair*(c.total::numeric*c.last_price+sold::numeric*g.price)/((c.total+sold)::numeric*c.last_price) where id=g.cid; end if;
  perform gm.note(c.ceo,'deal','유상증자가 끝났어요. '||gm.won(sold)||'주가 팔려 '||gm.won2(money)||'이(가) 금고에 들어왔어요.','capital'); perform gm.news('[유상증자] '||c.name||', '||gm.won(sold)||'주 발행 마감. '||gm.won2(money)||' 조달.');
end $$;
create function gm.pw_capital_tick(dt numeric) returns void language plpgsql set search_path='' as $$ declare r bigint; begin for r in select id from gm.pw_rights where state='open' and closes<=now() loop perform gm.pw_rights_close(r); end loop; end $$;

create function gm.view_capital(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare f gm.firms:=gm.my_firm(me); c gm.companies;
begin
  select * into c from gm.companies where id=f.cid;
  return jsonb_build_object('free',greatest(0,gm.free_cash(me)),'firm',case when f.id is not null then jsonb_build_object('name',f.name,'ind',f.ind,'cid',f.cid,'vault',f.vault,'last',c.last_price,'ref',c.ref_price,'total',f.total,'mine',gm.pw_share(c.id,me),'treasury',gm.pw_share(c.id,gm.pw_tr()),'half',f.total/2+1,
      'buy_left',greatest(0,c.total*5/100-coalesce((select sum(qty) from gm.pw_caps where cid=c.id and kind='buy' and day=gm.day()),0)),'rights_ok',not exists(select 1 from gm.pw_caps where cid=c.id and kind='rights' and day>gm.day()-1),'bonus_ok',not exists(select 1 from gm.pw_caps where cid=c.id and kind='bonus' and day>gm.day()-3)) end,'month_left',gm.month_left(),
    'live',coalesce((select jsonb_agg(jsonb_build_object('id',g.id,'cid',g.cid,'name',q.name,'last',q.last_price,'price',g.price,'disc',g.disc,'qty',g.qty,'left',gm.secs(g.closes),'ent',gm.pw_ent(g,me),'subs',(select coalesce(sum(qty),0) from gm.pw_rsubs where rid=g.id),'sub',(select qty from gm.pw_rsubs where rid=g.id and pid=me),'mine',q.ceo is not null and q.ceo=me) order by g.closes) from gm.pw_rights g join gm.companies q on q.id=g.cid where g.state='open'),'[]'),
    'log',coalesce((select jsonb_agg(jsonb_build_object('kind',kind,'qty',qty,'amount',amount,'ago',floor(extract(epoch from now()-at))::int) order by id desc) from (select * from gm.pw_caps where cid=c.id order by id desc limit 6) z),'[]'));
end $$;
create function gm.pw_capital_worth(p bigint) returns bigint language sql stable set search_path='' as $$ select coalesce(sum(s.paid),0)::bigint from gm.pw_rsubs s join gm.pw_rights g on g.id=s.rid where s.pid=p and g.state='open' $$;
create function gm.pw_capital_events(me bigint) returns jsonb language sql stable set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('kind','deal','title',c.name||' 새 주식 '||g.disc||'% 할인 · 주당 '||gm.won(g.price)||'원','left',gm.secs(g.closes),'link','capital:'||g.id)),'[]') from gm.pw_rights g join gm.companies c on c.id=g.cid where g.state='open' $$;
create function gm.pw_capital_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.pw_rsubs s using gm.pw_rights g where g.id=s.rid and g.state='open' and s.pid=p $$;
-- 배당에서 자사주 몫은 회사 돈이므로 따로 주지 않는다
select pg_temp.patch('gm.do_firm(bigint,jsonb)','h.pid not in(2,3) loop','h.pid not in(2,3,gm.pw_tr()) loop');
select gm.pw_hook('act','capital','do_capital'),gm.pw_hook('view','capital','view_capital'),gm.pw_hook('tick','capital','pw_capital_tick'),gm.pw_hook('worth','capital','pw_capital_worth'),gm.pw_hook('events','capital','pw_capital_events',12),gm.pw_hook('reborn','capital','pw_capital_reborn');

-- 4. 노조 -------------------------------------------------------------
-- 유저 회사는 gm.jobs의 직원으로, NPC 상장사는 동료 20명(npc_in이 가입한 수)과 유저 직원으로 센다
create table gm.pw_unions(id bigint generated always as identity primary key, firm bigint unique references gm.firms on delete cascade, cid text unique references gm.companies, leader bigint references gm.players on delete set null, formed boolean not null default false, npc_in int not null default 0 check(npc_in between 0 and 20), fund bigint not null default 0 check(fund>=0), next_at timestamptz not null default now(), at timestamptz not null default now(), check((firm is null)<>(cid is null)));
create table gm.pw_umem(uid bigint not null references gm.pw_unions on delete cascade, job bigint primary key references gm.jobs on delete cascade, at timestamptz not null default now()); create index on gm.pw_umem(uid);
create table gm.pw_dues(uid bigint references gm.pw_unions on delete cascade, pid bigint references gm.players on delete cascade, paid bigint not null default 0, talk_at timestamptz, primary key(uid,pid)); create index on gm.pw_dues(pid);
-- 요구 한 건. talk: 답을 기다림, strike: 파업 중
create table gm.pw_demands(id bigint generated always as identity primary key, uid bigint not null references gm.pw_unions on delete cascade, pct int not null, offer int, turn text not null default 'boss' check(turn in('boss','union')), state text not null default 'talk', scab boolean not null default false, reply_at timestamptz, crew int not null default 0, at timestamptz not null default now(), ends timestamptz not null, paid bigint not null default 0, note text not null default '');
create unique index on gm.pw_demands(uid) where state in('talk','strike');

create function gm.pw_ustat(u gm.pw_unions,out mem int,out tot int) language sql stable set search_path='' as $$
  select case when u.firm is not null then (select count(*) from gm.pw_umem where uid=u.id)::int else u.npc_in+(select count(*) from gm.pw_umem where uid=u.id)::int end, case when u.firm is not null then (select count(*) from gm.jobs where firm=u.firm)::int else 20+(select count(*) from gm.jobs where cid=u.cid)::int end $$;
create function gm.pw_ustrike(j bigint) returns boolean language sql stable set search_path='' as $$ select exists(select 1 from gm.pw_umem m join gm.pw_demands d on d.uid=m.uid where m.job=j and d.state='strike') $$;
create function gm.pw_uname(u gm.pw_unions) returns text language sql stable set search_path='' as $$ select coalesce((select name from gm.firms where id=u.firm),(select name from gm.companies where id=u.cid)) $$;
create function gm.pw_uboss(u gm.pw_unions) returns bigint language sql stable set search_path='' as $$ select coalesce((select owner from gm.firms where id=u.firm),(select c.ceo from gm.companies c join gm.players p on p.id=c.ceo where c.id=u.cid and not p.npc)) $$;
create function gm.pw_utell(u bigint,b text,skip bigint default null) returns void language sql set search_path='' as $$ insert into gm.notes(pid,kind,body,link) select j.pid,'union',gm.josa(b),'union' from gm.pw_umem m join gm.jobs j on j.id=m.job where m.uid=u and j.pid is not null and j.pid is distinct from skip $$;
-- 파업한 사람은 일하지 않은 만큼 급여가 없다. 있던 job_pay는 job_raw로 이름만 바꾸고 그대로 쓴다
alter function gm.job_pay(gm.jobs) rename to job_raw;
create function gm.job_pay(j gm.jobs) returns numeric language sql stable set search_path='' as $$ select case when gm.pw_ustrike(j.id) then 0 else gm.job_raw(j) end $$;

create function gm.pw_uform(u bigint) returns void language plpgsql set search_path='' as $$ -- 과반이 되면 결성, 무너지면 다시 모으는 중
declare x gm.pw_unions; m int; t int;
begin
  select * into x from gm.pw_unions where id=u; if not found then return; end if; select mem,tot into m,t from gm.pw_ustat(x);
  if m*2>t and not x.formed then update gm.pw_unions set formed=true where id=u; perform gm.pw_utell(u,gm.pw_uname(x)||' 노조가 결성됐어요! 이제 임금 인상을 요구할 수 있어요.'); perform gm.note(gm.pw_uboss(x),'union',gm.pw_uname(x)||'에 노조가 생겼어요. '||m||'명이 뭉쳤어요.','union'); perform gm.news('[노조] '||gm.pw_uname(x)||' 노조 결성. 직원 '||t||'명 가운데 '||m||'명 가입.');
  elsif m*2<=t and x.formed and not exists(select 1 from gm.pw_demands where uid=u and state in('talk','strike')) then update gm.pw_unions set formed=false where id=u; end if;
end $$;
create function gm.pw_uraise(u gm.pw_unions,pct int) returns void language plpgsql set search_path='' as $$ -- 조합원 임금을 올린다
begin
  if u.cid is not null then update gm.jobs j set wage=greatest(j.wage,least((round(j.wage*(100+pct)/100.0/10000)*10000)::bigint,(select gm.co_wage(c)*3 from gm.companies c where c.id=u.cid))) where j.id in(select job from gm.pw_umem where uid=u.id);
  else update gm.jobs j set wage=least(1000000000,(round(j.wage*(100+pct)/100.0/10000)*10000)::bigint) where j.id in(select job from gm.pw_umem where uid=u.id); end if;
end $$;
create function gm.pw_ustart(d bigint) returns void language plpgsql set search_path='' as $$
declare u gm.pw_unions; x gm.pw_demands; m int; t int;
begin
  select * into x from gm.pw_demands where id=d; select * into u from gm.pw_unions where id=x.uid; select mem,tot into m,t from gm.pw_ustat(u); if u.firm is not null then perform gm.firm_tick(u.firm); end if;
  if m=0 then update gm.pw_demands set state='done',note='파업할 사람이 없었어요.' where id=d; return; end if;
  update gm.pw_demands set state='strike',crew=m,ends=now()+interval '10 minutes',at=now() where id=d; update gm.jobs set acc_at=greatest(acc_at,now()-interval '1 second') where cid=u.cid and pid is not null;
  if u.cid is not null then update gm.companies set fair=fair*0.98,base=base*0.98 where id=u.cid; end if;
  perform gm.pw_utell(u.id,'파업을 시작했어요! 10분을 버티면 요구의 절반이 자동으로 정해져요.'); perform gm.note(gm.pw_uboss(u),'union',gm.pw_uname(u)||' 노조가 파업에 들어갔어요! 매출이 크게 줄어요.','union'); perform gm.news('[파업] '||gm.pw_uname(u)||' 노조 '||m||'명, 임금 '||x.pct||'% 인상 요구하며 파업 돌입.');
end $$;
create function gm.pw_uend(d bigint,gain int,why text) returns void language plpgsql set search_path='' as $$ -- pct만큼 올리고 끝낸다(0이면 빈손)
declare u gm.pw_unions; x gm.pw_demands;
begin
  select * into x from gm.pw_demands where id=d and state in('talk','strike') for update; if not found then return; end if; select * into u from gm.pw_unions where id=x.uid; if u.firm is not null then perform gm.firm_tick(u.firm); else perform gm.job_tick(j.pid) from gm.jobs j join gm.pw_umem m on m.job=j.id where m.uid=u.id and j.pid is not null; end if;
  update gm.pw_demands set state='done',offer=gain,note=why where id=d; if gain>0 then perform gm.pw_uraise(u,gain); end if; update gm.pw_unions set next_at=now()+case when gain>0 then interval '4 hours' else interval '20 minutes' end where id=u.id;
  if u.cid is not null and x.state='strike' then update gm.companies set fair=fair*1.015,base=base*1.015 where id=u.cid; end if;
  perform gm.pw_utell(u.id,why||case when gain>0 then ' 조합원 임금이 '||gain||'% 올랐어요!' else '' end); perform gm.note(gm.pw_uboss(u),'union',why||case when gain>0 then ' 조합원 임금이 '||gain||'% 올라요.' else '' end,'union'); perform gm.news('[노조] '||gm.pw_uname(u)||' '||case when gain>0 then '임금 '||gain||'% 인상으로 타결.' else '노조, 빈손으로 돌아섰다.' end);
end $$;

create function gm.do_union(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; j gm.jobs; u gm.pw_unions; d gm.pw_demands; x gm.players; n int; m int; t int; pc int:=(p->>'pct')::int; amt bigint; k gm.jobs; ch numeric; nm text; f gm.firms; c bigint; cn text;
begin
  select * into x from gm.players where id=me; nm:=x.name;
  if a like 'boss\_%' then
    select * into u from gm.pw_unions where id=(p->>'id')::bigint; if u.id is null or gm.pw_uboss(u) is distinct from me then return gm.fail('우리 회사 노조가 아니에요.'); end if; select * into d from gm.pw_demands where uid=u.id and state in('talk','strike') for update; if not found then return gm.fail('지금은 요구가 없어요.'); end if;
    if a='boss_accept' then n:=case when d.turn='boss' or d.state='strike' then d.pct else d.offer end; perform gm.pw_uend(d.id,n,'대표가 요구를 받아들였어요.'); return gm.ok('임금을 '||n||'% 올리기로 했어요.');
    elsif a='boss_offer' then if pc is null or pc<1 or pc>=d.pct then return gm.fail('1%부터 '||(d.pct-1)||'%까지 부를 수 있어요.'); end if; update gm.pw_demands set offer=pc,turn='union',ends=case when state='talk' then now()+interval '10 minutes' else ends end where id=d.id; perform gm.pw_utell(u.id,'대표가 '||pc||'% 인상을 내놨어요. 받을지 정하세요.'); return gm.ok(pc||'% 인상을 내놨어요.');
    elsif a='boss_reject' then if d.state<>'talk' then return gm.fail('이미 파업 중이에요.'); end if; if d.turn<>'boss' then return gm.fail('노조가 답할 차례예요.'); end if; perform gm.pw_ustart(d.id); return gm.ok('거절했어요. 노조가 파업을 시작했어요.');
    elsif a='boss_scab' then
      if d.state<>'strike' then return gm.fail('파업 중에만 쓸 수 있어요.'); end if; if d.scab then return gm.fail('이미 투입했어요.'); end if; select mem into m from gm.pw_ustat(u); c:=300000*greatest(1,m);
      if u.firm is not null then select * into f from gm.firms where id=u.firm; if f.vault<c then return gm.fail('회사 금고에 '||gm.won2(c)||'이 필요해요.'); end if; perform gm.firm_tick(f.id); update gm.firms set vault=greatest(0,vault-c),rep=greatest(0.6,rep-0.05) where id=f.id; else if gm.free_cash(me)<c then return gm.fail(gm.won2(c)||'이 필요해요.'); end if; perform gm.pay(me,-c,'대체 인력'); end if;
      update gm.pw_demands set scab=true where id=d.id; perform gm.pw_utell(u.id,'회사가 대체 인력을 들였어요. 동료들이 흔들려요!'); perform gm.news('[파업] '||gm.pw_uname(u)||', 대체 인력 투입. 노조 반발.'); return gm.ok('대체 인력을 들였어요. 줄어든 매출이 반쯤 돌아와요.');
    end if; return gm.fail('알 수 없는 요청이에요.');
  end if;
  select * into j from gm.jobs where pid=me; if not found then return gm.fail('회사에 다녀야 노조를 할 수 있어요.'); end if; cn:=coalesce((select name from gm.firms where id=j.firm),(select name from gm.companies where id=j.cid));
  select * into u from gm.pw_unions where firm=j.firm or cid=j.cid;
  if a='join' then
    if u.id is null then insert into gm.pw_unions(firm,cid,leader) values(j.firm,j.cid,me) returning * into u; insert into gm.notes(pid,kind,body,link) select pid,'union',gm.josa(nm||'이(가) '||cn||' 노조를 만들고 있어요. 함께할래요?'),'union' from gm.jobs where (firm=j.firm or cid=j.cid) and pid is not null and pid<>me; end if;
    if exists(select 1 from gm.pw_umem where job=j.id) then return gm.fail('이미 조합원이에요.'); end if; if exists(select 1 from gm.pw_demands where uid=u.id and state='strike') then return gm.fail('파업이 끝난 뒤에 가입할 수 있어요.'); end if;
    insert into gm.pw_umem(uid,job) values(u.id,j.id); insert into gm.pw_dues(uid,pid) values(u.id,me) on conflict do nothing; update gm.pw_unions set leader=coalesce(leader,me) where id=u.id; perform gm.pw_utell(u.id,nm||'이(가) 노조에 들어왔어요.',me); perform gm.pw_uform(u.id); return gm.ok('노조에 들어갔어요. 동료를 설득해 과반을 모으세요.');
  end if;
  if u.id is null or not exists(select 1 from gm.pw_umem where job=j.id) then return gm.fail('먼저 노조에 들어가야 해요.'); end if; select * into d from gm.pw_demands where uid=u.id and state in('talk','strike') for update;
  if a='leave' then if d.state='strike' then return gm.fail('파업 중에는 나갈 수 없어요. 파업을 접을 수는 있어요.'); end if; delete from gm.pw_umem where job=j.id; update gm.pw_unions set leader=(select q.pid from gm.pw_umem z join gm.jobs q on q.id=z.job where z.uid=u.id and q.pid is not null limit 1) where id=u.id and leader=me; perform gm.pw_uform(u.id); return gm.ok('노조에서 나왔어요.');
  elsif a='talk' then
    if exists(select 1 from gm.pw_dues where uid=u.id and pid=me and talk_at>now()-interval '30 seconds') then return gm.fail('30초에 한 번만 설득할 수 있어요.'); end if; insert into gm.pw_dues(uid,pid,talk_at) values(u.id,me,now()) on conflict(uid,pid) do update set talk_at=now();
    ch:=least(0.9,0.35+coalesce((x.stats->>'talk')::numeric,0)*0.04+case when u.formed then 0.1 else 0 end);
    if u.firm is not null then select * into k from gm.jobs q where q.firm=u.firm and q.pid is null and not exists(select 1 from gm.pw_umem where job=q.id) order by random() limit 1; if not found then return gm.fail('설득할 동료가 남지 않았어요. 유저 동료에게는 메신저로 말해 보세요.'); end if;
      -- 능력보다 적게 받을수록 잘 넘어온다
      ch:=least(0.95,ch+case when gm.power(k.stats,(select ind from gm.firms where id=u.firm))*gm.unit((select ind from gm.firms where id=u.firm))*14400*0.55>k.wage then 0.15 else 0 end);
      if random()<ch then insert into gm.pw_umem(uid,job) values(u.id,k.id); perform gm.pw_uform(u.id); return gm.ok(k.npc||'이(가) 노조에 들어왔어요!')||'{"hit":true}'; end if; return gm.ok(k.npc||'은(는) 아직 망설여요. 다시 설득해 보세요.')||'{"hit":false}';
    else if u.npc_in>=20 then return gm.fail('동료가 모두 가입했어요.'); end if; if random()<ch then n:=least(20-u.npc_in,1+floor(random()*3)::int); update gm.pw_unions set npc_in=npc_in+n where id=u.id; perform gm.pw_uform(u.id); return gm.ok('동료 '||n||'명이 들어왔어요!')||'{"hit":true}'; end if; return gm.ok('동료들이 아직 눈치를 봐요.')||'{"hit":false}'; end if;
  elsif a='fund' then amt:=(p->>'amount')::bigint; if amt is null or amt<10000 or amt>1000000000 then return gm.fail('1만원부터 낼 수 있어요.'); end if; if gm.free_cash(me)<amt then return gm.fail('현금이 모자라요.'); end if; perform gm.pay(me,-amt,'파업 기금'); update gm.pw_unions set fund=fund+amt where id=u.id; insert into gm.pw_dues(uid,pid,paid) values(u.id,me,amt) on conflict(uid,pid) do update set paid=gm.pw_dues.paid+amt; perform gm.pw_utell(u.id,nm||'이(가) 파업 기금 '||gm.won2(amt)||'을(를) 냈어요.',me); return gm.ok('기금을 냈어요. 파업 동안 급여의 절반을 대신 줘요.');
  elsif a='demand' then
    if d.id is not null then return gm.fail('이미 요구가 진행 중이에요.'); end if; if not u.formed then return gm.fail('직원 과반이 들어와야 요구할 수 있어요.'); end if; if u.next_at>now() then return gm.fail('다음 요구까지 '||ceil(extract(epoch from u.next_at-now())/60)||'분 남았어요.'); end if;
    n:=case when u.cid is not null then 20 else 50 end; if pc is null or pc<3 or pc>n then return gm.fail('3%부터 '||n||'%까지 요구할 수 있어요.'); end if;
    insert into gm.pw_demands(uid,pct,ends,reply_at) values(u.id,pc,now()+interval '10 minutes',case when gm.pw_uboss(u) is null then now()+(20+random()*40)*interval '1 second' end); perform gm.pw_utell(u.id,nm||'이(가) 임금 '||pc||'% 인상을 요구했어요.',me); perform gm.note(gm.pw_uboss(u),'union',cn||' 노조가 임금 '||pc||'% 인상을 요구해요! 10분 안에 답하지 않으면 파업해요.','union'); perform gm.news('[노조] '||cn||' 노조, 임금 '||pc||'% 인상 요구.'); return gm.ok('임금 '||pc||'% 인상을 요구했어요.');
  elsif a='accept' then if d.id is null or d.offer is null or d.turn<>'union' then return gm.fail('받을 제안이 없어요.'); end if; perform gm.pw_uend(d.id,d.offer,'노조가 '||d.offer||'% 제안을 받아들였어요.'); return gm.ok('합의했어요.');
  elsif a='strike' then if d.id is null or d.state<>'talk' or d.turn<>'union' then return gm.fail('회사 답을 들은 뒤에 파업할 수 있어요.'); end if; perform gm.pw_ustart(d.id); return gm.ok('파업을 시작했어요.');
  elsif a='end' then if d.id is null then return gm.fail('접을 요구가 없어요.'); end if; if u.leader is distinct from me then return gm.fail('위원장만 접을 수 있어요.'); end if; perform gm.pw_uend(d.id,0,'노조가 요구를 접었어요.'); return gm.ok('요구를 접었어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.pw_union_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare d gm.pw_demands; u gm.pw_unions; m int; t int; sp numeric; n int; need numeric; s record; sc numeric; g numeric; k bigint; q int;
begin
  for d in select * from gm.pw_demands where state in('talk','strike') loop
    select * into u from gm.pw_unions where id=d.uid; select mem,tot into m,t from gm.pw_ustat(u);
    if d.state='talk' then
      if gm.pw_uboss(u) is null and d.turn='boss' and coalesce(d.reply_at,d.at+interval '30 seconds')<=now() then -- NPC 회사의 답
        sc:=0.55*m/greatest(1,t)+least(0.15,u.fund/20000000.0)+random()*0.3-d.pct*0.03;
        if sc>0.15 then perform gm.pw_uend(d.id,d.pct,'회사가 요구를 받아들였어요.'); elsif sc>-0.15 and d.pct>=4 then update gm.pw_demands set offer=greatest(1,round(d.pct*0.5))::int,turn='union',ends=now()+interval '10 minutes' where id=d.id; perform gm.pw_utell(u.id,'회사가 '||greatest(1,round(d.pct*0.5))||'% 인상을 내놨어요. 받을지 파업할지 정하세요.'); else perform gm.pw_ustart(d.id); end if;
      elsif d.ends<=now() then if d.turn='boss' then perform gm.pw_ustart(d.id); else perform gm.pw_uend(d.id,0,'노조가 답하지 않아 요구가 흐지부지됐어요.'); end if; end if; continue;
    end if;
    sp:=gm.pw_span(d.at,d.ends,dt); need:=0; -- 기금이 급여의 절반을 준다
    if u.fund>0 and sp>0 then
      if u.firm is not null then select coalesce(sum(j.wage),0)/14400.0*0.5*sp into need from gm.pw_umem z join gm.jobs j on j.id=z.job where z.uid=u.id; else need:=(u.npc_in*(select gm.co_wage(c) from gm.companies c where c.id=u.cid)*0.1+coalesce((select sum(j.wage) from gm.pw_umem z join gm.jobs j on j.id=z.job where z.uid=u.id),0))/14400.0*0.5*sp; end if;
      g:=least(1,u.fund/greatest(1,need)); update gm.pw_unions set fund=greatest(0,fund-ceil(need*g)::bigint) where id=u.id; update gm.pw_demands set paid=paid+ceil(need*g)::bigint where id=d.id;
      for s in select j.pid,j.wage from gm.pw_umem z join gm.jobs j on j.id=z.job where z.uid=u.id and j.pid is not null loop k:=floor(s.wage/14400.0*0.5*sp*g+random())::bigint; if k>0 then update gm.players set cash=cash+k where id=s.pid; end if; end loop;
    end if;
    -- 버티기: 기금이 없거나 대체 인력이 오면 NPC 동료가 빨리 떨어져 나간다
    sc:=(case when u.fund>0 then 0.0004 else 0.0015 end)*(case when d.scab then 2 else 1 end); sc:=1-exp(-sc*sp);
    if u.firm is not null then delete from gm.pw_umem z using gm.jobs j where j.id=z.job and z.uid=u.id and j.pid is null and random()<sc; else n:=0; for q in 1..u.npc_in loop if random()<sc then n:=n+1; end if; end loop; if n>0 then update gm.pw_unions set npc_in=npc_in-n where id=u.id; end if;
      update gm.companies set fair=fair*(1-0.00005*sp*m/greatest(1,t)),base=base*(1-0.00005*sp*m/greatest(1,t)) where id=u.cid; end if;
    select * into u from gm.pw_unions where id=u.id; select mem,tot into m,t from gm.pw_ustat(u);
    if m*4<=t or m=0 or m*2<d.crew then perform gm.pw_uend(d.id,0,'동료들이 하나둘 돌아가 파업이 무너졌어요.');
    elsif gm.pw_uboss(u) is null and random()<1-exp(-0.0012*sp*m/greatest(1,t)) then perform gm.pw_uend(d.id,greatest(1,round(d.pct*0.8))::int,'회사가 버티지 못하고 손을 들었어요.');
    elsif d.ends<=now() then perform gm.pw_uend(d.id,greatest(1,ceil(d.pct/2.0))::int,'10분을 버텼어요! 중재로 요구의 절반이 정해졌어요.'); end if;
  end loop;
  if random()<0.05 then for u in select * from gm.pw_unions loop perform gm.pw_uform(u.id); if not exists(select 1 from gm.pw_umem z join gm.jobs j on j.id=z.job where z.uid=u.id and j.pid is not null) then perform gm.pw_ufree(u.id); end if; end loop; delete from gm.pw_demands where state='done' and at<now()-interval '1 day'; end if;
end $$;
create function gm.pw_ufree(u bigint) returns void language plpgsql set search_path='' as $$ -- 해산: 남은 기금은 낸 만큼 나눠 돌려준다
declare s record; f bigint; t bigint; begin
  select fund into f from gm.pw_unions where id=u; if f is null then return; end if; select sum(paid) into t from gm.pw_dues where uid=u;
  if f>0 and t>0 then for s in select pid,paid from gm.pw_dues where uid=u and paid>0 loop perform gm.pay(s.pid,trunc(f::numeric*s.paid/t)::bigint,'파업 기금 반환'); perform gm.note(s.pid,'union','노조가 흩어져 기금 '||gm.won2(trunc(f::numeric*s.paid/t))||'을(를) 돌려받았어요.','bank'); end loop; end if;
  delete from gm.pw_unions where id=u;
end $$;
-- 파업 중 매출: 빠진 비율의 70%가 사라지고, 대체 인력이 오면 35%만 사라지는 대신 급여를 1.5배로 준다
create function gm.pw_union_firm(f bigint) returns numeric[] language plpgsql stable set search_path='' as $$
declare d gm.pw_demands; m int; t int; w numeric; r numeric;
begin
  select q.* into d from gm.pw_demands q join gm.pw_unions u on u.id=q.uid where u.firm=f and q.state='strike'; if not found then return null; end if;
  select count(*),coalesce(sum(gm.job_raw(j)),0) into m,w from gm.pw_umem z join gm.jobs j on j.id=z.job where z.uid=d.uid; select count(*) into t from gm.jobs where firm=f; r:=m::numeric/greatest(1,t);
  return array[1-r*case when d.scab then 0.35 else 0.7 end,0,-w*case when d.scab then -0.5 else 1 end];
end $$;
create function gm.view_union(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare j gm.jobs; f gm.firms:=gm.my_firm(me); u gm.pw_unions; r jsonb; w text; m int; t int;
begin
  select * into j from gm.jobs where pid=me; if j.id is not null then w:='emp'; select * into u from gm.pw_unions where firm=j.firm or cid=j.cid; elsif f.id is not null then w:='boss'; select * into u from gm.pw_unions where firm=f.id; end if;
  if u.id is null and w is distinct from 'emp' then select q.* into u from gm.pw_unions q join gm.companies c on c.id=q.cid where c.ceo=me order by q.formed desc limit 1; if u.id is not null then w:='boss'; end if; end if;
  r:=jsonb_build_object('role',w,'free',greatest(0,gm.free_cash(me)),'company',coalesce(gm.pw_uname(u),(select name from gm.firms where id=j.firm),(select name from gm.companies where id=j.cid),f.name),'talk',(select coalesce((stats->>'talk')::numeric,0) from gm.players where id=me),
    'live',coalesce((select jsonb_agg(jsonb_build_object('name',gm.pw_uname(q),'state',d.state,'pct',d.pct,'left',gm.secs(d.ends),'cid',coalesce(q.cid,(select cid from gm.firms where id=q.firm)))) from gm.pw_demands d join gm.pw_unions q on q.id=d.uid where d.state in('talk','strike') and q.id is distinct from u.id),'[]'));
  if w is null then return r; end if;
  if u.id is not null then select mem,tot into m,t from gm.pw_ustat(u); else m:=0; if j.cid is not null then select 20+count(*) into t from gm.jobs where cid=j.cid; else select count(*) into t from gm.jobs where firm=coalesce(j.firm,f.id); end if; end if;
  r:=r||jsonb_build_object('mem',m,'tot',t,'npc_co',coalesce(u.cid,j.cid) is not null,'max',case when coalesce(u.cid,j.cid) is not null then 20 else 50 end,'wage',j.wage,'joined',exists(select 1 from gm.pw_umem where job=j.id),
    'crew',case when coalesce(u.firm,j.firm,f.id) is not null and u.cid is null and j.cid is null then coalesce((select jsonb_agg(jsonb_build_object('name',coalesce(p.name,q.npc),'user',q.pid is not null,'in',z.job is not null,'stats',coalesce(q.stats,p.stats),'wage',q.wage) order by z.job is null,q.id) from gm.jobs q left join gm.players p on p.id=q.pid left join gm.pw_umem z on z.job=q.id where q.firm=coalesce(u.firm,j.firm,f.id)),'[]') else '[]' end);
  if u.id is null then return r; end if;
  return r||jsonb_build_object('union',jsonb_build_object('id',u.id,'formed',u.formed,'leader',gm.pname(u.leader),'lead',u.leader is not null and u.leader=me,'fund',u.fund,'wait',gm.secs(u.next_at),'talk_wait',coalesce((select gm.secs(talk_at+interval '30 seconds') from gm.pw_dues where uid=u.id and pid=me and talk_at is not null),0),'paid',coalesce((select paid from gm.pw_dues where uid=u.id and pid=me),0),
      'demand',(select jsonb_build_object('pct',d.pct,'offer',d.offer,'turn',d.turn,'state',d.state,'left',gm.secs(d.ends),'scab',d.scab,'crew',d.crew,'now',m,'paid',d.paid,'mul',case when u.firm is not null then round((gm.pw_union_firm(u.firm))[1],2) end) from gm.pw_demands d where d.uid=u.id and d.state in('talk','strike')),
      'last',(select jsonb_build_object('pct',d.pct,'got',d.offer,'note',d.note) from gm.pw_demands d where d.uid=u.id and d.state='done' order by id desc limit 1)),'scab_cost',300000*greatest(1,m),'loss',case when u.firm is not null then (select round(rev) from gm.firm_rate(u.firm)) end);
end $$;
create function gm.pw_union_events(me bigint) returns jsonb language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind','union','title',gm.pw_uname(u)||case when d.state='strike' then ' 파업 중 · '||d.pct||'% 인상 요구' when d.turn='boss' then ' 노조 요구 · 임금 '||d.pct||'% 인상' else ' 회사 제안 · '||d.offer||'% 인상' end,'left',gm.secs(d.ends),'link','union')),'[]') from gm.pw_demands d join gm.pw_unions u on u.id=d.uid
   where d.state in('talk','strike') and (gm.pw_uboss(u)=me or exists(select 1 from gm.jobs j where j.pid=me and (j.firm=u.firm or j.cid=u.cid)) or (d.state='strike' and u.cid is not null)) $$;
create function gm.pw_union_close(f bigint) returns void language sql set search_path='' as $$ select gm.pw_ufree(id) from gm.pw_unions where firm=f $$;
create function gm.pw_union_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.pw_dues where pid=p; update gm.pw_unions set leader=null where leader=p $$;
select gm.pw_hook('act','union','do_union'),gm.pw_hook('view','union','view_union'),gm.pw_hook('tick','union','pw_union_tick'),gm.pw_hook('firm','union','pw_union_firm'),gm.pw_hook('events','union','pw_union_events',13),gm.pw_hook('firm_close','union','pw_union_close'),gm.pw_hook('reborn','union','pw_union_reborn');

-- 5. 공급·운송 계약 -------------------------------------------------------
create table gm.pw_syn(s text references gm.inds, b text references gm.inds, v numeric not null, primary key(s,b)); -- 주는 업종, 받는 업종, 매출이 오르는 비율
insert into gm.pw_syn select x.s,split_part(y,':',1),split_part(y,':',2)::numeric/100 from (values
 ('logistics','shop:12,retail:12,food:10,farm:10,parts:8,fashion:8,cafe:7,build:5'),('parts','garage:12,energy:8,build:8,security:6,si:6,it:5'),('food','cafe:12,retail:12,travel:8,edu:5,enter:4'),('farm','food:12,cafe:10,retail:8,bio:5'),
 ('energy','parts:10,logistics:8,food:6,build:6,travel:5'),('it','shop:10,finance:10,media:8,edu:8,retail:6,realtor:6,bio:6'),('security','finance:12,it:8,game:8,shop:6,si:6'),('ad','shop:10,fashion:10,game:10,enter:10,travel:8,cafe:7,realtor:7,edu:7'),
 ('si','finance:10,logistics:8,bio:6,build:4'),('media','enter:10,ad:8,fashion:6,travel:6,game:6'),('interior','cafe:10,realtor:10,build:8,travel:6,retail:6'),('build','realtor:10,interior:8,energy:6,travel:5'),('garage','logistics:12,travel:5'),('edu','it:6,si:6,finance:5'),
 ('enter','ad:10,media:10,travel:5'),('fashion','enter:8,shop:8,media:5'),('finance','realtor:8,build:6,bio:6,garage:5'),('realtor','retail:6,cafe:6,finance:6'),('game','media:8,edu:5'),('bio','food:7,farm:8'),('retail','farm:7,food:7'),('shop','fashion:8,food:6'),('cafe','it:5,media:5,edu:5'),('travel','enter:6,edu:6')) x(s,l),unnest(string_to_array(x.l,',')) y;
create table gm.pw_deals(id bigint generated always as identity primary key, sf bigint references gm.firms on delete cascade, sc text references gm.companies, bf bigint references gm.firms on delete cascade, bc text references gm.companies, price bigint not null check(price>0), months int not null check(months between 1 and 6), boost numeric not null, est bigint not null, cost bigint not null, lim bigint, turn text not null check(turn in('s','b')), round int not null default 1, msgs jsonb not null default '[]',
  state text not null default 'open', ends bigint, miss int not null default 0, at timestamptz not null default now(), expires timestamptz not null, check((sf is null)<>(sc is null)),check((bf is null)<>(bc is null)),check(sf is not null or bf is not null));
create index on gm.pw_deals(sf,state); create index on gm.pw_deals(bf,state); create index on gm.pw_deals(state,expires);
create function gm.pw_boost(s text,b text) returns numeric language sql stable set search_path='' as $$ select coalesce((select v from gm.pw_syn where pw_syn.s=$1 and pw_syn.b=$2),0.03) $$;
create function gm.pw_raw(f bigint) returns numeric language sql stable set search_path='' as $$ -- 끼어든 배수를 뺀 회사 본래의 초당 매출. 서로 물고 도는 계산을 막는다
  select round((coalesce((select gm.power(p.stats,x.ind) from gm.players p where p.id=x.owner and p.path='founder'),0)+coalesce((select sum(gm.power(coalesce(j.stats,p.stats),x.ind)*j.luck) from gm.jobs j left join gm.players p on p.id=j.pid where j.firm=x.id),0))*gm.unit(x.ind)*i.demand*(1+0.06*(x.equip-1))*x.rep,4) from gm.firms x join gm.inds i on i.id=x.ind where x.id=f $$;
create function gm.pw_dname(f bigint,c text) returns text language sql stable set search_path='' as $$ select coalesce((select name from gm.firms where id=f),(select name from gm.companies where id=c)) $$;
create function gm.pw_down(f bigint) returns bigint language sql stable set search_path='' as $$ select owner from gm.firms where id=f and not closed $$;
create function gm.pw_quote(si text,bi text,sf bigint,bf bigint,out boost numeric,out est bigint,out cost bigint) language plpgsql stable set search_path='' as $$ -- 받는 쪽이 한 달에 더 벌 돈(est)과 주는 쪽의 원가
begin
  boost:=gm.pw_boost(si,bi); est:=greatest(100000,case when bf is not null then coalesce(gm.pw_raw(bf),0)*14400*boost else greatest(300000,coalesce(gm.pw_raw(sf),0)*14400*0.12*(0.6+boost*5)) end)::bigint/10000*10000; cost:=(est*4/10)/10000*10000;
end $$;
create function gm.pw_dfull(f bigint,side text) returns boolean language sql stable set search_path='' as $$ select (select count(*) from gm.pw_deals where state='on' and case side when 's' then sf=f else bf=f end)>=3 $$;
create function gm.pw_dsign(d_ bigint) returns jsonb language plpgsql set search_path='' as $$
declare d gm.pw_deals; q record; r bigint;
begin
  select * into d from gm.pw_deals where id=d_ and state='open' for update; if not found or d.expires<=now() then return gm.fail('이미 끝난 제안이에요.'); end if;
  if exists(select 1 from gm.firms where id in(d.sf,d.bf) and (closed or owner is null)) then update gm.pw_deals set state='gone' where id=d_; return gm.fail('상대 회사가 사라졌어요.'); end if;
  if gm.pw_dfull(d.sf,'s') then return gm.fail('공급하는 계약은 회사마다 세 개까지예요.'); end if; if gm.pw_dfull(d.bf,'b') then return gm.fail('공급받는 계약은 회사마다 세 개까지예요.'); end if;
  for r in select unnest(array[d.sf,d.bf]) loop if r is not null then perform gm.firm_tick(r); end if; end loop;
  if d.bf is not null and (select vault from gm.firms where id=d.bf)<d.price/2 then return gm.fail('받는 회사 금고에 보름 치인 '||gm.won2(d.price/2)||'은 있어야 해요.'); end if;
  update gm.pw_deals set state='on',ends=gm.day()+months,at=now() where id=d_;
  perform gm.note(gm.pw_down(d.sf),'deal',gm.pw_dname(d.bf,d.bc)||'와(과) 공급 계약을 맺었어요. 달마다 '||gm.won2(d.price)||'이(가) 초마다 들어와요.','supply'); perform gm.note(gm.pw_down(d.bf),'deal',gm.pw_dname(d.sf,d.sc)||'의 공급이 시작됐어요. 매출이 '||round(d.boost*100)||'% 올라요.','supply');
  if d.sf is not null and d.bf is not null then perform gm.news('[계약] '||gm.pw_dname(d.sf,d.sc)||', '||gm.pw_dname(d.bf,d.bc)||'에 공급 시작. 월 '||gm.won2(d.price)||', '||d.months||'달.'); end if;
  return gm.ok('계약서에 서명했어요. '||d.months||'달 동안 이어져요.');
end $$;
-- 계약을 깨면 남은 달 값의 절반을 상대에게 문다
create function gm.pw_dfee(d gm.pw_deals) returns bigint language sql stable set search_path='' as $$ select d.price*greatest(1,d.ends-gm.day())/2 $$;
create function gm.pw_dbreak(d_ bigint,by_ text,force_ boolean default false) returns jsonb language plpgsql set search_path='' as $$
declare d gm.pw_deals; n bigint; f bigint; ot bigint; v bigint; w bigint; ow bigint;
begin
  select * into d from gm.pw_deals where id=d_ and state='on' for update; if not found then return gm.fail('이미 끝난 계약이에요.'); end if; n:=gm.pw_dfee(d); f:=case by_ when 's' then d.sf else d.bf end; ot:=case by_ when 's' then d.bf else d.sf end;
  if f is not null then perform gm.firm_tick(f); select vault,owner into v,ow from gm.firms where id=f; w:=least(n,v); if w<n and ow is not null and not force_ then if gm.free_cash(ow)<n-w then return gm.fail('위약금 '||gm.won2(n)||'이 모자라요.'); end if; perform gm.pay(ow,-(n-w),'계약 위약금'); else n:=w; end if;
    update gm.firms set vault=vault-w,rep=greatest(0.6,rep-0.05) where id=f; end if;
  update gm.pw_deals set state='broken' where id=d_; if ot is not null then update gm.firms set vault=vault+n where id=ot; perform gm.note(gm.pw_down(ot),'deal',gm.pw_dname(case by_ when 's' then d.sf else d.bf end,case by_ when 's' then d.sc else d.bc end)||'이(가) 공급 계약을 깼어요. 위약금 '||gm.won2(n)||'을(를) 받았어요.','supply'); end if;
  if f is not null then perform gm.news('[파기] '||gm.pw_dname(f,null)||', '||gm.pw_dname(ot,case by_ when 's' then d.bc else d.sc end)||'와(과) 맺은 공급 계약을 깼다. 위약금 '||gm.won2(n)||'.'); end if;
  return gm.ok('계약을 깼어요. 위약금 '||gm.won2(n)||'을 냈어요.');
end $$;
create function gm.do_supply(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; f gm.firms:=gm.my_firm(me); g gm.firms; c gm.companies; q record; pr bigint:=(p->>'price')::bigint/10000*10000; mo int:=(p->>'months')::int; ro text:=p->>'role'; d gm.pw_deals; side text; ot bigint; nm text; b text:=gm.pw_txt(p->>'msg',60); lim bigint; id_ bigint; ok boolean; r jsonb;
begin
  if f.id is null then return gm.fail('회사가 있어야 계약할 수 있어요.'); end if; nm:=f.name;
  if a='propose' then
    if ro is null or ro not in('sell','buy') then return gm.fail('줄지 받을지 골라 주세요.'); end if; if mo is null or mo not between 1 and 6 then return gm.fail('기간은 한 달부터 여섯 달까지예요.'); end if;
    if p ? 'firm' then select * into g from gm.firms where id=(p->>'firm')::bigint and not closed and owner is not null; if not found or g.id=f.id or g.owner=me then return gm.fail('계약할 수 없는 회사예요.'); end if; else select * into c from gm.companies where id=p->>'cid' and kind='stock' and sector<>'user'; if not found then return gm.fail('없는 회사예요.'); end if; end if;
    if (select count(*) from gm.pw_deals where state='open' and ((sf=f.id and turn='b') or (bf=f.id and turn='s')))>=4 then return gm.fail('답을 기다리는 제안이 네 개예요.'); end if;
    if exists(select 1 from gm.pw_deals where state in('open','on') and ((sf=f.id and (bf=g.id or bc=c.id)) or (bf=f.id and (sf=g.id or sc=c.id)))) then return gm.fail('이미 그 회사와 이야기하고 있어요.'); end if;
    if exists(select 1 from gm.pw_deals where state in('no','broken') and at>now()-interval '3 minutes' and ((sf=f.id and (bf=g.id or bc=c.id)) or (bf=f.id and (sf=g.id or sc=c.id)))) then return gm.fail('조금 뒤에 다시 제안해 주세요.'); end if;
    if gm.pw_dfull(f.id,case ro when 'sell' then 's' else 'b' end) then return gm.fail('같은 쪽 계약은 세 개까지예요.'); end if;
    if ro='sell' then select * into q from gm.pw_quote(f.ind,coalesce(g.ind,gm.co_ind(c)),f.id,g.id); else select * into q from gm.pw_quote(coalesce(g.ind,gm.co_ind(c)),f.ind,g.id,f.id); end if;
    if pr is null or pr<10000 or pr>q.est*3 then return gm.fail('한 달 값은 1만원부터 '||gm.won2(q.est*3)||'까지예요.'); end if;
    lim:=case when c.id is null then null when ro='sell' then q.est*(70+random()*25)/100 else q.cost*(130+random()*40)/100 end;
    insert into gm.pw_deals(sf,sc,bf,bc,price,months,boost,est,cost,lim,turn,expires,msgs) values(case ro when 'sell' then f.id else g.id end,case ro when 'buy' then c.id end,case ro when 'buy' then f.id else g.id end,case ro when 'sell' then c.id end,pr,mo,q.boost,q.est,q.cost,lim,case ro when 'sell' then 'b' else 's' end,now()+interval '4 hours',gm.pw_line('[]',nm,case when b='' then '월 '||gm.won2(pr)||'에 '||mo||'달, 어떠세요?' else b end)) returning id into id_;
    if g.id is not null then perform gm.note(g.owner,'deal',nm||case ro when 'sell' then '이(가) 우리에게 공급하고 싶대요. 월 ' else '이(가) 우리 공급을 받고 싶대요. 월 ' end||gm.won2(pr),'supply:'||id_); return gm.ok('제안을 보냈어요.')||jsonb_build_object('id',id_); end if;
    return gm.pw_dnpc(id_)||jsonb_build_object('id',id_);
  end if;
  select * into d from gm.pw_deals where id=(p->>'id')::bigint for update; if not found then return gm.fail('없는 계약이에요.'); end if; side:=case when gm.pw_down(d.sf)=me then 's' when gm.pw_down(d.bf)=me then 'b' end; if side is null then return gm.fail('우리 계약이 아니에요.'); end if;
  ot:=gm.pw_down(case side when 's' then d.bf else d.sf end); nm:=gm.pw_dname(case side when 's' then d.sf else d.bf end,null);
  if a='break' then return gm.pw_dbreak(d.id,side); end if;
  if d.state<>'open' or d.expires<=now() then return gm.fail('이미 끝난 제안이에요.'); end if;
  if a='reject' then update gm.pw_deals set state='no',at=now() where id=d.id; perform gm.note(ot,'deal',nm||'이(가) 공급 제안을 거절했어요.','supply'); return gm.ok('거절했어요.');
  elsif d.turn<>side then return gm.fail('상대가 답할 차례예요.');
  elsif a='sign' then return gm.pw_dsign(d.id);
  elsif a='counter' then
    if mo is null or mo not between 1 and 6 then return gm.fail('기간은 한 달부터 여섯 달까지예요.'); end if; if pr is null or pr<10000 or pr>d.est*3 then return gm.fail('한 달 값은 1만원부터 '||gm.won2(d.est*3)||'까지예요.'); end if;
    update gm.pw_deals set price=pr,months=mo,round=round+1,turn=case side when 's' then 'b' else 's' end,msgs=gm.pw_line(msgs,nm,case when b='' then '월 '||gm.won2(pr)||'에 '||mo||'달로 하죠.' else b end) where id=d.id;
    if ot is null then return gm.pw_dnpc(d.id); end if; perform gm.note(ot,'deal',nm||'이(가) 월 '||gm.won2(pr)||'으로 다시 불렀어요.','supply:'||d.id); return gm.ok('수정안을 보냈어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.pw_dnpc(d_ bigint) returns jsonb language plpgsql set search_path='' as $$ -- NPC 상장사는 바로 답한다
declare d gm.pw_deals; w text; g boolean; n bigint; me_ text;
begin
  select * into d from gm.pw_deals where id=d_; me_:=case when d.sc is not null then 's' else 'b' end; w:=gm.pw_dname(null,coalesce(d.sc,d.bc)); g:=case me_ when 's' then d.price>=d.lim else d.price<=d.lim end;
  if g then update gm.pw_deals set turn=case me_ when 's' then 'b' else 's' end,msgs=gm.pw_line(msgs,w,'좋습니다. 서명만 하시면 바로 시작하죠.') where id=d_; return gm.ok('받아들였어요. 서명하면 시작돼요.');
  elsif d.round>=4 then update gm.pw_deals set state='no',at=now(),msgs=gm.pw_line(msgs,w,'이 값으로는 어렵겠습니다.') where id=d_; return gm.ok(w||'이(가) 제안을 거절했어요.');
  else n:=((d.price+d.lim)/2+case me_ when 's' then d.lim/12 else -d.lim/12 end)/10000*10000; n:=greatest(10000,case me_ when 's' then greatest(n,d.lim) else least(n,d.lim) end); update gm.pw_deals set price=n,round=round+1,turn=case me_ when 's' then 'b' else 's' end,msgs=gm.pw_line(msgs,w,'월 '||gm.won2(n)||'이면 하겠습니다.') where id=d_; return gm.ok('수정안이 왔어요. 월 '||gm.won2(n)||'.'); end if;
end $$;
create function gm.pw_supply_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare d gm.pw_deals; f gm.firms; c gm.companies; q record; id_ bigint; sell boolean;
begin
  for d in update gm.pw_deals set state='done' where state='on' and ends<=gm.day() returning * loop perform gm.note(gm.pw_down(d.sf),'deal',gm.pw_dname(d.bf,d.bc)||'와(과) 맺은 공급 계약이 끝났어요.','supply'); perform gm.note(gm.pw_down(d.bf),'deal',gm.pw_dname(d.sf,d.sc)||'의 공급이 끝났어요. 다시 계약할 수 있어요.','supply'); end loop;
  update gm.pw_deals set state='gone' where state='open' and expires<=now();
  -- NPC 회사의 제안: 접속 중인 사장에게 50분에 한 번꼴
  for f in select * from gm.firms g where not closed and owner is not null and random()<least(dt,60)/3000 and gm.pw_on(owner) and not exists(select 1 from gm.pw_deals where state='open' and lim is not null and (sf=g.id or bf=g.id)) loop
    sell:=random()<0.5; if gm.pw_dfull(f.id,case when sell then 's' else 'b' end) then continue; end if;
    select z.* into c from gm.companies z where kind='stock' and sector<>'user' and not exists(select 1 from gm.pw_deals where state='on' and ((sf=f.id and bc=z.id) or (bf=f.id and sc=z.id))) order by gm.pw_boost(case when sell then f.ind else gm.co_ind(z) end,case when sell then gm.co_ind(z) else f.ind end)+random()*0.04 desc limit 1;
    if sell then select * into q from gm.pw_quote(f.ind,gm.co_ind(c),f.id,null); else select * into q from gm.pw_quote(gm.co_ind(c),f.ind,null,f.id); end if;
    insert into gm.pw_deals(sf,sc,bf,bc,price,months,boost,est,cost,lim,turn,expires,msgs) values(case when sell then f.id end,case when not sell then c.id end,case when not sell then f.id end,case when sell then c.id end,greatest(10000,(case when sell then q.est*(50+random()*20)/100 else q.est*(75+random()*25)/100 end)::bigint/10000*10000),2+floor(random()*4)::int,q.boost,q.est,q.cost,case when sell then q.est*(75+random()*20)/100 else q.cost*(135+random()*40)/100 end,case when sell then 's' else 'b' end,now()+interval '30 minutes',
      gm.pw_line('[]',c.name,case when sell then '귀사의 물건을 정기로 받고 싶습니다.' else '저희가 정기로 대 드리면 매출이 오를 겁니다.' end)) returning id into id_;
    perform gm.note(f.owner,'deal',c.name||case when sell then '이(가) 우리에게 정기 공급을 부탁했어요.' else '이(가) 정기 공급을 제안했어요.' end,'supply:'||id_);
  end loop;
  if random()<0.01 then delete from gm.pw_deals where state not in('open','on') and at<now()-interval '1 day'; end if;
end $$;
create function gm.pw_supply_month(f bigint) returns void language plpgsql set search_path='' as $$ -- 받는 회사 금고가 두 달 비면 끊긴다
declare d gm.pw_deals; v bigint; begin select vault into v from gm.firms where id=f;
  for d in select * from gm.pw_deals where bf=f and state='on' loop if v<=0 then update gm.pw_deals set miss=miss+1 where id=d.id; if d.miss>=1 then perform gm.pw_dbreak(d.id,'b',true); perform gm.note(gm.pw_down(f),'deal',gm.pw_dname(d.sf,d.sc)||'이(가) 돈을 못 받아 공급을 끊었어요.','supply'); end if; elsif d.miss>0 then update gm.pw_deals set miss=0 where id=d.id; end if; end loop; end $$;
create function gm.pw_supply_firm(f bigint) returns numeric[] language sql stable set search_path='' as $$ select array[1+coalesce(sum(boost) filter(where bf=f),0),coalesce(sum(price) filter(where sf=f),0)/14400.0,(coalesce(sum(price) filter(where bf=f),0)+coalesce(sum(cost) filter(where sf=f),0))/14400.0] from gm.pw_deals where state='on' and (sf=f or bf=f) $$;
create function gm.pw_supply_close(f bigint) returns void language plpgsql set search_path='' as $$ -- 문을 닫으면 금고에 남은 돈으로 위약금부터 낸다
declare d gm.pw_deals; n bigint; ot bigint; begin
  for d in select * from gm.pw_deals where state='on' and (sf=f or bf=f) loop ot:=case when d.sf=f then d.bf else d.sf end; select least(vault,gm.pw_dfee(d)) into n from gm.firms where id=f; update gm.firms set vault=vault-n where id=f; if ot is not null then update gm.firms set vault=vault+n where id=ot; perform gm.note(gm.pw_down(ot),'deal',gm.pw_dname(f,null)||'이(가) 문을 닫아 공급 계약이 끝났어요. 위약금 '||gm.won2(n)||'을(를) 받았어요.','supply'); end if; end loop;
  update gm.pw_deals set state='gone' where state in('open','on') and (sf=f or bf=f); end $$;
create function gm.pw_djson(d gm.pw_deals,me bigint) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',d.id,'side',case when gm.pw_down(d.sf)=me then 's' else 'b' end,'mine',d.turn=case when gm.pw_down(d.sf)=me then 's' else 'b' end,'state',d.state,'s',gm.pw_dname(d.sf,d.sc),'b',gm.pw_dname(d.bf,d.bc),'npc',d.lim is not null,'s_ind',coalesce((select ind from gm.firms where id=d.sf),(select gm.co_ind(c) from gm.companies c where c.id=d.sc)),'b_ind',coalesce((select ind from gm.firms where id=d.bf),(select gm.co_ind(c) from gm.companies c where c.id=d.bc)),
   'price',d.price,'months',d.months,'boost',round(d.boost*100,1),'est',d.est,'cost',d.cost,'round',d.round,'msgs',d.msgs,'left',case when d.state='on' then (d.ends-gm.day()-1)*14400+gm.month_left() else gm.secs(d.expires) end,'fee',case when d.state='on' then gm.pw_dfee(d) end) $$;
create function gm.view_supply(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare f gm.firms:=gm.my_firm(me); d gm.pw_deals; r jsonb;
begin
  if coalesce(arg,'')<>'' then select * into d from gm.pw_deals where id=arg::bigint; if d.id is null or not coalesce(gm.pw_down(d.sf)=me,false) and not coalesce(gm.pw_down(d.bf)=me,false) then return jsonb_build_object('gone',true); end if; return jsonb_build_object('deal',gm.pw_djson(d,me)); end if;
  if f.id is null then return jsonb_build_object('none',true); end if;
  return jsonb_build_object('firm',jsonb_build_object('name',f.name,'ind',f.ind,'vault',f.vault,'rev',round(gm.pw_raw(f.id))),'deals',coalesce((select jsonb_agg(gm.pw_djson(q,me) order by q.state='open',q.id desc) from gm.pw_deals q where q.state in('open','on') and (q.sf=f.id or q.bf=f.id)),'[]'),
    'users',coalesce((select jsonb_agg(jsonb_build_object('firm',g.id,'name',g.name,'ind',g.ind,'owner',gm.pname(g.owner),'online',gm.pw_on(g.owner),'sell',(select jsonb_build_object('boost',round(boost*100,1),'est',est,'cost',cost) from gm.pw_quote(f.ind,g.ind,f.id,g.id)),'buy',(select jsonb_build_object('boost',round(boost*100,1),'est',est,'cost',cost) from gm.pw_quote(g.ind,f.ind,g.id,f.id)))) from (select * from gm.firms where not closed and owner is not null and owner<>me order by acc_at desc limit 8) g),'[]'),
    'sell',(select jsonb_agg(z.e) from (select jsonb_build_object('cid',q.id,'name',q.name,'ind',gm.co_ind(q),'boost',round(w.boost*100,1),'est',w.est,'cost',w.cost) e from gm.companies q,gm.pw_quote(f.ind,gm.co_ind(q),f.id,null) w where q.kind='stock' and q.sector<>'user' order by w.boost desc,q.ord limit 6) z),
    'buy',(select jsonb_agg(z.e) from (select jsonb_build_object('cid',q.id,'name',q.name,'ind',gm.co_ind(q),'boost',round(w.boost*100,1),'est',w.est,'cost',w.cost) e from gm.companies q,gm.pw_quote(gm.co_ind(q),f.ind,null,f.id) w where q.kind='stock' and q.sector<>'user' order by w.boost desc,q.ord limit 6) z));
end $$;
create function gm.pw_supply_events(me bigint) returns jsonb language sql stable set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('kind','deal','title',gm.pw_dname(d.sf,d.sc)||' → '||gm.pw_dname(d.bf,d.bc)||' 공급 · 월 '||gm.won2(d.price),'left',-1,'link','supply:'||d.id)),'[]') from gm.pw_deals d join gm.firms f on f.id=case d.turn when 's' then d.sf else d.bf end where d.state='open' and f.owner=me $$;
select gm.pw_hook('act','supply','do_supply'),gm.pw_hook('view','supply','view_supply'),gm.pw_hook('tick','supply','pw_supply_tick'),gm.pw_hook('firm','supply','pw_supply_firm'),gm.pw_hook('firm_month','supply','pw_supply_month'),gm.pw_hook('firm_close','supply','pw_supply_close'),gm.pw_hook('events','supply','pw_supply_events',14);

-- 6. 지점: 지역 네 곳의 실시간 땅따먹기 ----------------------------------------
create table gm.pw_branches(firm bigint references gm.firms on delete cascade, area text references gm.areas, lv int not null default 1 check(lv between 1 and 10), spent bigint not null default 0, promo_until timestamptz, hit_until timestamptz, hit_by bigint, primary key(firm,area)); create index on gm.pw_branches(area);
create table gm.pw_rivals(area text not null references gm.areas, name text not null, ind text not null, base numeric(10,4) not null, score numeric(12,6) not null, promo_until timestamptz, primary key(area,name)); -- NPC 경쟁사
insert into gm.pw_rivals(area,name,ind,base,score) select a,n,i,b,b from (values('station','대박마트','retail',3.2),('station','환승커피','cafe',2.2),('station','역전부동산','realtor',1.4),('campus','족보문구','edu',2.6),('campus','청춘분식','food',2.0),('campus','새내기패션','fashion',1.2),('old','삼대철물','build',2.0),('old','원조국밥','food',1.7),('old','양지세탁','retail',0.9),('newtown','아이학원','edu',3.4),('newtown','푸른약국','bio',2.4),('newtown','단지마트','retail',1.8)) v(a,n,i,b);
create table gm.pw_tops(area text primary key references gm.areas, firm bigint references gm.firms on delete set null, share numeric(8,5) not null default 0, king boolean not null default false, at timestamptz not null default now()); insert into gm.pw_tops(area) select id from gm.areas;
create function gm.pw_bcost(a text,lv int) returns bigint language sql stable set search_path='' as $$ select (1500000*power(lv,1.6)*(case a when 'station' then 1.5 when 'newtown' then 1.25 when 'campus' then 1.0 else 0.75 end)*idx/10000)::bigint*10000 from gm.areas where id=a $$; -- lv단계로 가는 값
create function gm.pw_bscore(b gm.pw_branches) returns numeric language sql stable set search_path='' as $$ select b.lv*f.rep*(1+0.03*(select count(*) from gm.jobs where firm=f.id))*case when b.promo_until>now() then 1.5 else 1 end*case when b.hit_until>now() then 0.7 else 1 end from gm.firms f where f.id=b.firm $$;
create function gm.pw_rscore(r gm.pw_rivals) returns numeric language sql stable set search_path='' as $$ select r.score*case when r.promo_until>now() then 1.4 else 1 end $$;
create function gm.do_branch(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; f gm.firms:=gm.my_firm(me); ar gm.areas; b gm.pw_branches; t gm.pw_branches; c bigint; r gm.pw_rivals;
begin
  if f.id is null then return gm.fail('회사가 있어야 지점을 낼 수 있어요.'); end if; select * into ar from gm.areas where id=p->>'area'; if not found then return gm.fail('지역을 골라 주세요.'); end if;
  perform gm.firm_tick(f.id); select * into f from gm.firms where id=f.id; select * into b from gm.pw_branches where firm=f.id and area=ar.id;
  if a='up' then
    if coalesce(b.lv,0)>=10 then return gm.fail('지점이 최고 단계예요.'); end if; c:=gm.pw_bcost(ar.id,coalesce(b.lv,0)+1); if f.vault<c then return gm.fail('회사 금고에 '||gm.won2(c)||'이 필요해요.'); end if; update gm.firms set vault=vault-c where id=f.id;
    insert into gm.pw_branches(firm,area,lv,spent) values(f.id,ar.id,1,c) on conflict(firm,area) do update set lv=gm.pw_branches.lv+1,spent=gm.pw_branches.spent+c; if b.firm is null then perform gm.news(f.name||', '||ar.name||'에 지점을 냈다.'); end if; perform gm.pw_bcheck(ar.id); return gm.ok(ar.name||' 지점'||case when b.firm is null then '을 열었어요.' else '을 '||(b.lv+1)||'단계로 키웠어요.' end); end if;
  if b.firm is null then return gm.fail('이 지역에 지점이 없어요.'); end if;
  if a='promo' then if b.promo_until>now() then return gm.fail('이미 할인 행사 중이에요.'); end if; c:=200000*b.lv; if f.vault<c then return gm.fail('회사 금고에 '||gm.won2(c)||'이 필요해요.'); end if; update gm.firms set vault=vault-c where id=f.id; update gm.pw_branches set promo_until=now()+interval '10 minutes' where firm=f.id and area=ar.id; perform gm.pw_bcheck(ar.id); return gm.ok('할인 행사를 시작했어요. 10분 동안 손님이 1.5배예요.');
  elsif a='hit' then -- 상대 지점 앞 전단. 유저와 NPC 모두
    c:=250000*b.lv; if f.vault<c then return gm.fail('회사 금고에 '||gm.won2(c)||'이 필요해요.'); end if;
    if p ? 'firm' then select * into t from gm.pw_branches where firm=(p->>'firm')::bigint and area=ar.id and firm<>f.id; if not found then return gm.fail('그 지점이 없어요.'); end if; if t.hit_until>now() then return gm.fail('이미 전단이 뿌려졌어요.'); end if;
      update gm.pw_branches set hit_until=now()+interval '10 minutes',hit_by=f.id where firm=t.firm and area=ar.id; perform gm.note((select owner from gm.firms where id=t.firm),'fight',f.name||'이(가) 우리 '||ar.name||' 지점 앞에 전단을 뿌렸어요! 10분 동안 손님이 30% 줄어요.','branch:'||ar.id); perform gm.news('[상권] '||f.name||', '||ar.name||'에서 '||(select name from gm.firms where id=t.firm)||' 손님 빼앗기에 나섰다.');
    else select * into r from gm.pw_rivals where area=ar.id and name=p->>'name'; if not found then return gm.fail('그 가게가 없어요.'); end if; if r.score<r.base*0.6 then return gm.fail('이미 손님이 많이 줄었어요.'); end if; update gm.pw_rivals set score=score*0.75 where area=ar.id and name=r.name; end if;
    update gm.firms set vault=vault-c where id=f.id; perform gm.pw_bcheck(ar.id); return gm.ok('전단을 뿌렸어요. 상대 손님이 줄어요.');
  elsif a='close' then delete from gm.pw_branches where firm=f.id and area=ar.id; update gm.firms set vault=vault+b.spent*4/10 where id=f.id; perform gm.pw_bcheck(ar.id); return gm.ok('지점을 접고 '||gm.won2(b.spent*4/10)||'을 돌려받았어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.pw_bcheck(a text) returns void language plpgsql set search_path='' as $$ -- 지금 1위를 다시 정하고, 바뀌면 알린다
declare t gm.pw_tops; f bigint; s numeric; n numeric; mx numeric; an text; k boolean;
begin
  select * into t from gm.pw_tops where area=a; select b.firm,gm.pw_bscore(b) into f,s from gm.pw_branches b join gm.firms g on g.id=b.firm where b.area=a and g.owner is not null order by 2 desc,(b.firm=t.firm) desc nulls last limit 1;
  select sum(gm.pw_rscore(r)),max(gm.pw_rscore(r)) into n,mx from gm.pw_rivals r where area=a; n:=n+coalesce((select sum(gm.pw_bscore(b)) from gm.pw_branches b where area=a),0); k:=coalesce(s>mx,false); s:=round(coalesce(s/n,0),5);
  update gm.pw_tops set firm=f,share=s,king=k,at=case when firm is distinct from f then now() else at end where area=a and (firm is distinct from f or share<>s or king<>k);
  if f is distinct from t.firm or (k and not t.king) then select name into an from gm.areas where id=a;
    if t.firm is not null and f is distinct from t.firm and f is not null then perform gm.note((select owner from gm.firms where id=t.firm),'fight',an||' 1위를 '||(select name from gm.firms where id=f)||'에 빼앗겼어요!','branch:'||a); perform gm.news('[상권] '||(select name from gm.firms where id=f)||', '||an||' 유저 1위 탈환. '||(select name from gm.firms where id=t.firm)||' 밀려나.'); end if;
    if f is not null then perform gm.note((select owner from gm.firms where id=f),'deal',an||case when k then '에서 모든 가게를 제치고 1위가 됐어요! 매출이 12% 올라요.' else ' 유저 1위가 됐어요. 매출이 6% 올라요.' end,'branch:'||a); end if; end if;
end $$;
create function gm.pw_branch_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare r record; begin
  if random()<least(dt,60)/8 then update gm.pw_rivals set score=greatest(base*0.5,least(base*1.6,score*(1+gm.rnd()*0.015)+(base-score)*0.02)) where true; for r in select id from gm.areas loop perform gm.pw_bcheck(r.id); end loop; end if;
  -- 유저가 1위를 차지하면 NPC 가게가 가끔 할인으로 맞선다 (지역마다 40분에 한 번꼴)
  for r in select t.area,t.firm,a.name an,g.owner from gm.pw_tops t join gm.areas a on a.id=t.area join gm.firms g on g.id=t.firm where t.king and random()<least(dt,60)/2400 loop
    declare v text; begin update gm.pw_rivals set promo_until=now()+interval '10 minutes',score=least(base*1.8,score*1.15) where area=r.area and name=(select name from gm.pw_rivals where area=r.area order by score desc limit 1) and coalesce(promo_until,'epoch')<now() returning name into v; if v is not null then perform gm.note(r.owner,'fight',v||'이(가) '||r.an||'에서 할인 행사로 맞불을 놨어요!','branch:'||r.area); perform gm.pw_bcheck(r.area); end if; end; end loop;
end $$;
-- 지점 한 단계마다 매출 1.5%, 유지비 월 6만원. 지역 유저 1위 6%, 전체 1위 12%
create function gm.pw_branch_firm(f bigint) returns numeric[] language sql stable set search_path='' as $$ select array[1+coalesce((select sum(lv) from gm.pw_branches where firm=f),0)*0.015+coalesce((select sum(case when king then 0.12 else 0.06 end) from gm.pw_tops where firm=f),0),0,coalesce((select sum(lv) from gm.pw_branches where firm=f),0)*60000/14400.0] $$;
create function gm.view_branch(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare f gm.firms:=gm.my_firm(me); begin
  return jsonb_build_object('firm',case when f.id is not null then jsonb_build_object('id',f.id,'name',f.name,'vault',f.vault,'mul',round((gm.pw_branch_firm(f.id))[1],3),'cost',round((gm.pw_branch_firm(f.id))[3],1),'raw',round(gm.pw_raw(f.id))) end,
   'areas',(select jsonb_agg(jsonb_build_object('id',a.id,'name',a.name,'up',case when coalesce(b.lv,0)<10 then gm.pw_bcost(a.id,coalesce(b.lv,0)+1) end,'lv',coalesce(b.lv,0),'spent',coalesce(b.spent,0),'promo',case when b.promo_until>now() then gm.secs(b.promo_until) else 0 end,'hit',case when b.hit_until>now() then gm.secs(b.hit_until) else 0 end,'hit_by',(select name from gm.firms where id=b.hit_by),'top',(select name from gm.firms where id=t.firm),'top_me',coalesce(t.firm=f.id,false),'king',t.king,
      'list',(select jsonb_agg(jsonb_build_object('name',z.name,'firm',z.firm,'lv',z.lv,'ind',z.ind,'me',z.firm is not null and z.firm=f.id,'pct',round(100*z.s/z.t,1),'promo',z.pr,'hit',z.ht) order by z.s desc) from (select *,sum(s) over() t from (select g.name,g.id firm,q.lv,g.ind,gm.pw_bscore(q) s,coalesce(q.promo_until>now(),false) pr,coalesce(q.hit_until>now(),false) ht from gm.pw_branches q join gm.firms g on g.id=q.firm where q.area=a.id union all select r.name,null,null,r.ind,gm.pw_rscore(r),coalesce(r.promo_until>now(),false),r.score<r.base*0.6 from gm.pw_rivals r where r.area=a.id) y) z)) order by a.ord)
     from gm.areas a join gm.pw_tops t on t.area=a.id left join gm.pw_branches b on b.area=a.id and b.firm=f.id));
end $$;
create function gm.pw_branch_close(f bigint) returns void language plpgsql set search_path='' as $$ declare a text; begin for a in delete from gm.pw_branches where firm=f returning area loop perform gm.pw_bcheck(a); end loop; end $$;
create function gm.pw_branch_events(me bigint) returns jsonb language sql stable set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('kind','fight','title',a.name||' 지점 손님을 '||(select name from gm.firms where id=b.hit_by)||'이 빼앗는 중','left',gm.secs(b.hit_until),'link','branch:'||a.id)),'[]') from gm.pw_branches b join gm.firms f on f.id=b.firm join gm.areas a on a.id=b.area where f.owner=me and b.hit_until>now() $$;
select gm.pw_hook('act','branch','do_branch'),gm.pw_hook('view','branch','view_branch'),gm.pw_hook('tick','branch','pw_branch_tick'),gm.pw_hook('firm','branch','pw_branch_firm'),gm.pw_hook('firm_close','branch','pw_branch_close'),gm.pw_hook('events','branch','pw_branch_events',15);

-- 7. 특허 -------------------------------------------------------------
create table gm.pw_patents(id bigint generated always as identity primary key, ind text not null references gm.inds, tier int not null check(tier in(1,2)), name text not null, firm bigint references gm.firms on delete set null, npc text, reg int not null default 0, ends bigint); create index on gm.pw_patents(ind); create index on gm.pw_patents(firm);
insert into gm.pw_patents(ind,tier,name) select i,t,case t when 1 then a else b end from (values('it','자동 백업 기술','생각 읽는 비서'),('si','한 번에 통합 기술','멈추지 않는 전산망'),('game','끊김 없는 접속','살아 있는 상대'),('security','얼굴 잠금','뚫리지 않는 암호'),('build','빨리 굳는 시멘트','조립식 고층 공법'),('interior','소리 막는 벽','모양 바뀌는 방'),('realtor','집 안 미리 보기','시세 예측 지도'),('logistics','안 녹는 상자','하늘길 배송'),('garage','소리로 고장 찾기','스스로 고치는 엔진'),('parts','녹 안 스는 나사','종이처럼 얇은 강철'),('food','사흘 가는 김밥','맛을 되살리는 냉동'),('cafe','식지 않는 컵','향을 가두는 추출'),('retail','도둑 없는 계산대','저절로 차는 진열대'),('shop','하루 배송 주문서','몸에 맞춰 보는 거울'),('fashion','구김 없는 천','색이 바뀌는 옷'),('ad','건너뛰지 않는 광고','마음 맞춤 간판'),('enter','떼창 음향','눈앞의 홀로그램'),('media','자동 자막','누구나 감독'),('edu','졸음 깨우는 강의','하루 만에 외우기'),('finance','한 번에 송금','위험 먼저 알기'),('bio','쓰지 않은 알약','하루 만에 낫는 감기'),('energy','흐린 날 태양광','한 달 가는 배터리'),('farm','벌레 안 먹는 상추','사막에서 크는 벼'),('travel','짐 먼저 보내기','줄 없는 공항')) v(i,a,b),generate_series(1,2) t;
create table gm.pw_research(id bigint generated always as identity primary key, patent bigint not null references gm.pw_patents on delete cascade, firm bigint references gm.firms on delete cascade, npc text, money bigint not null, chance numeric not null, at timestamptz not null default now(), done_at timestamptz not null, rush int not null default 0, state text not null default 'open'); create index on gm.pw_research(state,done_at); create index on gm.pw_research(firm,state);
create table gm.pw_suits(id bigint generated always as identity primary key, patent bigint not null references gm.pw_patents on delete cascade, reg int not null, firm bigint not null references gm.firms on delete cascade, holder bigint references gm.firms on delete cascade, fee bigint not null, chance numeric not null, defended boolean not null default false, closes timestamptz not null, state text not null default 'open', unique(patent,reg,firm)); create index on gm.pw_suits(state,closes);
create function gm.pw_pt(t int,out money bigint,out mins int,out need numeric,out bonus numeric,out fee numeric) language sql immutable set search_path='' as $$ select v.m,v.t,v.n,v.b,v.f from (values(1,1500000::bigint,10,10.0,0.06,0.02),(2,6000000,30,24.0,0.12,0.04)) v(i,m,t,n,b,f) where v.i=$1 $$;
create function gm.pw_pchance(f bigint,t int) returns numeric language sql stable set search_path='' as $$ select round(greatest(0.2,least(0.95,0.25+0.55*(select pw from gm.firm_rate(f))/(select need from gm.pw_pt(t)))),3) $$;
create function gm.pw_preg(rs gm.pw_research) returns void language plpgsql set search_path='' as $$ -- 먼저 끝낸 쪽이 등록한다. 나머지는 연구비 30%만 건진다
declare p gm.pw_patents; s record; w text; begin
  select * into p from gm.pw_patents where id=rs.patent for update; w:=coalesce((select name from gm.firms where id=rs.firm),rs.npc); update gm.pw_patents set firm=rs.firm,npc=rs.npc,reg=reg+1,ends=gm.day()+case when rs.firm is null then 2 else 6 end where id=p.id; update gm.pw_research set state='won' where id=rs.id;
  perform gm.note(gm.pw_down(rs.firm),'deal','특허 "'||p.name||'" 등록! 여섯 달 동안 우리만 쓸 수 있어요.','patent');
  for s in update gm.pw_research set state='late' where patent=p.id and state='open' returning * loop if s.firm is not null then update gm.firms set vault=vault+s.money*3/10 where id=s.firm; perform gm.note(gm.pw_down(s.firm),'fight',w||'이(가) 특허 "'||p.name||'"을(를) 먼저 등록했어요! 연구비 30%만 건졌어요.','patent'); end if; end loop;
  insert into gm.notes(pid,kind,body,link) select owner,'fight',gm.josa(w||'이(가) 우리 업종 특허 "'||p.name||'"을(를) 등록했어요. 이제 사용료를 내야 해요.'),'patent' from gm.firms where ind=p.ind and not closed and owner is not null and id is distinct from rs.firm; perform gm.news('[특허] '||w||', "'||p.name||'" 등록.');
end $$;
create function gm.do_patent(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; f gm.firms:=gm.my_firm(me); x gm.pw_patents; r gm.pw_research; t record; n bigint; ch numeric; mi numeric; s gm.pw_suits; st jsonb; c bigint;
begin
  if f.id is null then return gm.fail('회사가 있어야 연구할 수 있어요.'); end if; perform gm.firm_tick(f.id); select * into f from gm.firms where id=f.id;
  if a='start' then
    select * into x from gm.pw_patents where id=(p->>'id')::bigint; if not found or x.ind<>f.ind then return gm.fail('우리 업종 특허만 연구할 수 있어요.'); end if; if x.firm is not null or x.npc is not null then return gm.fail('이미 등록된 특허예요. 소송을 걸 수 있어요.'); end if;
    if exists(select 1 from gm.pw_research where firm=f.id and state='open') then return gm.fail('연구는 한 번에 하나예요.'); end if; select * into t from gm.pw_pt(x.tier); n:=(p->>'money')::bigint; if n is null or n<t.money or n>t.money*4 then return gm.fail('연구비는 '||gm.won2(t.money)||'부터 '||gm.won2(t.money*4)||'까지예요.'); end if; if f.vault<n then return gm.fail('회사 금고에 '||gm.won2(n)||'이 필요해요.'); end if;
    ch:=gm.pw_pchance(f.id,x.tier); mi:=t.mins*power(t.money::numeric/n,0.6); update gm.firms set vault=vault-n where id=f.id; insert into gm.pw_research(patent,firm,money,chance,done_at) values(x.id,f.id,n,ch,now()+mi*interval '1 minute');
    insert into gm.notes(pid,kind,body,link) select g.owner,'fight',gm.josa(f.name||'이(가) 특허 "'||x.name||'" 연구에 뛰어들었어요! 먼저 끝내는 쪽이 가져가요.'),'patent' from gm.firms g where g.ind=f.ind and not g.closed and g.owner is not null and g.id<>f.id;
    if random()<0.4 and not exists(select 1 from gm.pw_research where patent=x.id and npc is not null and state='open') then insert into gm.pw_research(patent,npc,money,chance,done_at) values(x.id,(array['새별연구소','한길기술원','미래랩'])[1+floor(random()*3)::int],t.money,0.45,now()+mi*(0.85+random()*0.8)*interval '1 minute'); perform gm.note(me,'fight','경쟁 연구소도 "'||x.name||'"을(를) 연구하기 시작했어요. 서두르세요!','patent'); end if;
    return gm.ok('연구를 시작했어요. 성공 확률 '||round(ch*100)||'%예요.');
  elsif a='rush' then select * into r from gm.pw_research where firm=f.id and state='open' for update; if not found then return gm.fail('진행 중인 연구가 없어요.'); end if; if r.rush>=3 then return gm.fail('서두르기는 세 번까지예요.'); end if; if r.done_at<=now() then return gm.fail('곧 결과가 나와요.'); end if; n:=r.money*3/10; if f.vault<n then return gm.fail('회사 금고에 '||gm.won2(n)||'이 필요해요.'); end if;
    update gm.firms set vault=vault-n where id=f.id; update gm.pw_research set rush=rush+1,done_at=now()+(done_at-now())*0.7 where id=r.id; insert into gm.notes(pid,kind,body,link) select g.owner,'fight',gm.josa(f.name||'이(가) 같은 특허 연구를 서두르고 있어요!'),'patent' from gm.pw_research z join gm.firms g on g.id=z.firm where z.patent=r.patent and z.state='open' and g.id<>f.id and g.owner is not null; return gm.ok('밤샘 연구로 남은 시간을 30% 줄였어요.');
  elsif a='sue' then
    select * into x from gm.pw_patents where id=(p->>'id')::bigint; if x.id is null or x.ind<>f.ind or (x.firm is null and x.npc is null) then return gm.fail('소송을 걸 수 없는 특허예요.'); end if; if x.firm=f.id then return gm.fail('우리 특허예요.'); end if; if exists(select 1 from gm.pw_suits where patent=x.id and reg=x.reg and firm=f.id) then return gm.fail('이 특허에는 한 번만 소송할 수 있어요.'); end if;
    c:=1000000*x.tier; if f.vault<c then return gm.fail('회사 금고에 소송비 '||gm.won2(c)||'이 필요해요.'); end if; select stats into st from gm.players where id=me; ch:=round(least(0.6,0.25+(coalesce((st->>'num')::numeric,0)+coalesce((st->>'talk')::numeric,0))*0.015),3);
    update gm.firms set vault=vault-c where id=f.id; insert into gm.pw_suits(patent,reg,firm,holder,fee,chance,closes) values(x.id,x.reg,f.id,x.firm,c,ch,now()+interval '3 minutes'); perform gm.note(gm.pw_down(x.firm),'fight',f.name||'이(가) 우리 특허 "'||x.name||'"에 무효 소송을 걸었어요! 3분 안에 변호사를 쓰세요.','patent'); perform gm.news('[소송] '||f.name||', "'||x.name||'" 특허 무효 소송 제기.'); return gm.ok('소송을 걸었어요. 이길 확률 '||round(ch*100)||'%, 3분 뒤에 판결이 나요.');
  elsif a='defend' then select * into s from gm.pw_suits where id=(p->>'id')::bigint and holder=f.id and state='open' for update; if not found or s.closes<=now() then return gm.fail('막을 소송이 없어요.'); end if; if s.defended then return gm.fail('이미 변호사를 썼어요.'); end if; if f.vault<s.fee then return gm.fail('회사 금고에 '||gm.won2(s.fee)||'이 필요해요.'); end if;
    update gm.firms set vault=vault-s.fee where id=f.id; update gm.pw_suits set defended=true,chance=greatest(0.05,chance-0.18) where id=s.id; perform gm.note(gm.pw_down(s.firm),'fight',f.name||'이(가) 변호사를 불렀어요. 이길 확률이 떨어졌어요.','patent'); return gm.ok('변호사를 썼어요. 질 확률이 18%포인트 줄었어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.pw_patent_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare r gm.pw_research; s gm.pw_suits; x gm.pw_patents; n bigint; begin
  for r in select * from gm.pw_research where state='open' and done_at<=now() order by done_at loop
    if not exists(select 1 from gm.pw_research where id=r.id and state='open') then continue; end if;
    if random()<r.chance then perform gm.pw_preg(r); else update gm.pw_research set state='fail' where id=r.id; perform gm.note(gm.pw_down(r.firm),'deal','특허 연구에 실패했어요. 능력 좋은 직원이 있으면 확률이 올라요.','patent'); end if; end loop;
  for s in select * from gm.pw_suits where state='open' and closes<=now() loop select * into x from gm.pw_patents where id=s.patent;
    if x.reg<>s.reg or (x.firm is null and x.npc is null) then update gm.pw_suits set state='gone' where id=s.id; update gm.firms set vault=vault+s.fee where id=s.firm; continue; end if;
    if random()<s.chance then update gm.pw_suits set state='won' where id=s.id; update gm.pw_patents set firm=null,npc=null,ends=null where id=x.id; n:=s.fee; if x.firm is not null then perform gm.firm_tick(x.firm); select least(vault,s.fee) into n from gm.firms where id=x.firm; update gm.firms set vault=vault-n where id=x.firm; end if; update gm.firms set vault=vault+s.fee+n where id=s.firm; -- 소송비와 배상금
      perform gm.note(gm.pw_down(s.firm),'deal','소송에서 이겼어요! 특허 "'||x.name||'"이(가) 무효가 됐어요. '||gm.won2(s.fee+n)||'을(를) 받았어요.','patent'); perform gm.note(gm.pw_down(x.firm),'fight','소송에서 졌어요. 특허 "'||x.name||'"을(를) 잃었어요.','patent'); perform gm.news('[판결] "'||x.name||'" 특허 무효. '||coalesce(gm.pw_dname(s.firm,null),'')||' 승소.');
    else update gm.pw_suits set state='lost' where id=s.id; if x.firm is not null then update gm.firms set vault=vault+s.fee/2 where id=x.firm; end if; perform gm.note(gm.pw_down(s.firm),'fight','특허 소송에서 졌어요. 소송비를 잃었어요.','patent'); perform gm.note(gm.pw_down(x.firm),'deal','특허 소송에서 이겼어요! '||gm.won2(s.fee/2)||'을(를) 받았어요.','patent'); perform gm.news('[판결] "'||x.name||'" 특허 유효. '||coalesce(gm.pw_dname(s.firm,null),'')||' 패소.'); end if; end loop;
  for x in update gm.pw_patents set firm=null,npc=null,ends=null where ends<=gm.day() returning * loop null; end loop;
  if random()<0.01 then delete from gm.pw_research where state<>'open' and done_at<now()-interval '1 day'; end if;
end $$;
-- 등록한 회사: 매출 6%/12%와 같은 업종의 사용료(매출의 2%/4%). 업계 NPC도 월 30만원씩 낸다. 다른 회사: 그만큼 낸다
create function gm.pw_patent_firm(f bigint) returns numeric[] language plpgsql stable set search_path='' as $$
declare i text; m numeric; rv numeric:=0; c numeric:=0; r numeric; begin
  select ind into i from gm.firms where id=f; if not exists(select 1 from gm.pw_patents where ind=i and (firm is not null or npc is not null)) then return null; end if;
  select 1+coalesce(sum(t.bonus),0),coalesce(sum(t.fee),0) into m,r from gm.pw_patents p,gm.pw_pt(p.tier) t where p.firm=f;
  if r>0 then rv:=r*coalesce((select sum(gm.pw_raw(g.id)) from gm.firms g where g.ind=i and g.id<>f and not g.closed and g.owner is not null and g.acc_at>now()-interval '8 hours'),0)+r*50*300000/14400.0; end if;
  select coalesce(sum(t.fee),0) into r from gm.pw_patents p,gm.pw_pt(p.tier) t where p.ind=i and (p.npc is not null or p.firm<>f); if r>0 then c:=r*gm.pw_raw(f); end if;
  return array[m,rv,c]; end $$;
create function gm.view_patent(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare f gm.firms:=gm.my_firm(me); h numeric[]; begin
  if f.id is null then return jsonb_build_object('none',true); end if; h:=gm.pw_patent_firm(f.id);
  return jsonb_build_object('firm',jsonb_build_object('name',f.name,'ind',f.ind,'ind_name',(select name from gm.inds where id=f.ind),'vault',f.vault,'power',(select round(pw,1) from gm.firm_rate(f.id)),'mul',coalesce(round(h[1],2),1),'income',coalesce(round(h[2],1),0),'cost',coalesce(round(h[3],1),0)),
   'list',(select jsonb_agg(jsonb_build_object('id',p.id,'tier',p.tier,'name',p.name,'owner',coalesce((select name from gm.firms where id=p.firm),p.npc),'mine',p.firm is not null and p.firm=f.id,'left',case when p.ends is not null then (p.ends-gm.day()-1)*14400+gm.month_left() end,'money',t.money,'mins',t.mins,'bonus',round(t.bonus*100),'fee',round(t.fee*100),'chance',gm.pw_pchance(f.id,p.tier),'sue_cost',1000000*p.tier,'sued',exists(select 1 from gm.pw_suits where patent=p.id and reg=p.reg and firm=f.id),
     'race',coalesce((select jsonb_agg(jsonb_build_object('name',coalesce(g.name,r.npc),'mine',r.firm is not null and r.firm=f.id,'npc',r.npc is not null,'left',gm.secs(r.done_at),'total',round(extract(epoch from r.done_at-r.at)),'chance',round(r.chance*100),'rush',r.rush,'rush_cost',r.money*3/10) order by r.done_at) from gm.pw_research r left join gm.firms g on g.id=r.firm where r.patent=p.id and r.state='open'),'[]')) order by p.tier) from gm.pw_patents p,gm.pw_pt(p.tier) t where p.ind=f.ind),
   'suits',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'name',p.name,'by',(select name from gm.firms where id=s.firm),'against',coalesce((select name from gm.firms where id=s.holder),p.npc),'mine',s.firm=f.id,'chance',round(s.chance*100),'defended',s.defended,'fee',s.fee,'left',gm.secs(s.closes))) from gm.pw_suits s join gm.pw_patents p on p.id=s.patent where s.state='open' and (s.firm=f.id or s.holder=f.id)),'[]'),
   'rivals',(select count(*) from gm.firms where ind=f.ind and not closed and owner is not null and id<>f.id));
end $$;
create function gm.pw_patent_events(me bigint) returns jsonb language sql stable set search_path='' as $$ select coalesce((select jsonb_agg(jsonb_build_object('kind','fight','title','특허 "'||p.name||'" '||case when z.n>1 then z.n||'곳이 경쟁 중' else '연구 중' end,'left',gm.secs(r.done_at),'link','patent')) from gm.pw_research r join gm.firms f on f.id=r.firm join gm.pw_patents p on p.id=r.patent,lateral(select count(*) n from gm.pw_research where patent=r.patent and state='open') z where r.state='open' and f.owner=me),'[]')
  ||coalesce((select jsonb_agg(jsonb_build_object('kind','fight','title','특허 소송 · "'||p.name||'" 판결까지','left',gm.secs(s.closes),'link','patent')) from gm.pw_suits s join gm.pw_patents p on p.id=s.patent where s.state='open' and exists(select 1 from gm.firms where owner=me and id in(s.firm,s.holder))),'[]') $$;
create function gm.pw_patent_close(f bigint) returns void language sql set search_path='' as $$ update gm.pw_patents set firm=null,ends=null where firm=f; update gm.pw_research set state='gone' where firm=f and state='open'; update gm.pw_suits set state='gone' where state='open' and (firm=f or holder=f) $$;
select gm.pw_hook('act','patent','do_patent'),gm.pw_hook('view','patent','view_patent'),gm.pw_hook('tick','patent','pw_patent_tick'),gm.pw_hook('firm','patent','pw_patent_firm'),gm.pw_hook('firm_close','patent','pw_patent_close'),gm.pw_hook('events','patent','pw_patent_events',16);

-- 8. 스톡옵션과 지킬 수 있는 공약 -------------------------------------------------
create table gm.pw_options(id bigint generated always as identity primary key, firm bigint not null references gm.firms on delete cascade, pid bigint not null references gm.players on delete cascade, strike int not null check(strike>0), qty int not null check(qty>0), vest bigint not null, ends bigint not null, state text not null default 'on', at timestamptz not null default now()); create index on gm.pw_options(firm,state); create index on gm.pw_options(pid,state);
create table gm.pw_oaths(id bigint generated always as identity primary key, vote bigint references gm.votes on delete cascade, cid text not null references gm.companies, pid bigint not null references gm.players on delete cascade, kind text not null check(kind in('div','wage','burn','equip','hold','gift')), val numeric not null, got numeric not null default 0, base numeric not null default 0, state text not null default 'set', due timestamptz, unique(vote,pid,kind)); create index on gm.pw_oaths(state,cid); create index on gm.pw_oaths(pid);
create function gm.pw_price(f gm.firms) returns numeric language sql stable set search_path='' as $$ select case when f.cid is not null then (select last_price from gm.companies where id=f.cid) else greatest(1,round(gm.firm_value(f.id)/f.total)) end $$; -- 한 주의 값
create function gm.pw_oname(k text,v numeric) returns text language sql immutable set search_path='' as $$ select case k when 'div' then '한 달 안에 금고의 '||trim_scale(v)||'% 배당' when 'wage' then '직원 임금 '||trim_scale(v)||'% 인상' when 'burn' then '자사주 '||trim_scale(v)||'% 소각' when 'equip' then '설비 '||trim_scale(v)||'단계 올리기' when 'hold' then '한 달 동안 내 주식 안 팔기' else '주주에게 사재 '||gm.won2(v)||' 나누기' end $$;
create function gm.do_option(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare a text:=p->>'act'; f gm.firms; o gm.pw_options; y gm.players; q int; st int; pr numeric; n bigint; k int; v gm.votes; kd text; x numeric; c gm.companies; s record; t numeric; tr bigint:=gm.pw_tr();
begin
  if a='grant' then
    f:=gm.my_firm(me); if f.id is null then return gm.fail('내 회사가 없어요.'); end if; y:=gm.pw_user(p->>'to'); if y.id is null or not exists(select 1 from gm.jobs where pid=y.id and firm=f.id) then return gm.fail('우리 직원에게만 줄 수 있어요.'); end if; q:=(p->>'qty')::int; st:=(p->>'strike')::int; pr:=gm.pw_price(f);
    if st is null or st<greatest(1,ceil(pr*0.5)) or st>pr*5 then return gm.fail('사는 값은 지금 값의 절반인 '||gm.won(greatest(1,ceil(pr*0.5))::bigint)||'원부터예요.'); end if; select coalesce(sum(qty),0) into k from gm.pw_options where firm=f.id and state='on'; k:=least(f.total/20-coalesce((select sum(qty) from gm.pw_options where firm=f.id and pid=y.id and state='on'),0)::int,f.total*15/100-k);
    if q is null or q<1 or q>k then return gm.fail('한 사람에게 전체의 5%까지, 지금은 '||gm.won(greatest(0,k))||'주예요.'); end if; if f.total>1000000000 then return gm.fail('주식이 너무 많아요.'); end if;
    insert into gm.pw_options(firm,pid,strike,qty,vest,ends) values(f.id,y.id,st,q,gm.day()+3,gm.day()+9); perform gm.note(y.id,'deal',f.name||' 스톡옵션을 받았어요! 석 달 뒤부터 주당 '||gm.won(st)||'원에 '||gm.won(q)||'주를 살 수 있어요.','option'); return gm.ok(y.name||'에게 스톡옵션을 줬어요. 준 약속은 되돌릴 수 없어요.');
  elsif a='use' then
    select * into o from gm.pw_options where id=(p->>'id')::bigint and pid=me and state='on' for update; if not found then return gm.fail('없는 스톡옵션이에요.'); end if; if gm.day()<o.vest then return gm.fail('아직 '||(o.vest-gm.day())||'달 더 기다려야 해요.'); end if; select * into f from gm.firms where id=o.firm; n:=o.strike::bigint*o.qty; if gm.free_cash(me)<n then return gm.fail(gm.won2(n)||'이 필요해요.'); end if;
    if exists(select 1 from gm.ipos where firm=f.id and not done) then return gm.fail('공모주 청약이 끝난 뒤에 살 수 있어요.'); end if; if f.cid is not null and exists(select 1 from gm.holdings where cid=f.cid and pid=me and short_qty>0) then return gm.fail('공매도한 주식을 먼저 갚아 주세요.'); end if;
    perform gm.pay(me,-n,'스톡옵션 행사'); perform gm.firm_tick(f.id); update gm.firms set vault=vault+n where id=f.id; update gm.pw_options set state='used' where id=o.id;
    if f.cid is null then insert into gm.stakes values(f.id,me,o.qty) on conflict(firm,pid) do update set qty=gm.stakes.qty+o.qty; update gm.firms set total=total+o.qty where id=f.id;
    else k:=least(o.qty,greatest(0,gm.pw_share(f.cid,tr)-coalesce((select sum(qty) from gm.pw_knights where cid=f.cid and src='own' and state='open'),0)::int)); perform gm.pw_give(f.cid,tr,me,k); perform gm.pw_issue(f.cid,me,o.qty-k); end if; -- 자사주부터 주고 모자라면 새로 낸다
    perform gm.note(f.owner,'deal',gm.pname(me)||'이(가) 스톡옵션을 써서 '||gm.won(o.qty)||'주를 샀어요.','option'); perform gm.news(gm.pname(me)||', '||f.name||' 스톡옵션 '||gm.won(o.qty)||'주 행사.'); return gm.ok(gm.won(o.qty)||'주를 주당 '||gm.won(o.strike)||'원에 샀어요!');
  elsif a='oath' then
    select * into v from gm.votes where cid=p->>'cid' and not closed and closes_at>now(); if not found then return gm.fail('진행 중인 표결이 없어요.'); end if; if me is distinct from v.proposer and me is distinct from v.target then return gm.fail('공약은 도전자와 대표만 걸 수 있어요.'); end if;
    kd:=p->>'kind'; x:=(p->>'val')::numeric; select * into f from gm.firms where cid=v.cid; if kd is null or kd not in('div','wage','burn','equip','hold','gift') then return gm.fail('공약을 골라 주세요.'); end if; if f.id is null and kd in('div','wage','burn','equip') then return gm.fail('이 회사에는 금고가 없어요. 주식 안 팔기와 사재 나누기만 걸 수 있어요.'); end if;
    x:=case kd when 'hold' then 1 else trunc(x) end; if x is null or not (case kd when 'div' then x between 5 and 50 when 'wage' then x between 3 and 50 when 'burn' then x between 1 and 5 when 'equip' then x between 1 and 5 when 'gift' then x between 100000 and 1000000000 else true end) then return gm.fail('배당 5~50%, 임금 3~50%, 소각 1~5%, 설비 1~5단계, 사재 10만원~10억원까지예요.'); end if;
    insert into gm.pw_oaths(vote,cid,pid,kind,val) values(v.id,v.cid,me,kd,x) on conflict(vote,pid,kind) do update set val=excluded.val;
    insert into gm.pledges values(v.id,me,left((select string_agg(gm.pw_oname(kind,val),', ' order by id) from gm.pw_oaths where vote=v.id and pid=me),80)) on conflict(vote,pid) do update set body=excluded.body;
    insert into gm.notes(pid,kind,body,link) select b.pid,'vote',gm.josa(gm.pname(me)||'의 공약: '||gm.pw_oname(kd,x)),'meeting:'||v.cid from gm.ballots b join gm.players z on z.id=b.pid where b.vote_id=v.id and not z.npc and b.pid<>me; return gm.ok('공약을 걸었어요. 이기면 한 달 안에 지켜야 해요.');
  elsif a='raise' then f:=gm.my_firm(me); x:=trunc((p->>'pct')::numeric); if f.id is null then return gm.fail('내 회사가 없어요.'); end if; if x is null or x not between 1 and 50 then return gm.fail('1%부터 50%까지 올릴 수 있어요.'); end if; perform gm.firm_tick(f.id); update gm.jobs set wage=least(1000000000,(ceil(wage*(100+x)/100.0/10000)*10000)::bigint) where firm=f.id; get diagnostics k=row_count; if k=0 then return gm.fail('직원이 없어요.'); end if;
    if f.cid is not null then perform gm.pw_kept(f.cid,'wage',x); end if; insert into gm.notes(pid,kind,body,link) select pid,'pay',f.name||' 임금이 '||x||'% 올랐어요!','jobs' from gm.jobs where firm=f.id and pid is not null; update gm.firms set rep=least(1.4,rep+0.01) where id=f.id and rep<1.2; return gm.ok('직원 '||k||'명의 임금을 '||x||'% 올렸어요.');
  elsif a='gift' then select * into c from gm.companies where id=p->>'cid' and ceo=me; if not found then return gm.fail('대표만 할 수 있어요.'); end if; n:=(p->>'amount')::bigint; if n is null or n<100000 then return gm.fail('10만원부터 나눌 수 있어요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    perform gm.pay(me,-n,'주주에게 나눈 사재'); select sum(qty) into t from gm.holdings where cid=c.id and pid<>me and pid<>tr; for s in select h.pid,h.qty from gm.holdings h join gm.players z on z.id=h.pid where h.cid=c.id and h.qty>0 and not z.npc and h.pid<>me loop perform gm.pay(s.pid,trunc(n*s.qty/t)::bigint,'배당 '||c.name); perform gm.note(s.pid,'pay',c.name||' 대표가 사재를 나눠 '||gm.won2(trunc(n*s.qty/t))||'을(를) 받았어요.','bank'); end loop;
    update gm.companies set base=base*(1+least(0.02,n::numeric/(total::numeric*last_price))) where id=c.id; perform gm.pw_kept(c.id,'gift',n); perform gm.news(c.name||' '||gm.pname(me)||' 대표, 주주에게 사재 '||gm.won2(n)||' 환원.'); return gm.ok(gm.won2(n)||'을 주주에게 지분대로 나눴어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;
create function gm.pw_kept(c text,k text,v numeric) returns void language sql set search_path='' as $$ update gm.pw_oaths set got=got+v where cid=c and kind=k and state='due' $$;
create function gm.pw_div(f gm.firms,n bigint) returns void language plpgsql set search_path='' as $$ begin if f.cid is not null and f.vault>0 then perform gm.pw_kept(f.cid,'div',round(100.0*n/f.vault,2)); end if; end $$;
select pg_temp.patch('gm.do_firm(bigint,jsonb)','update gm.firms set vault=vault-n where id=f.id;
    if f.cid is null then for s in select pid,qty from gm.stakes','perform gm.pw_div(f,n); update gm.firms set vault=vault-n where id=f.id;
    if f.cid is null then for s in select pid,qty from gm.stakes');
create function gm.pw_ojudge(o gm.pw_oaths) returns numeric language sql stable set search_path='' as $$ -- 얼마나 지켰나(0~1)
  select least(1,case o.kind when 'equip' then ((select equip from gm.firms where cid=o.cid)-o.base)/o.val when 'hold' then case when gm.pw_share(o.cid,o.pid)>=o.base*0.99 then 1 else 0 end else o.got/o.val end) $$;
create function gm.pw_option_tick(dt numeric) returns void language plpgsql set search_path='' as $$
declare o gm.pw_oaths; v gm.votes; w bigint; r numeric; c gm.companies; ok boolean; begin
  update gm.pw_options q set state='gone' where state='on' and (ends<=gm.day() or (vest>gm.day() and not exists(select 1 from gm.jobs j where j.pid=q.pid and j.firm=q.firm))); -- 석 달이 되기 전에 떠나면 사라진다
  for o in select * from gm.pw_oaths where state='set' loop select * into v from gm.votes where id=o.vote; if not v.closed then continue; end if; select * into c from gm.companies where id=o.cid; w:=case when v.passed then v.proposer else v.target end;
    if w is distinct from o.pid or c.ceo is distinct from o.pid then delete from gm.pw_oaths where id=o.id; else update gm.pw_oaths set state='due',due=now()+interval '4 hours',base=case o.kind when 'equip' then (select equip from gm.firms where cid=o.cid) when 'hold' then gm.pw_share(o.cid,o.pid) else 0 end where id=o.id; perform gm.note(o.pid,'vote','공약을 지킬 시간이에요: '||gm.pw_oname(o.kind,o.val)||'. 한 달(4시간) 안에 지켜야 해요.','option'); end if; end loop;
  for o in select * from gm.pw_oaths where state='due' loop select * into c from gm.companies where id=o.cid;
    if c.ceo is distinct from o.pid then update gm.pw_oaths set state='gone' where id=o.id; continue; end if; r:=gm.pw_ojudge(o); ok:=null; if o.kind='hold' then if r<1 then ok:=false; elsif o.due<=now() then ok:=true; end if; elsif r>=1 then ok:=true; elsif o.due<=now() then ok:=false; end if; if ok is null then continue; end if;
    update gm.pw_oaths set state=case when ok then 'kept' else 'broken' end where id=o.id;
    if ok then update gm.players set credit=least(900,credit+15) where id=o.pid; update gm.firms set rep=least(1.4,rep+0.03) where cid=o.cid; update gm.companies set base=base*1.01 where id=o.cid; perform gm.note(o.pid,'vote','공약을 지켰어요! 신용과 평판이 올랐어요.','option'); perform gm.news('[공약 이행] '||c.name||' '||gm.pname(o.pid)||' 대표, 약속을 지켰다. '||gm.pw_oname(o.kind,o.val)||'.');
    else update gm.players set credit=greatest(100,credit-60) where id=o.pid; update gm.firms set rep=greatest(0.6,rep-0.15) where cid=o.cid; update gm.companies set fair=fair*0.96,base=base*0.96 where id=o.cid; perform gm.note(o.pid,'vote','공약을 어겼어요. 신용이 60, 회사 평판이 0.15 떨어졌어요.','option'); perform gm.news('[공약 파기] '||c.name||' '||gm.pname(o.pid)||' 대표, 약속을 저버렸다. '||gm.pw_oname(o.kind,o.val)||'은(는) 없던 일.');
      insert into gm.notes(pid,kind,body,link) select h.pid,'vote',gm.josa(c.name||' 대표가 공약을 어겼어요. 해임안을 낼 수 있어요.'),'meeting:'||c.id from gm.holdings h join gm.players z on z.id=h.pid where h.cid=c.id and h.qty>0 and not z.npc and h.pid<>o.pid; end if; end loop;
  if random()<0.01 then delete from gm.pw_oaths where state in('kept','broken','gone') and due<now()-interval '2 days'; delete from gm.pw_options where state<>'on' and at<now()-interval '7 days'; end if;
end $$;
create function gm.view_option(me bigint,arg text) returns jsonb language plpgsql set search_path='' as $$
#variable_conflict use_column
declare f gm.firms:=gm.my_firm(me); begin
  return jsonb_build_object('free',greatest(0,gm.free_cash(me)),'month_left',gm.month_left(),'firm',case when f.id is not null then jsonb_build_object('name',f.name,'cid',f.cid,'total',f.total,'price',gm.pw_price(f),'vault',f.vault,'used',(select coalesce(sum(qty),0) from gm.pw_options where firm=f.id and state='on'),'staff',(select count(*) from gm.jobs where firm=f.id),
     'people',coalesce((select jsonb_agg(jsonb_build_object('name',p.name,'online',gm.pw_on(p.id),'title',gm.title_n(j.title),'left',greatest(0,f.total/20-coalesce((select sum(qty) from gm.pw_options where firm=f.id and pid=p.id and state='on'),0)))) from gm.jobs j join gm.players p on p.id=j.pid where j.firm=f.id),'[]')) end,
   'mine',coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'company',g.name,'strike',o.strike,'qty',o.qty,'price',gm.pw_price(g),'wait',greatest(0,o.vest-gm.day()),'secs',case when o.vest>gm.day() then (o.vest-gm.day()-1)*14400+gm.month_left() else 0 end,'ends',(o.ends-gm.day()-1)*14400+gm.month_left()) order by o.id) from gm.pw_options o join gm.firms g on g.id=o.firm where o.pid=me and o.state='on'),'[]'),
   'given',coalesce((select jsonb_agg(jsonb_build_object('name',gm.pname(o.pid),'strike',o.strike,'qty',o.qty,'wait',greatest(0,o.vest-gm.day()),'state',o.state) order by o.id desc) from (select * from gm.pw_options where firm=f.id order by id desc limit 8) o),'[]'),
   'votes',coalesce((select jsonb_agg(jsonb_build_object('cid',v.cid,'name',c.name,'left',gm.secs(v.closes_at),'user',exists(select 1 from gm.firms where cid=v.cid),'side',case when v.proposer=me then '도전자' else '대표' end,'oaths',coalesce((select jsonb_agg(gm.pw_oname(kind,val) order by id) from gm.pw_oaths where vote=v.id and pid=me),'[]'))) from gm.votes v join gm.companies c on c.id=v.cid where not v.closed and (v.proposer=me or v.target=me)),'[]'),
   'oaths',coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'cid',o.cid,'company',c.name,'ceo',gm.pname(o.pid),'mine',o.pid=me,'kind',o.kind,'val',o.val,'text',gm.pw_oname(o.kind,o.val),'done',round(gm.pw_ojudge(o),3),'state',o.state,'left',gm.secs(o.due)) order by o.state='due' desc,o.id desc) from (select * from gm.pw_oaths where state in('due','kept','broken') order by id desc limit 12) o join gm.companies c on c.id=o.cid),'[]'));
end $$;
create function gm.pw_option_events(me bigint) returns jsonb language sql stable set search_path='' as $$ select coalesce(jsonb_agg(jsonb_build_object('kind','vote','title','내 공약 · '||gm.pw_oname(kind,val)||' '||round(100*gm.pw_ojudge(o))||'%','left',gm.secs(due),'link','option')),'[]') from gm.pw_oaths o where pid=me and state='due' $$;
create function gm.pw_option_close(f bigint) returns void language plpgsql set search_path='' as $$ declare o record; begin for o in update gm.pw_options set state='gone' where firm=f and state='on' returning pid loop perform gm.note(o.pid,'deal','회사가 사라져 스톡옵션도 없어졌어요.','option'); end loop; end $$;
create function gm.pw_option_reborn(p bigint) returns void language sql set search_path='' as $$ delete from gm.pw_options where pid=p; delete from gm.pw_oaths where pid=p $$;
select gm.pw_hook('act','option','do_option'),gm.pw_hook('view','option','view_option'),gm.pw_hook('tick','option','pw_option_tick'),gm.pw_hook('events','option','pw_option_events',17),gm.pw_hook('firm_close','option','pw_option_close'),gm.pw_hook('reborn','option','pw_option_reborn');

-- 합병 때 진 회사가 가진 것을 이긴 회사로 옮긴다: 공급 계약, 지점, 특허와 연구. 노조와 스톡옵션은 firm_close에서 흩어진다
create function gm.pw_absorb(t bigint,b bigint) returns void language plpgsql set search_path='' as $$
declare x record; begin
  update gm.pw_deals set state='gone' where state in('open','on') and ((sf=t and bf=b) or (sf=b and bf=t)); update gm.pw_deals set state='gone' where state='open' and (sf=t or bf=t);
  update gm.pw_deals set sf=b where sf=t and state='on'; update gm.pw_deals set bf=b where bf=t and state='on';
  for x in select * from gm.pw_branches where firm=t loop insert into gm.pw_branches(firm,area,lv,spent) values(b,x.area,x.lv,x.spent) on conflict(firm,area) do update set lv=least(10,greatest(gm.pw_branches.lv,x.lv)+1),spent=gm.pw_branches.spent+x.spent; end loop; delete from gm.pw_branches where firm=t;
  for x in select id from gm.areas loop perform gm.pw_bcheck(x.id); end loop;
  update gm.pw_patents set firm=b where firm=t; update gm.pw_suits set holder=b where holder=t and state='open' and firm<>b; if not exists(select 1 from gm.pw_research where firm=b and state='open') then update gm.pw_research set firm=b where firm=t and state='open' and exists(select 1 from gm.firms p,gm.firms q where p.id=t and q.id=b and p.ind=q.ind); end if;
end $$;
create function gm.pw_split(f bigint,c text) returns void language sql set search_path='' as $$ -- 무상증자로 주식이 두 배가 되면 약속도 맞춘다
  update gm.pw_options set qty=qty*2,strike=greatest(1,strike/2) where firm=f and state='on'; update gm.pw_oaths set base=base*2 where cid=c and kind='hold' and state='due' $$;

do $$ declare t text; begin for t in select tablename from pg_tables where schemaname='gm' and tablename like 'pw\_%' loop execute format('alter table gm.%I enable row level security',t); end loop; end $$;
revoke all on all functions in schema gm from public;
