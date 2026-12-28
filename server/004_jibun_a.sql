-- 지분전쟁 1부: 가입 설정, 회사 매출, 고용과 연봉 협상, 수주 입찰, 생활, 집, 은행
-- 게임 한 달 = 현실 4시간(gm.day). 돈은 초당으로 흐르고, 접속하지 않은 시간은 8시간까지만 쌓인다.
alter table gm.players add column path text check(path in('founder','employee')), add column stats jsonb not null default '{}', add column passive text,
  add column home int not null default 1, add column home_deposit bigint not null default 0, add column landlord bigint, add column rent_day bigint not null default 0, add column rent_miss int not null default 0,
  add column act_day bigint not null default 0, add column acts int not null default 0, add column credit int not null default 600,
  add column loan bigint not null default 0 check(loan>=0), add column deposit bigint not null default 0 check(deposit>=0), add column firm_id bigint, add column rumor_at timestamptz;

create table gm.inds(id text primary key, name text not null, s1 text not null, s2 text not null, setup bigint not null, note text not null, style text not null, demand numeric not null default 1, target numeric not null default 1, ref numeric not null default 1, ref_day bigint not null default 0, ord int not null);
insert into gm.inds(id,name,s1,s2,setup,note,style,ord) values
('it','IT 서비스','dev','sales',1800000,'개발 능력이 높은 인재 한 명이 매출을 크게 올려요. 핵심 직원이 나가면 크게 흔들려요.','꾸준 + 수주',1),
('si','SI','dev','talk',2000000,'큰 일감을 따내는 싸움이에요. 말이 통해야 계약이 돼요.','수주 중심',2),
('game','게임','dev','num',2500000,'흥행하면 크게 벌고 아니면 버텨야 해요.','들쭉날쭉',3),
('security','보안','dev','num',2200000,'사고가 터질수록 수요가 올라요.','꾸준',4),
('build','건설','craft','body',4000000,'인원이 곧 매출이에요. 차리는 돈이 많이 들어요.','수주 중심',5),
('interior','인테리어','craft','sales',2500000,'손기술 좋은 사람이 일을 빨리 끝내요.','꾸준 + 수주',6),
('realtor','부동산 중개','talk','sales',1500000,'말빨로 벌어요. 땅값이 뛸 때 바빠져요.','꾸준',7),
('logistics','물류·배송','body','sales',3500000,'체력 좋은 직원이 많을수록 빨라요.','꾸준',8),
('garage','자동차 정비','craft','body',3000000,'기술자 한 명의 손이 매출이에요.','꾸준',9),
('parts','부품 제조','craft','num',3800000,'설비를 올릴수록 남는 장사예요.','꾸준 + 수주',10),
('food','식품 제조','craft','sales',3200000,'설비와 영업이 같이 가야 해요.','꾸준',11),
('cafe','카페·요식','sales','body',2800000,'손님 응대가 매출이에요.','꾸준',12),
('retail','편의점·유통','sales','num',3000000,'재고를 잘 보는 사람이 이겨요.','꾸준',13),
('shop','쇼핑몰','sales','dev',1500000,'적은 돈으로 차릴 수 있어요.','들쭉날쭉',14),
('fashion','패션','sales','talk',2000000,'유행을 타면 매출이 뛰어요.','들쭉날쭉',15),
('ad','광고·마케팅','talk','sales',1600000,'말로 파는 일이에요. 재료비가 없어요.','수주 중심',16),
('enter','엔터','talk','body',3000000,'스타 한 명이 회사를 먹여 살려요.','들쭉날쭉',17),
('media','미디어','talk','dev',2200000,'조회 수가 돈이에요.','들쭉날쭉',18),
('edu','교육·학원','talk','num',1800000,'강사 실력이 곧 수강생이에요.','꾸준',19),
('finance','금융·대부','num','talk',3500000,'숫자에 강한 사람이 필요해요.','꾸준',20),
('bio','바이오','num','dev',4000000,'오래 걸리지만 터지면 커요.','들쭉날쭉',21),
('energy','에너지','craft','num',4000000,'설비가 전부예요.','꾸준',22),
('farm','농수산','body','craft',2000000,'몸으로 버는 일이에요.','꾸준',23),
('travel','여행·숙박','talk','sales',2200000,'도시 사건에 크게 흔들려요.','들쭉날쭉',24);

create table gm.firms(id bigint generated always as identity primary key, owner bigint references gm.players, name text not null, name_key text not null unique, ind text not null references gm.inds,
  vault bigint not null default 0, equip int not null default 1, rep numeric not null default 1, office int not null default 1, deposit bigint not null default 0, total int not null default 10000,
  cid text references gm.companies, acc_at timestamptz not null default now(), month bigint not null, m_net numeric not null default 0, last_net bigint not null default 0, good_months int not null default 0,
  apps jsonb not null default '[]', apps_day bigint not null default 0, hiring text, frac numeric not null default 0, closed boolean not null default false, created_at timestamptz not null default now());
create index on gm.firms(owner);
create table gm.stakes(firm bigint references gm.firms on delete cascade, pid bigint references gm.players on delete cascade, qty int not null check(qty>=0), primary key(firm,pid));
create index on gm.stakes(pid);
-- 일자리. firm이 있으면 유저 회사, cid가 있으면 NPC 상장사. pid가 없으면 NPC 직원
create table gm.jobs(id bigint generated always as identity primary key, pid bigint unique references gm.players on delete cascade, npc text, stats jsonb, trait text, firm bigint references gm.firms on delete cascade, cid text references gm.companies,
  wage bigint not null, bonus int not null default 0, stock int not null default 0, title int not null default 1, fee bigint not null default 0, ends bigint not null, luck numeric not null default 1, month bigint not null,
  accrued numeric not null default 0, perf numeric not null default 0, acc_at timestamptz not null default now(), check((firm is null)<>(cid is null)));
create index on gm.jobs(firm);
create table gm.offers(id bigint generated always as identity primary key, firm bigint references gm.firms on delete cascade, cid text references gm.companies, pid bigint not null references gm.players on delete cascade,
  boss jsonb not null, emp jsonb not null, turn text not null check(turn in('boss','emp')), round int not null default 1, msgs jsonb not null default '[]', status text not null default 'open', at timestamptz not null default now(), expires timestamptz not null);
create index on gm.offers(pid,status); create index on gm.offers(firm,status);
create table gm.projects(id bigint generated always as identity primary key, ind text not null references gm.inds, client text not null, title text not null, budget bigint not null, need numeric not null, price bigint, firm bigint references gm.firms, npc text, bids int not null default 0,
  closes timestamptz not null, state text not null default 'open', done_at timestamptz, chance numeric);
create index on gm.projects(state,closes); create index on gm.projects(firm);
create table gm.notes(id bigint generated always as identity primary key, pid bigint not null references gm.players on delete cascade, kind text not null, body text not null, link text not null default '', at timestamptz not null default now());
create index on gm.notes(pid,id);
create table gm.dms(id bigint generated always as identity primary key, a bigint not null references gm.players on delete cascade, b bigint not null references gm.players on delete cascade, body text not null, amount bigint not null default 0, at timestamptz not null default now());
create index on gm.dms(a,id); create index on gm.dms(b,id);
create table gm.errs(id bigint generated always as identity primary key, at timestamptz not null default now(), fn text, msg text);

-- 규칙표 ------------------------------------------------------------
create function gm.home_t(n int) returns table(name text,rent bigint,dep bigint,acts int) language sql immutable set search_path='' as $$
  select * from (values('원룸',450000::bigint,0::bigint,5),('투룸',800000,3000000,6),('오피스텔',1300000,8000000,7),('전세 빌라',200000,60000000,8),('아파트',400000,250000000,9),('펜트하우스',1500000,1000000000,11)) v(name,rent,dep,acts) offset n-1 limit 1 $$;
