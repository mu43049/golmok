-- 골목상장 서버. 돈, 주식, 체결, 투표는 전부 여기서만 계산한다.
-- gm 스키마는 밖에 열지 않는다. 클라이언트는 public.gm_* 함수만 부른다.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create schema gm;
revoke all on schema gm from public;

create table gm.meta(one boolean primary key default true check(one), rev bigint not null default 1, last_tick timestamptz not null default 'epoch', tax bigint not null default 0);
insert into gm.meta default values;
create table gm.players(id bigint generated always as identity primary key, name text not null, name_key text not null unique,
  pw text, npc boolean not null default false, cash bigint not null default 0 check(npc or cash>=0),
  fails int not null default 0, locked_until timestamptz, last_chat timestamptz, runs_day bigint not null default 0, runs int not null default 0,
  created_at timestamptz not null default now(), seen_at timestamptz not null default now());
create table gm.tokens(hash bytea primary key, pid bigint not null references gm.players on delete cascade, created_at timestamptz not null default now());
create index on gm.tokens(pid);
create table gm.companies(id text primary key, name text not null, total int not null, ceo bigint references gm.players, last_price int not null, fair numeric not null, ref_day bigint not null default 0, ref_price int not null);
create index on gm.companies(ceo);
create table gm.holdings(cid text references gm.companies, pid bigint references gm.players on delete cascade, qty int not null default 0 check(qty>=0),
  loan bigint not null default 0 check(loan>=0), short_qty int not null default 0 check(short_qty>=0), short_proceeds bigint not null default 0, short_margin bigint not null default 0,
  called_at timestamptz, interest_at timestamptz not null default now(), primary key(cid,pid));
create index on gm.holdings(pid);
create table gm.orders(id bigint generated always as identity primary key, cid text not null references gm.companies, pid bigint not null references gm.players on delete cascade,
  side text not null check(side in('buy','sell')), mode text not null check(mode in('cash','margin','short')), price int not null check(price>0), qty int not null check(qty>0), hold bigint not null default 0, created_at timestamptz not null default now());
create index on gm.orders(cid,side,price,id);
create index on gm.orders(pid);
create table gm.trades(id bigint generated always as identity primary key, cid text not null references gm.companies, price int not null, qty int not null, buyer bigint, seller bigint, at timestamptz not null default now());
create index on gm.trades(cid,id);
create table gm.ledger(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, amount bigint not null, reason text not null, at timestamptz not null default now());
create index on gm.ledger(pid);
create table gm.runs(id uuid primary key default gen_random_uuid(), pid bigint not null references gm.players on delete cascade, items jsonb not null, started_at timestamptz not null default now(), done boolean not null default false);
create index on gm.runs(pid);
create table gm.votes(id bigint generated always as identity primary key, cid text not null references gm.companies, proposer bigint references gm.players on delete set null, target bigint, title text not null, opened_at timestamptz not null default now(), closes_at timestamptz not null, closed boolean not null default false, passed boolean not null default false);
create index on gm.votes(cid,id);
create index on gm.votes(proposer);
create table gm.ballots(vote_id bigint references gm.votes on delete cascade, pid bigint references gm.players on delete cascade, shares int not null, choice text check(choice in('yes','no','abstain')), primary key(vote_id,pid));
create index on gm.ballots(pid);
create table gm.feed(id bigint generated always as identity primary key, kind text not null, pid bigint references gm.players on delete cascade, who text not null, body text not null, at timestamptz not null default now());
create index on gm.feed(pid);
do $$ declare t text; begin for t in select tablename from pg_tables where schemaname='gm' loop execute format('alter table gm.%I enable row level security',t); end loop; end $$;

insert into gm.players(name,name_key,npc,cash) values('한결','한결',true,0),('일반 주주','일반주주',true,0);
insert into gm.companies(id,name,total,ceo,last_price,fair,ref_price) values('saebyeok','새벽상회',10000,1,2000,2000,2000);
insert into gm.holdings(cid,pid,qty) values('saebyeok',1,4300),('saebyeok',2,5700);