create function gm.office_t(n int) returns table(name text,rent bigint,dep bigint,cap int) language sql immutable set search_path='' as $$
  select * from (values('공유오피스',300000::bigint,0::bigint,2),('지하 사무실',600000,5000000,5),('상가 2층',1500000,20000000,10),('한 층 사무실',4000000,80000000,20),('고층 빌딩',12000000,300000000,40),('자기 사옥',30000000,1000000000,80)) v(name,rent,dep,cap) offset n-1 limit 1 $$;
create function gm.title_n(n int) returns text language sql immutable set search_path='' as $$ select ('{사원,대리,과장,팀장,임원}'::text[])[greatest(1,least(5,n))] $$;
create function gm.stat_n(k text) returns text language sql immutable set search_path='' as $$ select case k when 'dev' then '개발' when 'sales' then '영업' when 'craft' then '손기술' when 'num' then '숫자' when 'talk' then '말빨' else '체력' end $$;
create function gm.note(p bigint,k text,b text,l text default '') returns void language sql set search_path='' as $$ insert into gm.notes(pid,kind,body,link) select p,k,b,l where p is not null $$;
create function gm.pname(p bigint) returns text language sql stable set search_path='' as $$ select name from gm.players where id=p $$;
create function gm.power(st jsonb,i text) returns numeric language sql stable set search_path='' as $$
  select coalesce((st->>s1)::numeric,0)+coalesce((st->>s2)::numeric,0)*0.5 from gm.inds where id=i $$;
create function gm.fit(st jsonb,i text) returns int language sql stable set search_path='' as $$ select least(99,round(gm.power(st,i)/8.2*100))::int $$;
create function gm.unit(i text) returns numeric language sql stable set search_path='' as $$ select 18+setup/500000.0 from gm.inds where id=i $$; -- 능력 1점이 초당 버는 돈
create function gm.co_ind(c gm.companies) returns text language sql immutable set search_path='' as $$
  select case c.sector when 'food' then 'food' when 'logi' then 'logistics' when 'tech' then 'it' when 'game' then 'game' when 'build' then 'build' when 'fin' then 'finance' when 'ent' then 'enter' when 'auto' then 'garage' when 'bio' then 'bio' when 'energy' then 'energy' else 'it' end $$;
create function gm.co_wage(c gm.companies) returns bigint language sql immutable set search_path='' as $$ select (150+(('x'||substr(md5(c.id),1,4))::bit(16)::int%10)*10)*10000::bigint $$;
create function gm.new_luck(f int,ps text) returns numeric language sql volatile set search_path='' as $$ -- 이번 달 운. 궁합이 높을수록 좋은 쪽이 잘 나온다
  select round(greatest(case ps when 'worker' then 0.75 else 0.35 end,least(2.3,(0.6+f*0.006)*(1+gm.rnd()*case ps when 'worker' then 0.18 else 0.33 end))),2) $$;
create function gm.won2(n numeric) returns text language sql immutable set search_path='' as $$ -- 억·만 단위로 읽기 쉽게
  select case when abs(n)>=100000000 then trunc(n/100000000)||'억'||case when trunc(abs(n)%100000000/10000)>0 then ' '||gm.won(trunc(abs(n)%100000000/10000)::bigint)||'만' else '' end||'원'
    when abs(n)>=10000 then gm.won(trunc(n/10000)::bigint)||'만원' else gm.won(trunc(n)::bigint)||'원' end $$;

-- 회사 매출 ----------------------------------------------------------
create function gm.firm_rate(f bigint,out rev numeric,out cost numeric,out pw numeric,out heads int,out rent numeric,out wages numeric,out dem numeric,out eq numeric) language plpgsql stable set search_path='' as $$
declare x gm.firms; u numeric; o numeric; ow numeric; wg numeric; bn numeric; pj numeric;
begin
  select * into x from gm.firms where id=f; u:=gm.unit(x.ind); select demand into dem from gm.inds where id=x.ind;
  select coalesce(gm.power(stats,x.ind),0) into ow from gm.players where id=x.owner and path='founder';
  select count(*),coalesce(sum(j.w),0),coalesce(sum(j.pwr*j.luck),0),coalesce(sum(j.bonus/100.0*j.pwr*j.luck),0) into heads,wg,pj,bn
    from (select jb.luck,jb.bonus,jb.wage/14400.0 w,gm.power(coalesce(jb.stats,p.stats),x.ind) pwr from gm.jobs jb left join gm.players p on p.id=jb.pid where jb.firm=f) j;
  eq:=1+0.06*(x.equip-1); pw:=coalesce(ow,0)+pj; rev:=pw*u*dem*eq*x.rep;
  rent:=(select t.rent from gm.office_t(x.office) t)/14400.0*case when (select passive from gm.players where id=x.owner)='saver' then 0.85 else 1 end;
  wages:=wg+bn*u; cost:=rent+wages;
end $$;

-- 직원 한 명의 초당 급여
create function gm.job_pay(j gm.jobs) returns numeric language sql stable set search_path='' as $$
  select j.wage/14400.0+j.bonus/100.0*j.luck*(select gm.power(coalesce(j.stats,(select stats from gm.players where id=j.pid)),i)*gm.unit(i)
    from (select coalesce((select ind from gm.firms where id=j.firm),(select gm.co_ind(c) from gm.companies c where id=j.cid)) i) q) $$;

create function gm.drop_job(j bigint,why text) returns void language plpgsql set search_path='' as $$
declare x gm.jobs;
begin
  select * into x from gm.jobs where id=j; if not found then return; end if;
  if x.pid is not null and x.accrued>=1 then perform gm.pay(x.pid,trunc(x.accrued)::bigint,'정산 급여'); end if;
  delete from gm.jobs where id=j;
  if x.pid is not null then perform gm.note(x.pid,'job',why,'jobs'); end if;
end $$;

-- 회사 한 곳의 밀린 시간을 정산한다
create function gm.firm_tick(f bigint) returns void language plpgsql set search_path='' as $$
declare x gm.firms; r record; dt numeric; net numeric; have bigint; lack bigint; fr numeric; md bigint:=gm.day(); j gm.jobs; g int;
begin
  select * into x from gm.firms where id=f and not closed for update; if not found then return; end if;
  dt:=least(28800,extract(epoch from now()-x.acc_at)); if dt<0.5 and x.month=md then return; end if;
  select * into r from gm.firm_rate(f); net:=(r.rev-r.cost)*dt+x.frac; fr:=1; have:=x.vault+trunc(net)::bigint;
  if have<0 then -- 금고가 비면 대표 지갑에서 메우고, 그래도 모자라면 급여가 덜 나간다
    lack:=-have; g:=null;
    if x.owner is not null and x.cid is null then
      have:=least(lack,greatest(0,gm.free_cash(x.owner)));
      if have>0 then perform gm.pay(x.owner,-have,'회사 운영비'); lack:=lack-have; end if;
    end if;
    have:=0;
    if lack>0 then fr:=greatest(0,1-lack/greatest(1,r.wages*dt)); x.rep:=greatest(0.6,x.rep-0.01);
      select id into g from gm.jobs where firm=f and pid is null order by random() limit 1;
      if g is not null then perform gm.note(x.owner,'staff',(select npc from gm.jobs where id=g)||' 직원이 급여가 밀려 그만뒀어요.','company'); delete from gm.jobs where id=g; end if;
    end if;
  end if;
  update gm.jobs jb set accrued=accrued+gm.job_pay(jb)*dt*fr,perf=perf+gm.job_pay(jb)*dt,acc_at=now() where jb.firm=f and jb.pid is not null;
  x.m_net:=x.m_net+(r.rev-r.cost)*dt;
  update gm.firms set vault=have,frac=net-trunc(net),acc_at=now(),m_net=x.m_net,rep=x.rep+(1-x.rep)*(1-exp(-0.00001*dt)) where id=f;
  if x.month<>md then
    update gm.firms set month=md,last_net=trunc(x.m_net)::bigint,m_net=0,good_months=case when x.m_net>0 then good_months+1 else 0 end where id=f;
    for j in select * from gm.jobs where firm=f and month<>md loop perform gm.job_month(j.id); end loop;
  end if;
end $$;

-- 달이 바뀌면 월급을 주고 새 운을 뽑는다
create function gm.job_month(jid bigint) returns void language plpgsql set search_path='' as $$
declare j gm.jobs; md bigint:=gm.day(); st jsonb; ps text; i text; f gm.firms; pay_ bigint; ft int; up boolean:=false;
begin
  select * into j from gm.jobs where id=jid; if not found or j.month=md then return; end if;
  if j.firm is not null then select * into f from gm.firms where id=j.firm; i:=f.ind; else select gm.co_ind(c) into i from gm.companies c where id=j.cid; end if;
  if j.pid is null then st:=j.stats; else select stats,passive into st,ps from gm.players where id=j.pid; end if;
  ft:=gm.fit(st,i);
  if j.pid is not null then
    pay_:=trunc(j.accrued)::bigint;
    if pay_>0 then perform gm.pay(j.pid,pay_,'월급'); end if;
    if j.stock>0 and f.id is not null then
      if f.cid is null then insert into gm.stakes(firm,pid,qty) values(f.id,j.pid,j.stock) on conflict(firm,pid) do update set qty=gm.stakes.qty+j.stock; update gm.firms set total=total+j.stock where id=f.id;
      else -- 상장사는 대표 주식에서 나간다
        perform 1 from gm.holdings where cid=f.cid and pid=f.owner and qty>=j.stock and loan=0;
        if found and gm.free_shares(f.owner,f.cid)>=j.stock then update gm.holdings set qty=qty-j.stock where cid=f.cid and pid=f.owner;
          insert into gm.holdings(cid,pid,qty) values(f.cid,j.pid,j.stock) on conflict(cid,pid) do update set qty=gm.holdings.qty+j.stock; end if;
      end if;
    end if;
    if j.cid is not null and j.title<5 and random()<least(0.6,ft*0.004*j.luck) then up:=true; end if; -- 상장사는 성과로 승진시킨다
    perform gm.note(j.pid,'pay','월급 '||gm.won2(pay_)||' 들어왔어요.'||case when up then ' 그리고 '||gm.title_n(j.title+1)||'(으)로 승진했어요!' else '' end,'home');
  elsif random()<0.05 then
    if f.owner is not null then perform gm.note(f.owner,'staff',j.npc||' 직원이 다른 회사로 옮겼어요.','company'); end if;
    delete from gm.jobs where id=jid; return;
  end if;
  if j.ends<=md and j.pid is not null and j.firm is not null then
    update gm.jobs set accrued=0 where id=jid; perform gm.drop_job(jid,f.name||'와(과) 맺은 계약이 끝났어요. 다시 협상할 수 있어요.');
    perform gm.note(f.owner,'staff',gm.pname(j.pid)||'의 계약이 끝났어요.','company'); return;
  end if;
  update gm.jobs set accrued=0,perf=0,month=md,luck=gm.new_luck(ft,ps),title=title+up::int,wage=case when up then wage*112/100 else wage end,acc_at=greatest(acc_at,now()-interval '8 hours') where id=jid;
end $$;

-- 상장사 직원의 정산
create function gm.job_tick(p bigint) returns void language plpgsql set search_path='' as $$
declare j gm.jobs; dt numeric; k numeric;
begin
  select * into j from gm.jobs where pid=p; if not found then return; end if;
  if j.firm is not null then perform gm.firm_tick(j.firm); return; end if;
  dt:=least(28800,extract(epoch from now()-j.acc_at)); if dt<0.5 and j.month=gm.day() then return; end if;
  select last_price::numeric/ref_price into k from gm.companies where id=j.cid; -- 회사 주가가 좋으면 성과급도 좋다
  update gm.jobs set accrued=accrued+(j.wage/14400.0+(gm.job_pay(j)-j.wage/14400.0)*greatest(0.7,least(1.3,k)))*dt,acc_at=now() where id=j.id;
  if j.month<>gm.day() then perform gm.job_month(j.id); end if;
end $$;

-- 집세, 이자: 한 달에 한 번. 오래 쉬어도 한 달 치만 낸다
create function gm.life_tick(p bigint) returns void language plpgsql set search_path='' as $$
declare x gm.players; md bigint:=gm.day(); r bigint; i bigint; h record;
begin
  select * into x from gm.players where id=p for update; if x.path is null or x.rent_day=md then return; end if;
  if x.rent_day=0 then update gm.players set rent_day=md where id=p; return; end if;
  select * into h from gm.home_t(x.home); r:=h.rent; if x.passive='saver' then r:=r*85/100; end if;
  if x.deposit>0 then update gm.players set deposit=deposit+deposit*3/1000 where id=p; end if;
  if x.loan>0 then i:=x.loan*(case when x.credit>=700 then 15 when x.credit>=500 then 20 else 35 end)/1000; update gm.players set loan=loan+i where id=p; end if;
  if gm.free_cash(p)>=r then
    perform gm.pay(p,-r,'월세'); update gm.players set rent_miss=0,credit=least(900,credit+3) where id=p;
    if x.landlord is not null then perform gm.pay(x.landlord,r,'월세 수입'); perform gm.note(x.landlord,'estate',x.name||'에게서 월세 '||gm.won2(r)||'을 받았어요.','estate'); end if;
  else
    update gm.players set rent_miss=rent_miss+1,credit=greatest(100,credit-40) where id=p returning * into x;
    perform gm.note(p,'home','월세가 밀렸어요. ('||x.rent_miss||' / 3)','life');
    if x.rent_miss>=3 and x.home>1 then
      perform gm.pay(p,x.home_deposit,'보증금 반환'); update gm.players set home=1,home_deposit=0,rent_miss=0,landlord=null,bld=null where id=p;
      perform gm.note(p,'home','퇴거됐어요. 원룸으로 돌아왔어요.','life');
    end if;
  end if;
  update gm.players set rent_day=md where id=p;
end $$;

-- 이(가) 을(를) 와(과) (으)로 를 앞 글자 받침에 맞춘다
create function gm.josa(t text) returns text language plpgsql immutable set search_path='' as $$
declare m text[]; c int; b int; r text;
begin
  while t ~ '(이\(가\)|을\(를\)|와\(과\)|\(으\)로)' loop
    m:=regexp_match(t,'(.?)(이\(가\)|을\(를\)|와\(과\)|\(으\)로)'); c:=coalesce(ascii(nullif(m[1],'')),0); b:=case when c between 44032 and 55203 then (c-44032)%28 when chr(greatest(c,33)) ~ '[013678LMNR]' then 1 else 0 end;
    r:=case m[2] when '이(가)' then case when b>0 then '이' else '가' end when '을(를)' then case when b>0 then '을' else '를' end when '와(과)' then case when b>0 then '과' else '와' end else case when b>0 and b<>8 then '으로' else '로' end end;
    t:=overlay(t placing coalesce(m[1],'')||r from position(coalesce(m[1],'')||m[2] in t) for char_length(coalesce(m[1],'')||m[2]));
  end loop; return t;
end $$;
create or replace function gm.note(p bigint,k text,b text,l text default '') returns void language sql set search_path='' as $$ insert into gm.notes(pid,kind,body,link) select p,k,gm.josa(b),l where p is not null $$;
create or replace function gm.news(b text) returns void language sql set search_path='' as $$ insert into gm.feed(kind,who,body) values('news','낭만경제일보',gm.josa(b)) $$;