-- 도우미 ------------------------------------------------------------
create function gm.day() returns bigint language sql stable set search_path='' as $$ select floor(extract(epoch from now())/14400)::bigint $$; -- 현실 4시간 = 1영업일
create function gm.won(n bigint) returns text language sql immutable set search_path='' as $$ select trim(to_char(n,'999,999,999,999,990')) $$;
create function gm.lock() returns void language sql set search_path='' as $$ select pg_advisory_xact_lock(7301) $$;
create function gm.bump() returns void language sql set search_path='' as $$ update gm.meta set rev=rev+1 where true $$;
create function gm.fail(m text) returns jsonb language sql immutable set search_path='' as $$ select jsonb_build_object('ok',false,'msg',m) $$;
create function gm.news(b text) returns void language sql set search_path='' as $$ insert into gm.feed(kind,who,body) values('news','낭만경제일보',b) $$;
create function gm.pay(p bigint,n bigint,r text) returns void language sql set search_path='' as $$
  update gm.players set cash=cash+n where id=p; insert into gm.ledger(pid,amount,reason) values(p,n,r) $$;
create function gm.who(t text) returns bigint language sql stable set search_path='' as $$
  select pid from gm.tokens where hash=extensions.digest(coalesce(t,''),'sha256') $$;
create function gm.free_cash(p bigint) returns bigint language sql stable set search_path='' as $$
  select cash - coalesce((select sum(hold) from gm.orders where pid=p),0) - coalesce((select sum(short_proceeds+short_margin) from gm.holdings where pid=p),0) from gm.players where id=p $$;
create function gm.free_shares(p bigint,c text) returns int language sql stable set search_path='' as $$
  select coalesce((select qty from gm.holdings where cid=c and pid=p),0)
   - coalesce((select sum(qty) from gm.orders where cid=c and pid=p and side='sell' and mode<>'short'),0)::int
   - case when p=2 then coalesce((select sum(qty) from gm.orders where cid=c and mode='short'),0)::int else 0 end $$;
create function gm.worth(p bigint) returns bigint language sql stable set search_path='' as $$
  select cash + coalesce((select sum((h.qty-h.short_qty)::bigint*c.last_price-h.loan) from gm.holdings h join gm.companies c on c.id=h.cid where h.pid=p),0)::bigint from gm.players where id=p $$;

-- 체결 한 건 정산 -----------------------------------------------------
create function gm.settle(c text,buyer bigint,bmode text,seller bigint,smode text,pr int,q int) returns void language plpgsql set search_path='' as $$
declare amt bigint:=pr::bigint*q; tx bigint:=amt*20/10000; net bigint:=amt-tx; h gm.holdings; k int; rel bigint; relp bigint; ln bigint:=0; rp bigint;
begin
  insert into gm.holdings(cid,pid) values(c,buyer),(c,seller) on conflict do nothing;
  -- 사는 쪽
  if bmode='margin' then ln:=amt/2; end if;
  if buyer<>2 then perform gm.pay(buyer,-(amt-ln),'주식 매수'); end if;
  select * into h from gm.holdings where cid=c and pid=buyer;
  k:=least(q,h.short_qty);
  if k>0 then
    relp:=h.short_proceeds*k/h.short_qty; rel:=h.short_margin*k/h.short_qty;
    update gm.holdings set short_qty=short_qty-k,short_proceeds=short_proceeds-relp,short_margin=short_margin-rel,called_at=null where cid=c and pid=buyer;
    update gm.holdings set qty=qty+k where cid=c and pid=2; -- 빌린 주식을 돌려준다
  end if;
  update gm.holdings set qty=qty+q-k, loan=loan+ln, interest_at=case when loan=0 and short_qty=0 then now() else interest_at end where cid=c and pid=buyer;
  -- 파는 쪽
  if smode='short' then
    update gm.holdings set qty=qty-q where cid=c and pid=2;
    update gm.holdings set interest_at=case when short_qty=0 and loan=0 then now() else interest_at end, short_qty=short_qty+q,short_proceeds=short_proceeds+net,short_margin=short_margin+amt/2 where cid=c and pid=seller;
    perform gm.pay(seller,net,'공매도');
  else
    update gm.holdings set qty=qty-q where cid=c and pid=seller;
    if seller<>2 then
      select loan into rp from gm.holdings where cid=c and pid=seller; rp:=least(rp,net);
      update gm.holdings set loan=loan-rp where cid=c and pid=seller;
      perform gm.pay(seller,net-rp,'주식 매도');
    end if;
  end if;
  update gm.meta set tax=tax+tx where true;
  insert into gm.trades(cid,price,qty,buyer,seller) values(c,pr,q,buyer,seller);
  update gm.companies set last_price=pr where id=c;
end $$;

-- 가격, 시간 순서로 체결하고 남은 수량을 돌려준다
create function gm.match(p bigint,c text,sd text,pr int,q int,md text) returns int language plpgsql set search_path='' as $$
declare o gm.orders; n int;
begin
  while q>0 loop
    select * into o from gm.orders where cid=c and pid<>p and side=case sd when 'buy' then 'sell' else 'buy' end
      and case sd when 'buy' then price<=pr else price>=pr end
      order by case sd when 'buy' then price else -price end, id limit 1;
    exit when not found;
    n:=least(q,o.qty);
    if n=o.qty then delete from gm.orders where id=o.id;
    else update gm.orders set qty=qty-n, hold=(hold*(qty-n)+qty-1)/qty where id=o.id; end if;
    if sd='buy' then perform gm.settle(c,p,md,o.pid,o.mode,o.price,n);
    else perform gm.settle(c,o.pid,o.mode,p,md,o.price,n); end if;
    q:=q-n;
  end loop;
  return q;
end $$;

-- 강제 청산 ----------------------------------------------------------
create function gm.force(p bigint,c text) returns void language plpgsql set search_path='' as $$
declare h gm.holdings; lp int; q int; r int; px int; k bigint; sp bigint; tk int;
begin
  delete from gm.orders where pid=p and cid=c;
  select last_price,tick into lp,tk from gm.companies where id=c;
  select * into h from gm.holdings where cid=c and pid=p;
  if h.loan>0 then
    px:=greatest(tk,(lp*9/10/tk)*tk); q:=least(h.qty,ceil(h.loan/(px*0.998))::int);
    r:=gm.match(p,c,'sell',px,q,'cash');
    if r>0 then perform gm.settle(c,2,'cash',p,'cash',px,r); end if;
    select * into h from gm.holdings where cid=c and pid=p;
    if h.loan>0 and h.qty=0 then -- 모자란 돈은 가진 현금까지만, 나머지는 거래소가 메운다
      k:=greatest(0,least(h.loan,gm.free_cash(p)));
      if k>0 then perform gm.pay(p,-k,'신용 상환'); end if;
      update gm.holdings set loan=0 where cid=c and pid=p;
    end if;
    perform gm.news((select name from gm.players where id=p)||'의 신용 주식이 반대매매됐다.');
  end if;
  if h.short_qty>0 then
    q:=h.short_qty; px:=(lp*11/10/tk+1)*tk;
    update gm.players set cash=cash+px::bigint*q where id=p; -- 정산 중 음수 방지용 임시 한도
    r:=gm.match(p,c,'buy',px,q,'cash');
    foreach sp in array array[3,2]::bigint[] loop -- 호가가 모자라면 AI 물량에서 채운다
      select least(r,qty) into k from gm.holdings where cid=c and pid=sp;
      if coalesce(k,0)>0 then perform gm.settle(c,p,'cash',sp,'cash',px,k::int); r:=r-k; end if;
    end loop;
    update gm.players set cash=greatest(0,cash-px::bigint*q) where id=p;
    perform gm.news((select name from gm.players where id=p)||'의 공매도가 강제 환매됐다.');
  end if;
  update gm.holdings set called_at=null where cid=c and pid=p;
end $$;

-- 표결 마감 ----------------------------------------------------------
create function gm.close_votes() returns void language plpgsql set search_path='' as $$
declare v gm.votes; y bigint; n bigint; ok boolean; co gm.companies; nm text;
begin
  for v in select * from gm.votes where not closed and closes_at<=now() loop
    select * into co from gm.companies where id=v.cid;
    select coalesce(sum(b.shares) filter(where b.choice='yes'),0),coalesce(sum(b.shares) filter(where b.choice='no'),0) into y,n
      from gm.ballots b join gm.players p on p.id=b.pid where b.vote_id=v.id and not p.npc;
    update gm.ballots set choice=case when y>n then 'yes' else 'no' end where vote_id=v.id and pid in(2,3);
    select coalesce(sum(shares),0)>=co.total/2+1 into ok from gm.ballots where vote_id=v.id and choice='yes';
    update gm.votes set closed=true,passed=ok where id=v.id;
    select name into nm from gm.players where id=v.proposer;
    if ok then update gm.companies set ceo=v.proposer where id=v.cid;
      perform gm.news(co.name||' 대표 해임안 가결. 새 대표는 '||coalesce(nm,'공석')||'.');
    else perform gm.news(co.name||' 대표 해임안 부결. 지금 대표가 자리를 지켰다.'); end if;
    perform gm.bump();
  end loop;
end $$;