-- 공통 도우미 ---------------------------------------------------------
create function gm.ok(m text default '') returns jsonb language sql immutable set search_path='' as $$ select jsonb_build_object('ok',true,'msg',gm.josa(m)) $$;
create function gm.terms(p jsonb) returns jsonb language sql immutable set search_path='' as $$ -- 협상 조건을 정해진 범위로 자른다
  select jsonb_build_object('wage',greatest(500000,least(1000000000,round(coalesce((p->>'wage')::numeric,1800000)/10000)*10000))::bigint,'bonus',greatest(0,least(80,coalesce((p->>'bonus')::numeric,20)))::int,
   'stock',greatest(0,least(200,coalesce((p->>'stock')::numeric,0)))::int,'title',greatest(1,least(5,coalesce((p->>'title')::numeric,1)))::int,'months',greatest(1,least(24,coalesce((p->>'months')::numeric,3)))::int,'fee',greatest(0,least(100000000,coalesce((p->>'fee')::numeric,500000)))::bigint) $$;

-- 가입 설정 -----------------------------------------------------------
create function gm.do_setup(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare x gm.players; s jsonb:=p->'stats'; k text; v numeric; t numeric:=0; st jsonb:='{}'; i gm.inds; nm text; f bigint;
begin
  select * into x from gm.players where id=me for update; if x.path is not null then return gm.fail('이미 시작했어요.'); end if;
  foreach k in array '{dev,sales,craft,num,talk,body}'::text[] loop
    v:=coalesce((s->>k)::numeric,0); if v<0 or v>10 or v<>trunc(v) then return gm.fail('능력치는 0부터 10까지예요.'); end if;
    t:=t+v; st:=st||jsonb_build_object(k,v); end loop;
  if t<>20 then return gm.fail('능력치 20점을 다 나눠 주세요.'); end if;
  if coalesce(p->>'passive','') not in('sense','network','saver','night','heart','worker') then return gm.fail('패시브를 하나 골라 주세요.'); end if;
  if p->>'path'='founder' then
    nm:=btrim(coalesce(p->>'firm','')); if nm !~ '^[가-힣A-Za-z0-9 ]{2,12}$' then return gm.fail('회사 이름은 한글, 영문, 숫자로 2~12자예요.'); end if;
    select * into i from gm.inds where id=p->>'ind'; if not found then return gm.fail('업종을 골라 주세요.'); end if;
    if exists(select 1 from gm.companies where lower(name)=lower(nm)) then return gm.fail('이미 있는 회사 이름이에요.'); end if;
    insert into gm.firms(owner,name,name_key,ind,month) values(me,nm,lower(replace(nm,' ','')),i.id,gm.day()) on conflict(name_key) do nothing returning id into f;
    if f is null then return gm.fail('이미 있는 회사 이름이에요.'); end if;
    insert into gm.stakes values(f,me,10000);
    update gm.players set path='founder',stats=st,passive=p->>'passive',firm_id=f,rent_day=gm.day() where id=me;
    perform gm.pay(me,10000000-i.setup,'정부 창업지원금 (차리는 돈 제외)');
    perform gm.news(x.name||', 창업지원금 1,000만원으로 '||i.name||' 회사 '||nm||'을(를) 세웠다.');
  elsif p->>'path'='employee' then
    update gm.players set path='employee',stats=st,passive=p->>'passive',rent_day=gm.day() where id=me;
    perform gm.news(x.name||', 취업 시장에 나왔다.');
  else return gm.fail('창업할지 취직할지 골라 주세요.'); end if;
  return gm.ok();
end $$;

-- 고용과 연봉 협상 ------------------------------------------------------
create function gm.offer_line(o bigint,w text,b text) returns void language sql set search_path='' as $$
  update gm.offers set msgs=(select coalesce(jsonb_agg(e order by n),'[]') from (select e,n from jsonb_array_elements(msgs||jsonb_build_array(jsonb_build_object('who',w,'body',b))) with ordinality q(e,n) order by n desc limit 12) z) where id=o $$;

create function gm.do_offer(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$ -- 회사에 지원하거나, 사람에게 고용을 제안한다
declare x gm.players; f gm.firms; c gm.companies; t jsonb; o bigint; you gm.players; base bigint; j gm.jobs;
begin
  select * into x from gm.players where id=me;
  if p ? 'to' then
    select * into f from gm.firms where id=x.firm_id and owner=me and not closed; if not found then return gm.fail('회사가 있어야 사람을 뽑을 수 있어요.'); end if;
    select * into you from gm.players where name_key=lower(btrim(p->>'to')) and not npc and path is not null; if not found then return gm.fail('그런 사람이 없어요.'); end if;
    if you.id=me then return gm.fail('나에게는 제안할 수 없어요.'); end if;
    if you.path='founder' then return gm.fail('사장은 고용할 수 없어요.'); end if;
    if exists(select 1 from gm.jobs where pid=you.id and firm=f.id) then return gm.fail('이미 우리 직원이에요.'); end if;
    t:=gm.terms(p->'terms');
    if exists(select 1 from gm.offers where firm=f.id and pid=you.id and status='open') then return gm.fail('이미 협상 중이에요.'); end if;
    insert into gm.offers(firm,pid,boss,emp,turn,expires) values(f.id,you.id,t,t,'emp',now()+interval '24 hours') returning id into o;
    perform gm.offer_line(o,x.name,'우리 회사에서 같이 일해요.'); perform gm.note(you.id,'offer',f.name||'에서 고용 제안이 왔어요. 월 '||gm.won2((t->>'wage')::numeric),'offer:'||o);
    select * into j from gm.jobs where pid=you.id and firm is not null;
    if found then perform gm.note((select owner from gm.firms where id=j.firm),'scout',f.name||'이(가) 우리 직원 '||you.name||'에게 연봉을 제안했어요.','company'); end if;
  else
    if x.path<>'employee' then return gm.fail('회사를 접어야 취직할 수 있어요.'); end if;
    if (select count(*) from gm.offers where pid=me and status='open')>=5 then return gm.fail('협상은 한 번에 다섯 곳까지예요.'); end if;
    if p ? 'firm' then
      select * into f from gm.firms where id=(p->>'firm')::bigint and not closed; if not found or f.owner is null then return gm.fail('지금 지원할 수 없는 회사예요.'); end if;
      if exists(select 1 from gm.offers where firm=f.id and pid=me and status='open') then return gm.fail('이미 협상 중이에요.'); end if;
      t:=gm.terms(p->'terms'); insert into gm.offers(firm,pid,boss,emp,turn,expires) values(f.id,me,t,t,'boss',now()+interval '24 hours') returning id into o;
      perform gm.offer_line(o,x.name,'지원합니다. 조건 봐 주세요.'); perform gm.note(f.owner,'offer',x.name||'이(가) 우리 회사에 지원했어요.','offer:'||o);
    else
      select * into c from gm.companies where id=p->>'cid' and kind='stock' and sector<>'user'; if not found then return gm.fail('없는 회사예요.'); end if;
      if exists(select 1 from gm.offers where cid=c.id and pid=me and status='open') then return gm.fail('이미 협상 중이에요.'); end if;
      base:=gm.co_wage(c); t:=gm.terms(jsonb_build_object('wage',base,'bonus',30,'stock',0,'title',1,'months',12,'fee',0));
      insert into gm.offers(cid,pid,boss,emp,turn,expires) values(c.id,me,t,t,'emp',now()+interval '24 hours') returning id into o;
      perform gm.offer_line(o,c.name,'서류 잘 봤습니다. 이 조건이면 바로 출근하시죠.');
    end if;
  end if;
  return gm.ok('협상을 시작했어요.')||jsonb_build_object('offer',o);
end $$;

create function gm.hire(o gm.offers,t jsonb) returns jsonb language plpgsql set search_path='' as $$
declare f gm.firms; j gm.jobs; cap int; i text; e gm.players; cn text; fee bigint;
begin
  select * into e from gm.players where id=o.pid; if e.path<>'employee' then return gm.fail('지금은 고용할 수 없는 사람이에요.'); end if;
  if o.firm is not null then
    select * into f from gm.firms where id=o.firm; select ot.cap into cap from gm.office_t(f.office) ot;
    if (select count(*) from gm.jobs where firm=f.id)>=cap then return gm.fail('사무실에 자리가 없어요. 먼저 이전해야 해요.'); end if;
    i:=f.ind; cn:=f.name; perform gm.firm_tick(f.id);
  else select gm.co_ind(c),c.name into i,cn from gm.companies c where id=o.cid; end if;
  select * into j from gm.jobs where pid=o.pid;
  if found then -- 이직: 계약이 남았으면 위약금을 낸다
    perform gm.job_tick(o.pid); select * into j from gm.jobs where pid=o.pid;
    if j.id is not null then
      if j.firm is not null and j.ends>gm.day() and j.fee>0 then
        fee:=least(j.fee,greatest(0,gm.free_cash(o.pid)+trunc(j.accrued)::bigint));
      else fee:=0; end if;
      if j.firm is not null then perform gm.note((select owner from gm.firms where id=j.firm),'staff',e.name||'이(가) '||cn||'(으)로 옮겼어요.','company'); end if;
      perform gm.drop_job(j.id,cn||'(으)로 옮겼어요.');
      if fee>0 then perform gm.pay(o.pid,-fee,'퇴사 위약금'); update gm.firms set vault=vault+fee where id=j.firm; end if;
    end if;
  end if;
  insert into gm.jobs(pid,firm,cid,wage,bonus,stock,title,fee,ends,luck,month) values(o.pid,o.firm,o.cid,(t->>'wage')::bigint,(t->>'bonus')::int,(t->>'stock')::int,(t->>'title')::int,(t->>'fee')::bigint,gm.day()+(t->>'months')::int,gm.new_luck(gm.fit(e.stats,i),e.passive),gm.day());
  update gm.offers set status=case when id=o.id then 'done' else 'gone' end where pid=o.pid and status='open';
  perform gm.news(e.name||', '||cn||' 입사. 월 '||gm.won2((t->>'wage')::numeric)||'.');
  return gm.ok('계약했어요. 오늘부터 '||cn||' '||gm.title_n((t->>'title')::int)||'이에요.');
end $$;

create function gm.do_offer_act(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare o gm.offers; side text; ow bigint; a text:=p->>'act'; t jsonb; other bigint; nm text:=gm.pname(me); base numeric; mx numeric; b text; w numeric; r jsonb;
begin
  select * into o from gm.offers where id=(p->>'id')::bigint for update; if not found then return gm.fail('없는 협상이에요.'); end if;
  select owner into ow from gm.firms where id=o.firm;
  side:=case when o.pid=me then 'emp' when ow=me then 'boss' end; if side is null then return gm.fail('내 협상이 아니에요.'); end if;
  if o.status<>'open' or o.expires<now() then return gm.fail('이미 끝난 협상이에요.'); end if;
  other:=case side when 'emp' then ow else o.pid end; b:=left(btrim(regexp_replace(coalesce(p->>'msg',''),'[[:cntrl:]]+',' ','g')),60);
  if a='reject' then update gm.offers set status='no' where id=o.id; perform gm.note(other,'offer',nm||'이(가) 협상을 거절했어요.',''); return gm.ok('협상을 끝냈어요.');
  elsif a='say' then if b='' then return gm.fail('할 말을 적어 주세요.'); end if; perform gm.offer_line(o.id,nm,b); return gm.ok();
  elsif o.turn<>side then return gm.fail('상대가 답할 차례예요.');
  elsif a='accept' then
    r:=gm.hire(o,case side when 'emp' then o.boss else o.emp end);
    if (r->>'ok')::boolean then perform gm.note(other,'offer',nm||'이(가) 계약서에 서명했어요.','company'); end if; return r;
  elsif a='counter' then
    t:=gm.terms(p->'terms');
    if o.firm is null then -- NPC 회사는 바로 답한다. 궁합이 좋을수록 더 준다
      select gm.co_wage(c)*(1+gm.fit(x.stats,gm.co_ind(c))/200.0)*(1+coalesce((x.stats->>'talk')::numeric,0)*0.01),c.name into mx,b from gm.companies c,gm.players x where c.id=o.cid and x.id=me;
      base:=(o.boss->>'wage')::numeric; w:=(t->>'wage')::numeric*(1+((t->>'bonus')::numeric-30)/100)+((t->>'title')::int-1)*200000+(t->>'stock')::int*10000;
      perform gm.offer_line(o.id,nm,'월 '||gm.won2((t->>'wage')::numeric)||'은 받아야겠습니다.');
      if (t->>'stock')::int>0 then t:=t||'{"stock":0}'; end if;
      if (t->>'title')::int>2 then perform gm.offer_line(o.id,b,'처음부터 그 직급은 어렵습니다.'); return gm.ok('거절당했어요. 조건을 낮춰 보세요.');
      elsif w<=mx then update gm.offers set boss=t,emp=t,round=round+1 where id=o.id; perform gm.offer_line(o.id,b,'좋습니다. 그 조건으로 합시다. 서명만 하시면 됩니다.'); return gm.ok('받아들였어요. 서명하면 계약이 돼요.');
      elsif o.round>=4 or w>mx*1.6 then update gm.offers set status='no' where id=o.id; return gm.ok(b||'이(가) 협상을 끝냈어요.');
      else base:=least(mx,base+(mx-base)*0.5); update gm.offers set boss=o.boss||jsonb_build_object('wage',(round(base/10000)*10000)::bigint),emp=t,round=round+1 where id=o.id;
        perform gm.offer_line(o.id,b,'그건 무리고, '||gm.won2(round(base/10000)*10000)||'까지는 됩니다.'); return gm.ok('수정안이 왔어요.'); end if;
    end if;
    if side='emp' then update gm.offers set emp=t,turn='boss',round=round+1 where id=o.id; else update gm.offers set boss=t,turn='emp',round=round+1 where id=o.id; end if;
    perform gm.offer_line(o.id,nm,case when b='' then '월 '||gm.won2((t->>'wage')::numeric)||'에 하죠.' else b end);
    perform gm.note(other,'offer',nm||'이(가) 수정안을 보냈어요. 월 '||gm.won2((t->>'wage')::numeric),'offer:'||o.id); return gm.ok('수정안을 보냈어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

create function gm.do_quit(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare j gm.jobs; fee bigint:=0;
begin
  perform gm.job_tick(me); select * into j from gm.jobs where pid=me; if not found then return gm.fail('다니는 회사가 없어요.'); end if;
  if j.firm is not null and j.ends>gm.day() then fee:=least(j.fee,greatest(0,gm.free_cash(me)+trunc(j.accrued)::bigint)); end if;
  if j.firm is not null then perform gm.note((select owner from gm.firms where id=j.firm),'staff',gm.pname(me)||'이(가) 사표를 냈어요.','company'); end if;
  perform gm.drop_job(j.id,'사표를 냈어요.'); if fee>0 then perform gm.pay(me,-fee,'퇴사 위약금'); update gm.firms set vault=vault+fee where id=j.firm; end if;
  return gm.ok('퇴사했어요.'||case when fee>0 then ' 위약금 '||gm.won2(fee)||'을 냈어요.' else '' end);
end $$;

-- 회사 운영 -----------------------------------------------------------
create function gm.my_firm(me bigint) returns gm.firms language sql stable set search_path='' as $$ select f.* from gm.firms f join gm.players p on p.firm_id=f.id where p.id=me and f.owner=me and not f.closed $$;

create function gm.do_found(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$ -- 다니던 회사를 나와 창업
declare x gm.players; i gm.inds; nm text:=btrim(coalesce(p->>'firm','')); f bigint;
begin
  select * into x from gm.players where id=me; if (gm.my_firm(me)).id is not null then return gm.fail('이미 회사가 있어요.'); end if;
  if exists(select 1 from gm.jobs where pid=me) then return gm.fail('먼저 사표를 내야 해요.'); end if;
  if nm !~ '^[가-힣A-Za-z0-9 ]{2,12}$' then return gm.fail('회사 이름은 한글, 영문, 숫자로 2~12자예요.'); end if;
  select * into i from gm.inds where id=p->>'ind'; if not found then return gm.fail('업종을 골라 주세요.'); end if;
  if gm.free_cash(me)<i.setup then return gm.fail('차리는 돈 '||gm.won2(i.setup)||'이 필요해요.'); end if;
  if exists(select 1 from gm.companies where lower(name)=lower(nm)) then return gm.fail('이미 있는 회사 이름이에요.'); end if;
  insert into gm.firms(owner,name,name_key,ind,month) values(me,nm,lower(replace(nm,' ','')),i.id,gm.day()) on conflict(name_key) do nothing returning id into f;
  if f is null then return gm.fail('이미 있는 회사 이름이에요.'); end if;
  insert into gm.stakes values(f,me,10000); perform gm.pay(me,-i.setup,'창업'); update gm.players set path='founder',firm_id=f where id=me;
  update gm.offers set status='gone' where pid=me and status='open';
  perform gm.news(x.name||', 사표를 내고 '||nm||'을(를) 세웠다.'); return gm.ok('회사를 세웠어요.');
end $$;

create function gm.do_firm(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare f gm.firms:=gm.my_firm(me); a text:=p->>'act'; c bigint; t record; n bigint; s record; ap jsonb; j gm.jobs; i int; q int; left_ bigint; ps text; pw numeric; st jsonb; u numeric; ii gm.inds;
begin
  if f.id is null then return gm.fail('내 회사가 없어요.'); end if;
  perform gm.firm_tick(f.id); select * into f from gm.firms where id=f.id; select * into ii from gm.inds where id=f.ind;
  if a='equip' then
    if f.equip>=30 then return gm.fail('설비가 최고 단계예요.'); end if;
    c:=round(400000*power(f.equip,1.55)/10000)*10000; if f.vault<c then return gm.fail('회사 금고에 '||gm.won2(c)||'이 필요해요.'); end if;
    update gm.firms set vault=vault-c,equip=equip+1 where id=f.id; return gm.ok('설비를 '||(f.equip+1)||'단계로 올렸어요.');
  elsif a='office' then
    n:=(p->>'n')::int; if n is null or n not between 1 and 6 or n=f.office then return gm.fail('사무실을 골라 주세요.'); end if; select * into t from gm.office_t(n::int);
    if (select count(*) from gm.jobs where firm=f.id)>t.cap then return gm.fail('직원이 다 들어가지 못해요.'); end if;
    c:=t.dep-f.deposit; if f.vault<c then return gm.fail('회사 금고에 보증금 '||gm.won2(c)||'이 더 필요해요.'); end if;
    update gm.firms set vault=vault-c,deposit=t.dep,office=n where id=f.id; perform gm.news(f.name||', '||t.name||'(으)로 이전했다.'); return gm.ok(t.name||'(으)로 옮겼어요.');
  elsif a='inject' then
    n:=(p->>'amount')::bigint; if n is null or n<=0 or gm.free_cash(me)<n then return gm.fail('넣을 돈을 확인해 주세요.'); end if;
    perform gm.pay(me,-n,'회사에 넣은 돈'); update gm.firms set vault=vault+n where id=f.id; return gm.ok('금고에 '||gm.won2(n)||'을 넣었어요.');
  elsif a='dividend' then -- 지분대로 나눈다. 비상장 1인 회사면 전부 대표 몫
    n:=(p->>'amount')::bigint; if n is null or n<=0 or n>f.vault then return gm.fail('금고에 있는 돈까지만 나눌 수 있어요.'); end if;
    update gm.firms set vault=vault-n where id=f.id;
    if f.cid is null then for s in select pid,qty from gm.stakes where firm=f.id and qty>0 loop perform gm.pay(s.pid,trunc(n::numeric*s.qty/f.total)::bigint,'배당 '||f.name); if s.pid<>me then perform gm.note(s.pid,'pay',f.name||' 배당 '||gm.won2(trunc(n::numeric*s.qty/f.total)),'bank'); end if; end loop;
    else for s in select h.pid,h.qty,(select total from gm.companies where id=f.cid) tt from gm.holdings h where h.cid=f.cid and h.qty>0 and h.pid not in(2,3) loop perform gm.pay(s.pid,trunc(n::numeric*s.qty/s.tt)::bigint,'배당 '||f.name); if s.pid<>me then perform gm.note(s.pid,'pay',f.name||' 배당 '||gm.won2(trunc(n::numeric*s.qty/s.tt)),'bank'); end if; end loop;
      update gm.companies set base=base*1.01 where id=f.cid; perform gm.news(f.name||', 배당 '||gm.won2(n)||' 지급.'); end if;
    return gm.ok(gm.won2(n)||'을 지분대로 나눴어요.');
  elsif a='apps' then -- NPC 지원자 받기. 한 달에 한 번 무료, 더 받으려면 공고비
    if f.apps_day=gm.day() then c:=100000; if f.vault<c then return gm.fail('공고비 '||gm.won2(c)||'이 필요해요.'); end if; update gm.firms set vault=vault-c where id=f.id; end if;
    select passive into ps from gm.players where id=me; ap:='[]'; u:=gm.unit(f.ind);
    for i in 1..case ps when 'network' then 5 else 3 end loop
      q:=2+floor(random()*random()*9)::int; st:=jsonb_build_object('dev',floor(random()*3),'sales',floor(random()*3),'craft',floor(random()*3),'num',floor(random()*3),'talk',floor(random()*3),'body',floor(random()*3))||jsonb_build_object(ii.s1,q,ii.s2,greatest(0,q-floor(random()*4)::int));
      pw:=gm.power(st,f.ind);
      ap:=ap||jsonb_build_array(jsonb_build_object('name',(array['김','이','박','최','정','강','조','윤','장','임','한','오'])[1+floor(random()*12)::int]||(array['민준','서연','도현','지우','하준','수아','지호','예린','건우','채원','태윤','소율','동혁','미래','상철','보람'])[1+floor(random()*16)::int],
        'stats',st,'power',pw,'wage',(round(pw*u*14400*(0.45+random()*0.4)/10000)*10000)::bigint,'trait',(array['성실한 신입','야근 체질','느긋한 성격','동네 토박이','천재 기질','눈치 백단'])[1+floor(random()*6)::int]));
    end loop;
    update gm.firms set apps=ap,apps_day=gm.day() where id=f.id; return gm.ok('지원자가 왔어요.');
  elsif a='hire' then
    i:=(p->>'n')::int; ap:=f.apps->i; if ap is null then return gm.fail('이미 떠난 지원자예요.'); end if; select * into t from gm.office_t(f.office);
    if (select count(*) from gm.jobs where firm=f.id)>=t.cap then return gm.fail('사무실에 자리가 없어요. 먼저 이전해야 해요.'); end if;
    insert into gm.jobs(npc,stats,trait,firm,wage,ends,month,luck) values(ap->>'name',ap->'stats',ap->>'trait',f.id,greatest(500000,(ap->>'wage')::bigint),gm.day()+999,gm.day(),gm.new_luck(gm.fit(ap->'stats',f.ind),null));
    update gm.firms set apps=apps-i where id=f.id; return gm.ok((ap->>'name')||'을(를) 뽑았어요.');
  elsif a='fire' then
    select * into j from gm.jobs where id=(p->>'id')::bigint and firm=f.id; if not found then return gm.fail('우리 직원이 아니에요.'); end if;
    c:=j.wage/2; if f.vault<c then return gm.fail('퇴직금 '||gm.won2(c)||'이 필요해요.'); end if; update gm.firms set vault=vault-c where id=f.id;
    if j.pid is not null then perform gm.pay(j.pid,c,'퇴직금'); perform gm.drop_job(j.id,f.name||'에서 해고됐어요. 퇴직금 '||gm.won2(c)||'을 받았어요.'); perform gm.news(gm.pname(j.pid)||', '||f.name||'에서 해고.'); else delete from gm.jobs where id=j.id; end if;
    return gm.ok('내보냈어요. 퇴직금 '||gm.won2(c)||'을 줬어요.');
  elsif a='hiring' then update gm.firms set hiring=nullif(left(btrim(coalesce(p->>'text','')),40),'') where id=f.id; return gm.ok('구인 공고를 바꿨어요.');
  elsif a='ind' then
    if f.cid is not null then return gm.fail('상장한 회사는 업종을 못 바꿔요.'); end if; select * into ii from gm.inds where id=p->>'ind'; if not found or ii.id=f.ind then return gm.fail('업종을 골라 주세요.'); end if;
    if f.vault<ii.setup then return gm.fail('회사 금고에 '||gm.won2(ii.setup)||'이 필요해요.'); end if;
    update gm.firms set vault=vault-ii.setup,ind=ii.id,rep=1,apps='[]' where id=f.id; return gm.ok(ii.name||'(으)로 바꿨어요.');
  elsif a='close' then
    if f.cid is not null then return gm.fail('상장한 회사는 접을 수 없어요. 주식을 팔고 떠나세요.'); end if;
    for j in select * from gm.jobs where firm=f.id loop if j.pid is not null then perform gm.drop_job(j.id,f.name||'이(가) 문을 닫았어요.'); else delete from gm.jobs where id=j.id; end if; end loop;
    left_:=f.vault+f.deposit; for s in select pid,qty from gm.stakes where firm=f.id and qty>0 loop perform gm.pay(s.pid,trunc(left_::numeric*s.qty/f.total)::bigint,'청산 '||f.name); end loop;
    update gm.firms set closed=true,vault=0,deposit=0,name_key=name_key||'#'||id,owner=null where id=f.id; delete from gm.stakes where firm=f.id; update gm.offers set status='gone' where firm=f.id and status='open';
    update gm.players set firm_id=(select id from gm.firms where owner=me and not closed limit 1) where id=me; update gm.players set path='employee' where id=me and firm_id is null; perform gm.news(f.name||' 폐업.'); return gm.ok('회사를 접었어요. 남은 돈은 지분대로 나눴어요.');
  end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

-- 수주 입찰: 가격을 낮게 부른 회사가 가져간다. 능력이 모자라면 일을 망친다 -----------
create function gm.do_bid(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare f gm.firms:=gm.my_firm(me); x gm.projects; pr bigint:=(p->>'price')::bigint; r record;
begin
  if f.id is null then return gm.fail('회사가 있어야 입찰할 수 있어요.'); end if;
  select * into x from gm.projects where id=(p->>'id')::bigint for update; if not found or x.state<>'open' or x.closes<now() then return gm.fail('마감된 일감이에요.'); end if;
  if x.ind<>f.ind then return gm.fail('우리 업종 일감이 아니에요.'); end if;
  if x.firm=f.id then return gm.fail('지금 우리가 가장 낮은 가격이에요.'); end if;
  if (select count(*) from gm.projects where firm=f.id and state in('open','work'))>=3 then return gm.fail('일감은 한 번에 세 개까지예요.'); end if;
  if pr is null or pr<x.budget*3/10 then return gm.fail('너무 낮은 가격이에요.'); end if;
  if pr>coalesce(x.price*98/100,x.budget) then return gm.fail(gm.won2(coalesce(x.price*98/100,x.budget))||' 아래로 불러야 해요.'); end if;
  if x.firm is not null then perform gm.note((select owner from gm.firms where id=x.firm),'bid',f.name||'이(가) '||x.client||' 입찰에서 더 낮게 불렀어요.','bids'); end if;
  update gm.projects set price=pr,firm=f.id,npc=null,bids=bids+1,closes=greatest(closes,now()+interval '15 seconds') where id=x.id; return gm.ok('우리가 '||gm.won2(pr)||'으로 가장 낮아요.');
end $$;

create function gm.projects_tick() returns void language plpgsql set search_path='' as $$
declare x gm.projects; f gm.firms; r record; c bigint; i gm.inds; ch numeric; lo bigint;
begin
  if (select count(*) from gm.projects where state='open')<6 and random()<0.12 then
    select * into i from gm.inds order by random()*(1+4*(exists(select 1 from gm.firms where ind=gm.inds.id and not closed))::int) desc limit 1;
    insert into gm.projects(ind,client,title,budget,need,closes) values(i.id,(select name from gm.companies where kind='stock' and sector<>'user' order by random() limit 1),
      (case i.id when 'it' then array['앱 개편','서버 이전'] when 'si' then array['전산망 구축','급여 시스템'] when 'game' then array['외주 개발','이벤트 서버'] when 'security' then array['보안 점검','침입 대응'] when 'build' then array['창고 신축','옥상 보수'] when 'interior' then array['사옥 새 단장','매장 공사'] when 'realtor' then array['건물 매각 대행','임차인 모집'] when 'logistics' then array['새벽 배송 대행','창고 이전'] when 'garage' then array['업무 차량 정비','화물차 수리'] when 'parts' then array['부품 1만 개','시제품 제작'] when 'food' then array['도시락 납품','간식 개발'] when 'cafe' then array['사내 카페 운영','행사 케이터링'] when 'retail' then array['비품 납품','매점 운영'] when 'shop' then array['온라인 기획전','굿즈 판매'] when 'fashion' then array['유니폼 제작','화보 의상'] when 'ad' then array['신제품 광고','브랜드 캠페인'] when 'enter' then array['창립 행사 공연','홍보 모델 섭외'] when 'media' then array['홍보 영상','사내 방송'] when 'edu' then array['신입 교육','외국어 강의'] when 'finance' then array['자금 조달 자문','회계 감사'] when 'bio' then array['성분 분석','임상 대행'] when 'energy' then array['태양광 설치','전기 설비 점검'] when 'farm' then array['식자재 납품','명절 선물 세트'] else array['워크숍 여행','출장 숙소'] end)[1+floor(random()*2)::int],
      (round((1500000+random()*random()*9000000)/100000)*100000)::bigint,2+random()*random()*18,now()+(70+random()*110)*interval '1 second');
  end if;
  for x in select * from gm.projects where state='open' and closes>now() and random()<0.05 loop -- NPC 회사도 가격을 깎는다
    lo:=x.budget*(55+(x.id*37%25))/100; c:=coalesce(x.price,x.budget)*(93+floor(random()*5)::int)/100;
    if c>=lo and x.npc is null then
      if x.firm is not null then perform gm.note((select owner from gm.firms where id=x.firm),'bid','경쟁사가 '||x.client||' 입찰에서 더 낮게 불렀어요.','bids'); end if;
      update gm.projects set price=c,firm=null,npc=(array['한길기업','대성상사','미래산업','동방파트너스','우리종합'])[1+floor(random()*5)::int],bids=bids+1,closes=greatest(closes,now()+interval '12 seconds') where id=x.id; end if;
  end loop;
  for x in select * from gm.projects where state='open' and closes<=now() loop
    if x.firm is null then update gm.projects set state='gone' where id=x.id; continue; end if;
    select * into r from gm.firm_rate(x.firm); ch:=greatest(0.15,least(0.97,0.35+0.6*r.pw/x.need));
    update gm.projects set state='work',chance=ch,done_at=now()+interval '10 minutes' where id=x.id; select * into f from gm.firms where id=x.firm;
    perform gm.note(f.owner,'bid',x.client||' '||x.title||' 일감을 땄어요! 10분 뒤에 끝나요.','bids'); perform gm.news(f.name||', '||x.client||' '||x.title||' 수주. '||gm.won2(x.price)||'.');
  end loop;
  for x in select * from gm.projects where state='work' and done_at<=now() loop
    if random()<x.chance then update gm.firms set vault=vault+x.price*7/10,rep=least(1.4,rep+0.02),m_net=m_net+x.price*7/10 where id=x.firm; perform gm.note((select owner from gm.firms where id=x.firm),'bid',x.client||' 일을 잘 끝냈어요. 재료비를 빼고 '||gm.won2(x.price*7/10)||'이 들어왔어요.','company');
    else update gm.firms set vault=vault+x.price*2/10,rep=greatest(0.6,rep-0.04) where id=x.firm; perform gm.note((select owner from gm.firms where id=x.firm),'bid',x.client||' 일을 망쳤어요. '||gm.won2(x.price*2/10)||'만 받았고 평판이 떨어졌어요.','company'); end if;
    update gm.projects set state='done' where id=x.id;
  end loop;
  delete from gm.projects where state in('gone','done') and closes<now()-interval '1 day';
end $$;

-- 생활 ---------------------------------------------------------------
create function gm.do_act(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$ -- score 0~100은 미니게임 점수
declare x gm.players; k text; c bigint; s numeric:=greatest(0,least(100,coalesce((p->>'score')::numeric,50))); g numeric; mx int; v numeric;
begin
  select * into x from gm.players where id=me for update; if x.act_day<>gm.day() then x.acts:=0; end if;
  select h.acts into mx from gm.home_t(x.home) h; if x.passive='night' then mx:=mx+1; end if;
  if x.acts>=mx then return gm.fail('오늘 활동을 다 썼어요. 다음 달에 다시 채워져요.'); end if;
  select a.k,a.c into k,c from (values('code','dev',120000::bigint),('study','num',60000),('gym','body',30000),('speech','talk',50000),('license','craft',80000),('network','sales',70000)) a(id,k,c) where a.id=p->>'id'; if not found then return gm.fail('없는 활동이에요.'); end if;
  if gm.free_cash(me)<c then return gm.fail(gm.won2(c)||'이 필요해요.'); end if;
  v:=coalesce((x.stats->>k)::numeric,0); g:=round((0.25+s*0.0035)*10/(8+v),2); -- 높을수록 천천히 오른다
  perform gm.pay(me,-c,'자기계발'); update gm.players set stats=stats||jsonb_build_object(k,v+g),acts=x.acts+1,act_day=gm.day() where id=me;
  return gm.ok(gm.stat_n(k)||' 능력이 '||g||' 올랐어요.')||jsonb_build_object('gain',g);
end $$;

create function gm.do_move(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare x gm.players; n int:=(p->>'n')::int; h record; d bigint;
begin
  select * into x from gm.players where id=me for update; if n is null or n not between 1 and 6 or n=x.home then return gm.fail('옮길 집을 골라 주세요.'); end if; select * into h from gm.home_t(n);
  d:=h.dep-x.home_deposit; if gm.free_cash(me)<greatest(0,d) then return gm.fail('보증금 '||gm.won2(d)||'이 더 필요해요.'); end if;
  if d<>0 then perform gm.pay(me,-d,'보증금'); end if; update gm.players set home=n,home_deposit=h.dep,landlord=null,bld=null,rent_miss=0 where id=me;
  if n>=4 then perform gm.news(x.name||', '||h.name||'(으)로 이사했다.'); end if; return gm.ok(h.name||'(으)로 이사했어요.');
end $$;

create function gm.loan_cap(me bigint) returns bigint language sql stable set search_path='' as $$
  select greatest(0,p.credit*8000::bigint+coalesce((select greatest(0,last_net) from gm.firms f where f.id=p.firm_id and f.owner=p.id),0)+coalesce((select wage*2 from gm.jobs where pid=p.id),0)) from gm.players p where p.id=me $$;

create function gm.do_bank(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare x gm.players; a text:=p->>'act'; n bigint:=(p->>'amount')::bigint; f gm.firms;
begin
  select * into x from gm.players where id=me for update;
  if a='bankrupt' then
    if x.loan=0 or gm.worth(me)>0 then return gm.fail('빚이 재산보다 많을 때만 신청할 수 있어요.'); end if;
    f:=gm.my_firm(me); if f.id is not null and f.cid is null then update gm.firms set vault=0,deposit=0 where id=f.id; perform gm.do_firm(me,'{"act":"close"}'); end if;
    update gm.players set cash=0,loan=0,deposit=0,credit=200,home=1,home_deposit=0,landlord=null,bld=null,rent_miss=0 where id=me; perform gm.news(x.name||', 개인회생 신청. 바닥에서 다시 시작한다.');
    return gm.ok('빚이 사라졌어요. 밑바닥 일로 다시 시작할 수 있어요.');
  end if;
  if n is null or n<=0 then return gm.fail('금액을 확인해 주세요.'); end if;
  if a='borrow' then if x.loan+n>gm.loan_cap(me) then return gm.fail('지금 한도는 '||gm.won2(greatest(0,gm.loan_cap(me)-x.loan))||'이에요.'); end if;
    update gm.players set loan=loan+n where id=me; perform gm.pay(me,n,'대출'); return gm.ok(gm.won2(n)||'을 빌렸어요.');
  elsif a='repay' then n:=least(n,x.loan); if n<=0 then return gm.fail('갚을 빚이 없어요.'); end if; if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if;
    perform gm.pay(me,-n,'대출 상환'); update gm.players set loan=loan-n,credit=least(900,credit+case when x.loan=n then 10 else 0 end) where id=me; return gm.ok(gm.won2(n)||'을 갚았어요.');
  elsif a='save' then if gm.free_cash(me)<n then return gm.fail('현금이 모자라요.'); end if; perform gm.pay(me,-n,'예금'); update gm.players set deposit=deposit+n where id=me; return gm.ok('예금했어요.');
  elsif a='take' then n:=least(n,x.deposit); if n<=0 then return gm.fail('예금이 없어요.'); end if; update gm.players set deposit=deposit-n where id=me; perform gm.pay(me,n,'예금 찾기'); return gm.ok(gm.won2(n)||'을 찾았어요.'); end if;
  return gm.fail('알 수 없는 요청이에요.');
end $$;

-- 메신저: 말, 송금, 주식 양도
create function gm.do_dm(me bigint,p jsonb) returns jsonb language plpgsql set search_path='' as $$
declare y gm.players; b text:=left(btrim(regexp_replace(coalesce(p->>'body',''),'[[:cntrl:]]+',' ','g')),100); n bigint:=coalesce((p->>'amount')::bigint,0); q int:=coalesce((p->>'qty')::int,0); c gm.companies; h gm.holdings;
begin
  select * into y from gm.players where name_key=lower(btrim(coalesce(p->>'to',''))) and not npc; if not found then return gm.fail('그런 사람이 없어요.'); end if; if y.id=me then return gm.fail('나에게는 보낼 수 없어요.'); end if;
  if exists(select 1 from gm.dms where a=me and at>now()-interval '1 second') then return gm.fail('조금 천천히 보내 주세요.'); end if;
  if q>0 then
    select * into c from gm.companies where id=p->>'cid'; select * into h from gm.holdings where cid=c.id and pid=me; if c.id is null or h.loan>0 or gm.free_shares(me,c.id)<q then return gm.fail('줄 수 있는 주식이 모자라요.'); end if;
    if exists(select 1 from gm.holdings where cid=c.id and pid=y.id and short_qty>0) then return gm.fail('상대가 그 주식을 공매도 중이에요.'); end if;
    update gm.holdings set qty=qty-q where cid=c.id and pid=me; insert into gm.holdings(cid,pid,qty) values(c.id,y.id,q) on conflict(cid,pid) do update set qty=gm.holdings.qty+q; b:=c.name||' '||gm.won(q)||'주를 보냈어요. '||b;
  elsif n<>0 then if n<0 or gm.free_cash(me)<n then return gm.fail('보낼 돈이 모자라요.'); end if; perform gm.pay(me,-n,'송금 '||y.name); perform gm.pay(y.id,n,'송금 '||gm.pname(me)); if b='' then b:=gm.won2(n)||'을 보냈어요.'; end if;
  elsif b='' then return gm.fail('할 말을 적어 주세요.'); end if;
  insert into gm.dms(a,b,body,amount) values(me,y.id,b,n); perform gm.note(y.id,'dm',gm.pname(me)||': '||b,'dm:'||gm.pname(me)); return gm.ok('보냈어요.');
end $$;