-- 1분마다 한 번: 이자, 담보 점검, 시장조성 호가 -------------------------
create function gm.tick() returns void language plpgsql set search_path='' as $$
declare c gm.companies; h gm.holdings; f numeric; i int; b int; q int; d int; fee bigint; ratio numeric; left_ int;
begin
  if (select last_tick from gm.meta)>now()-interval '60 seconds' then return; end if;
  update gm.meta set last_tick=now() where true;
  for h in select * from gm.holdings where (loan>0 or short_qty>0) order by cid,pid loop
    select * into c from gm.companies where id=h.cid;
    d:=floor(extract(epoch from now()-h.interest_at)/14400);
    if d>0 then
      fee:=least(h.short_margin,h.short_qty::bigint*c.last_price*d/1000);
      update gm.holdings set loan=loan+loan*d/1000,short_margin=short_margin-fee,interest_at=interest_at+d*interval '4 hours' where cid=h.cid and pid=h.pid returning * into h;
      if fee>0 then perform gm.pay(h.pid,-fee,'주식 대여료'); end if;
    end if;
    -- 신용 130%, 공매도 120% 아래면 3영업일(12시간) 유예. 105% 아래면 바로 청산
    if h.loan>0 then ratio:=h.qty::numeric*c.last_price/h.loan/1.3; else ratio:=(h.short_proceeds+h.short_margin)::numeric/(h.short_qty::bigint*c.last_price)/1.2; end if;
    if ratio>=1 then if h.called_at is not null then update gm.holdings set called_at=null where cid=h.cid and pid=h.pid; end if;
    elsif ratio*(case when h.loan>0 then 1.3 else 1.2 end)<1.05 or h.called_at<now()-interval '12 hours' then perform gm.force(h.pid,h.cid);
    elsif h.called_at is null then update gm.holdings set called_at=now() where cid=h.cid and pid=h.pid; end if;
  end loop;
  for c in select * from gm.companies loop
    if c.ref_day<>gm.day() then update gm.companies set ref_day=gm.day(),ref_price=last_price where id=c.id returning * into c; end if;
    f:=c.fair*0.7+c.last_price*0.3; f:=f*(1+(random()-0.5)*0.03)+(2000-f)*0.01;
    f:=greatest(c.ref_price*0.75,least(c.ref_price*1.25,greatest(100,f)));
    update gm.companies set fair=f where id=c.id;
    delete from gm.orders where cid=c.id and pid=2;
    b:=round(f/10)*10;
    for i in 1..4 loop
      q:=20+floor(random()*9)::int*10;
      left_:=gm.match(2,c.id,'buy',b-10*i,q,'cash');
      if left_>0 then insert into gm.orders(cid,pid,side,mode,price,qty) values(c.id,2,'buy','cash',b-10*i,left_); end if;
      q:=least(20+floor(random()*9)::int*10,gm.free_shares(2,c.id));
      if q>0 then left_:=gm.match(2,c.id,'sell',b+10*i,q,'cash');
        if left_>0 then insert into gm.orders(cid,pid,side,mode,price,qty) values(c.id,2,'sell','cash',b+10*i,left_); end if; end if;
    end loop;
  end loop;
  delete from gm.runs where started_at<now()-interval '1 day';
  delete from gm.trades where id<(select max(id)-5000 from gm.trades);
  delete from gm.ledger where at<now()-interval '14 days';
  delete from gm.feed where id<(select max(id)-500 from gm.feed);
  perform gm.bump();
end $$;

-- 공개 함수 -----------------------------------------------------------
create function gm.new_token(p bigint) returns text language plpgsql set search_path='' as $$
declare t text:=encode(extensions.gen_random_bytes(24),'hex'); begin
  insert into gm.tokens(hash,pid) values(extensions.digest(t,'sha256'),p);
  delete from gm.tokens where pid=p and hash not in(select hash from gm.tokens where pid=p order by created_at desc limit 5);
  return t; end $$;

create function public.gm_join(p_name text,p_pw text) returns jsonb language plpgsql security definer set search_path='' as $$
declare nm text:=btrim(coalesce(p_name,'')); k text; p bigint;
begin
  if nm !~ '^[가-힣A-Za-z0-9_]{2,10}$' then return gm.fail('이름은 한글, 영문, 숫자로 2~10자예요.'); end if;
  if char_length(coalesce(p_pw,'')) not between 6 and 60 then return gm.fail('비밀번호는 6자 이상이어야 해요.'); end if;
  if (select count(*) from gm.players where created_at>now()-interval '1 hour')>=200 then return gm.fail('지금 가입이 몰렸어요. 잠시 뒤에 해 주세요.'); end if;
  k:=lower(nm); if k='낭만경제일보' then return gm.fail('쓸 수 없는 이름이에요.'); end if;
  insert into gm.players(name,name_key,pw) values(nm,k,extensions.crypt(p_pw,extensions.gen_salt('bf',8))) on conflict(name_key) do nothing returning id into p;
  if p is null then return gm.fail('이미 있는 이름이에요.'); end if;
  perform gm.news(nm||', 지하철역 앞에서 0원으로 첫날을 시작했다.'); perform gm.bump();
  return jsonb_build_object('ok',true,'token',gm.new_token(p),'name',nm);
end $$;

create function public.gm_login(p_name text,p_pw text) returns jsonb language plpgsql security definer set search_path='' as $$
declare p gm.players;
begin
  select * into p from gm.players where name_key=lower(btrim(coalesce(p_name,''))) and not npc for update;
  if not found then return gm.fail('이름이나 비밀번호가 달라요.'); end if;
  if p.locked_until>now() then return gm.fail('여러 번 틀렸어요. 5분 뒤에 다시 해 주세요.'); end if;
  if extensions.crypt(left(coalesce(p_pw,''),60),p.pw)<>p.pw then
    update gm.players set fails=(fails+1)%5,locked_until=case when fails>=4 then now()+interval '5 minutes' end where id=p.id;
    return gm.fail('이름이나 비밀번호가 달라요.'); end if;
  update gm.players set fails=0,locked_until=null where id=p.id;
  return jsonb_build_object('ok',true,'token',gm.new_token(p.id),'name',p.name);
end $$;

create function public.gm_state(p_token text,p_rev bigint default 0) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); r bigint; v gm.votes; vj jsonb; rk jsonb; c gm.companies;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.')||'{"auth":false}'; end if;
  if (select last_tick from gm.meta)<=now()-interval '60 seconds' or exists(select 1 from gm.votes where not closed and closes_at<=now()) then
    perform gm.lock(); perform gm.close_votes(); perform gm.tick(); end if;
  update gm.players set seen_at=now() where id=me and seen_at<now()-interval '30 seconds';
  select rev into r from gm.meta;
  if r=p_rev then return jsonb_build_object('ok',true,'rev',r,'same',true); end if;
  select * into c from gm.companies where id='saebyeok';
  select * into v from gm.votes where cid=c.id order by id desc limit 1;
  if v.id is not null then
    select jsonb_build_object('id',v.id,'title',v.title,'total',c.total,'threshold',c.total/2+1,'closed',v.closed,'passed',v.passed,'closes_in',greatest(0,ceil(extract(epoch from v.closes_at-now()))),
      'yes',coalesce(sum(shares) filter(where choice='yes'),0),'no',coalesce(sum(shares) filter(where choice='no'),0),'abstain',coalesce(sum(shares) filter(where choice='abstain'),0),'pending',coalesce(sum(shares) filter(where choice is null),0),
      'my_votes',coalesce(sum(shares) filter(where pid=me),0),'my_choice',coalesce(max(choice) filter(where pid=me),'')) into vj from gm.ballots where vote_id=v.id;
  end if;
  with w as(select p.id,p.name,p.cash,gm.worth(p.id) n,p.seen_at>now()-interval '90 seconds' o from gm.players p where not p.npc), k as(select *,rank() over(order by n desc) k from w)
  select jsonb_build_object('list',coalesce((select jsonb_agg(jsonb_build_object('rank',k,'name',name,'net_worth',n,'cash',cash,'online',o,'me',id=me) order by k,id) from (select * from k order by k,id limit 50) q),'[]'),
    'mine',(select k from k where id=me),'count',(select count(*) from k),'online',(select count(*) from k where o)) into rk;
  return jsonb_build_object('ok',true,'rev',r,
    'me',(select jsonb_build_object('id',p.id,'name',p.name,'cash',p.cash,'free',gm.free_cash(p.id),'net_worth',gm.worth(p.id)) from gm.players p where p.id=me),
    'pos',coalesce((select to_jsonb(h)-'pid'-'interest_at' from gm.holdings h where h.pid=me and h.cid=c.id),'{}'),
    'orders',coalesce((select jsonb_agg(jsonb_build_object('id',id,'side',side,'mode',mode,'price',price,'qty',qty) order by id desc) from gm.orders where pid=me),'[]'),
    'company',jsonb_build_object('id',c.id,'name',c.name,'total_shares',c.total,'last_price',c.last_price,'ref_price',c.ref_price,'ceo',(select name from gm.players where id=c.ceo),'ceo_me',c.ceo=me),
    'asks',coalesce((select jsonb_agg(jsonb_build_object('price',price,'qty',q) order by price) from(select price,sum(qty) q from gm.orders where cid=c.id and side='sell' group by price order by price limit 4) x),'[]'),
    'bids',coalesce((select jsonb_agg(jsonb_build_object('price',price,'qty',q) order by price desc) from(select price,sum(qty) q from gm.orders where cid=c.id and side='buy' group by price order by price desc limit 4) x),'[]'),
    'vote',coalesce(vj,'null'),'ranking',rk,
    'feed',coalesce((select jsonb_agg(jsonb_build_object('id',id,'kind',kind,'who',who,'body',body,'me',pid=me) order by id) from(select * from gm.feed order by id desc limit 30) x),'[]'));
end $$;

create function public.gm_scavenge_start(p_token text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); it jsonb:='[]'; i int; x int; t int; r uuid;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  perform 1 from gm.players where id=me for update;
  update gm.players set runs=case when runs_day=gm.day() then runs else 0 end,runs_day=gm.day() where id=me;
  if (select runs from gm.players where id=me)>=80 then return gm.fail('오늘 골목은 다 훑었어요. 다음 영업일에 다시 채워져요.'); end if;
  update gm.runs set done=true where pid=me and not done;
  for i in 1..7+floor(random()*2)::int loop -- 0폐지 1폐지더미 2고철 3고철뭉치 4구리선 5선풍기 6카드, 가중치 5 4 4 3 2 2 1
    x:=floor(random()*21); t:=case when x<5 then 0 when x<9 then 1 when x<13 then 2 when x<16 then 3 when x<18 then 4 when x<20 then 5 else 6 end;
    it:=it||to_jsonb(t);
  end loop;
  insert into gm.runs(pid,items) values(me,it) returning id into r;
  update gm.players set runs=runs+1 where id=me;
  return jsonb_build_object('ok',true,'run',r,'items',it);
end $$;

-- p_placed = [[물건 번호, 가로 칸, 세로 칸], ...]. 손수레에 실제로 들어가는지 서버가 다시 잰다
create function public.gm_scavenge_finish(p_token text,p_run uuid,p_placed jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); r gm.runs; e jsonb; i int; x int; y int; t int; a int; b int; used boolean[]:=array_fill(false,array[16]); seen int[]:='{}'; pay_ bigint:=0;
  ws int[]:='{2,2,1,2,1,2,1}'; hs int[]:='{1,2,1,1,1,2,1}'; vals int[]:='{480,1080,600,1200,2400,2000,300}';
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  select * into r from gm.runs where id=p_run and pid=me for update;
  if not found or r.done then return gm.fail('이미 끝난 수색이에요.'); end if;
  update gm.runs set done=true where id=r.id;
  if r.started_at<now()-interval '60 seconds' then return gm.fail('시간이 너무 지나 수색이 무효가 됐어요.'); end if;
  if jsonb_typeof(p_placed) is distinct from 'array' or jsonb_array_length(p_placed)>16 then return gm.fail('손수레를 확인할 수 없어요.'); end if;
  if jsonb_array_length(p_placed)>0 and r.started_at>now()-jsonb_array_length(p_placed)*interval '0.35 seconds' then return gm.fail('너무 빨라요.'); end if;
  for e in select value from jsonb_array_elements(p_placed) loop
    i:=(e->>0)::int; x:=(e->>1)::int; y:=(e->>2)::int;
    if i is null or x is null or y is null or i<0 or i>=jsonb_array_length(r.items) or i=any(seen) then return gm.fail('손수레를 확인할 수 없어요.'); end if;
    seen:=seen||i; t:=(r.items->>i)::int+1;
    if x<0 or y<0 or x+ws[t]>4 or y+hs[t]>4 then return gm.fail('손수레 밖으로 나갔어요.'); end if;
    for a in x..x+ws[t]-1 loop for b in y..y+hs[t]-1 loop
      if used[b*4+a+1] then return gm.fail('물건이 겹쳤어요.'); end if; used[b*4+a+1]:=true; end loop; end loop;
    pay_:=pay_+vals[t];
  end loop;
  if pay_>0 then perform gm.lock(); perform gm.pay(me,pay_,'골목 수색'); perform gm.bump(); end if;
  return jsonb_build_object('ok',true,'pay',pay_);
exception when invalid_text_representation or numeric_value_out_of_range then return gm.fail('손수레를 확인할 수 없어요.');
end $$;

create function public.gm_order(p_token text,p_company text,p_side text,p_price int,p_qty int,p_mode text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); c gm.companies; h gm.holdings; cost bigint; need bigint:=0; free bigint; r int; cov int; rel bigint; f int;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  if p_side is null or p_mode is null or (p_side,p_mode) not in(('buy','cash'),('buy','margin'),('sell','cash'),('sell','short')) then return gm.fail('알 수 없는 주문이에요.'); end if;
  if p_price is null or p_price<1 or p_price>100000000 then return gm.fail('가격을 확인해 주세요.'); end if;
  if p_qty is null or p_qty<1 or p_qty>1000000 then return gm.fail('수량을 확인해 주세요.'); end if;
  perform gm.lock(); perform gm.advance();
  select * into c from gm.companies where id=p_company; if not found then return gm.fail('없는 종목이에요.'); end if;
  if p_price%c.tick<>0 then return gm.fail('가격은 '||c.tick||'원 단위예요.'); end if;
  if c.kind='stock' and (p_price>c.ref_price*1.3 or p_price<c.ref_price*0.7) then return gm.fail('오늘 가격 제한은 '||gm.won(ceil(c.ref_price*0.7/c.tick)::bigint*c.tick)||'원부터 '||gm.won(floor(c.ref_price*1.3/c.tick)::bigint*c.tick)||'원까지예요.'); end if;
  if c.kind<>'stock' and (p_price>c.last_price*1.5 or p_price<c.last_price*0.5) then return gm.fail('현재가에서 너무 먼 가격이에요.'); end if;
  if (select count(*) from gm.orders where pid=me)>=20 then return gm.fail('걸어 둔 주문이 20개예요. 먼저 취소해 주세요.'); end if;
  if exists(select 1 from gm.orders where pid=me and cid=c.id and side<>p_side and case p_side when 'buy' then price<=p_price else price>=p_price end) then return gm.fail('내가 낸 반대편 주문과 만나는 가격이에요.'); end if;
  select * into h from gm.holdings where cid=c.id and pid=me;
  cost:=p_price::bigint*p_qty; free:=gm.free_cash(me);
  if p_side='buy' then
    if p_mode='margin' then
      if coalesce(h.short_qty,0)>0 then return gm.fail('공매도한 주식을 먼저 갚아 주세요.'); end if;
      if exists(select 1 from gm.orders where pid=me and cid=c.id and mode='short') then return gm.fail('걸어 둔 공매도 주문을 먼저 취소해 주세요.'); end if;
      need:=cost/2;
    else
      cov:=greatest(0,least(p_qty,coalesce(h.short_qty,0)-coalesce((select sum(qty) from gm.orders where pid=me and cid=c.id and side='buy'),0)::int));
      rel:=case when cov>0 then (h.short_proceeds+h.short_margin)*cov/h.short_qty else 0 end;
      need:=greatest(0,cost-rel);
    end if;
    if free<need then return gm.fail('현금이 모자라요. '||gm.won(need)||'원이 필요하고 '||gm.won(greatest(0,free))||'원을 쓸 수 있어요.'); end if;
  elsif p_mode='cash' then
    f:=gm.free_shares(me,c.id); if f<p_qty then return gm.fail('팔 수 있는 주식은 '||gm.won(greatest(0,f))||'주예요.'); end if;
  else
    if coalesce(h.qty,0)>0 or coalesce(h.loan,0)>0 then return gm.fail('가진 주식이 있으면 공매도할 수 없어요.'); end if;
    if exists(select 1 from gm.orders where pid=me and cid=c.id and side='buy') then return gm.fail('걸어 둔 매수 주문을 먼저 취소해 주세요.'); end if;
    if p_price<c.last_price then return gm.fail('공매도는 현재가 '||gm.won(c.last_price)||'원보다 낮게 팔 수 없어요.'); end if;
    f:=gm.free_shares(2,c.id); if f<p_qty then return gm.fail('지금 빌릴 수 있는 주식은 '||gm.won(greatest(0,f))||'주예요.'); end if;
    need:=cost/2; if free<need then return gm.fail('증거금이 모자라요. '||gm.won(need)||'원이 필요하고 '||gm.won(greatest(0,free))||'원을 쓸 수 있어요.'); end if;
  end if;
  r:=gm.match(me,c.id,p_side,p_price,p_qty,p_mode);
  if r>0 then insert into gm.orders(cid,pid,side,mode,price,qty,hold) values(c.id,me,p_side,p_mode,p_price,r,(need*r+p_qty-1)/p_qty); end if;
  if (p_qty-r)::bigint*p_price>=500000 then perform gm.news((select name from gm.players where id=me)||', '||c.name||' '||gm.won(p_qty-r)||case c.kind when 'stock' then '주를 ' else '개를 ' end||case p_side when 'buy' then '사들였다.' else '팔았다.' end); end if;
  perform gm.bump();
  return jsonb_build_object('ok',true,'filled',p_qty-r,'msg',case when r=0 then gm.won(p_qty)||'주가 모두 체결됐어요.' when r<p_qty then gm.won(p_qty-r)||'주가 체결됐고 '||gm.won(r)||'주는 호가창에 남았어요.' else '주문 '||gm.won(p_qty)||'주가 호가창에 올라갔어요.' end);
end $$;

create function public.gm_cancel(p_token text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); n int;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  perform gm.lock(); delete from gm.orders where pid=me; get diagnostics n=row_count;
  if n=0 then return gm.fail('걸어 둔 주문이 없어요.'); end if;
  perform gm.bump(); return jsonb_build_object('ok',true,'msg','걸어 둔 주문 '||n||'건을 취소했어요.');
end $$;

create function public.gm_propose(p_token text,p_company text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); c gm.companies; q int; v bigint; t timestamptz;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  perform gm.lock(); perform gm.close_votes();
  select * into c from gm.companies where id=p_company; if not found then return gm.fail('없는 회사예요.'); end if;
  if c.ceo=me then return gm.fail('이미 대표예요.'); end if;
  select qty into q from gm.holdings where cid=c.id and pid=me;
  if c.kind<>'stock' then return gm.fail('코인에는 주주총회가 없어요.'); end if;
  if coalesce(q,0)<c.total/100 then return gm.fail('주식 '||gm.won(c.total/100)||'주(1%)가 있어야 안건을 낼 수 있어요.'); end if;
  if exists(select 1 from gm.votes where cid=c.id and not closed) then return gm.fail('이미 진행 중인 표결이 있어요.'); end if;
  select max(closes_at) into t from gm.votes where cid=c.id and proposer=me;
  if t>now()-interval '30 minutes' then return gm.fail('같은 안건은 30분 뒤에 다시 낼 수 있어요.'); end if;
  insert into gm.votes(cid,proposer,target,title,closes_at) values(c.id,me,c.ceo,'대표 해임안',now()+interval '10 minutes') returning id into v;
  insert into gm.ballots(vote_id,pid,shares,choice) select v,pid,qty,case when pid=me then 'yes' when pid=c.ceo then 'no' when pid not in(2,3) and (select npc from gm.players where id=pid) then 'abstain' end from gm.holdings where cid=c.id and qty>0;
  perform gm.news((select name from gm.players where id=me)||', '||c.name||' 대표 해임안을 냈다. 10분 뒤 마감.'); perform gm.bump();
  return jsonb_build_object('ok',true,'msg','안건을 냈어요. 10분 뒤에 마감돼요.');
end $$;

create function public.gm_vote(p_token text,p_company text,p_choice text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); v gm.votes; n int;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  if p_choice is null or p_choice not in('yes','no','abstain') then return gm.fail('찬성, 반대, 기권 중에서 골라 주세요.'); end if;
  perform gm.lock(); perform gm.close_votes();
  select * into v from gm.votes where cid=p_company and not closed; if not found then return gm.fail('진행 중인 표결이 없어요.'); end if;
  update gm.ballots set choice=p_choice where vote_id=v.id and pid=me; get diagnostics n=row_count;
  if n=0 then return gm.fail('안건이 나올 때 주식이 없어서 이번에는 투표할 수 없어요.'); end if;
  perform gm.bump(); return jsonb_build_object('ok',true,'msg','투표했어요. 마감 전에는 바꿀 수 있어요.');
end $$;

create function public.gm_chat(p_token text,p_body text) returns jsonb language plpgsql security definer set search_path='' as $$
declare me bigint:=gm.who(p_token); b text:=btrim(regexp_replace(coalesce(p_body,''),'[[:cntrl:]]+',' ','g')); p gm.players;
begin
  if me is null then return gm.fail('다시 로그인해 주세요.'); end if;
  if char_length(b) not between 1 and 80 then return gm.fail('80자까지 쓸 수 있어요.'); end if;
  select * into p from gm.players where id=me for update;
  if p.last_chat>now()-interval '2 seconds' then return gm.fail('조금 천천히 보내 주세요.'); end if;
  update gm.players set last_chat=now() where id=me;
  insert into gm.feed(kind,pid,who,body) values('chat',me,p.name,b); perform gm.bump();
  return jsonb_build_object('ok',true);
end $$;

-- 권한: 밖에서는 gm_* 여덟 개 공개 함수만 부를 수 있다
revoke all on all functions in schema gm from public;
do $$ declare f record; begin for f in select p.oid::regprocedure s from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'gm\_%' loop
  execute format('revoke all on function %s from public',f.s); execute format('grant execute on function %s to anon,authenticated',f.s); end loop; end $$;
