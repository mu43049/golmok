create or replace function gm.bump() returns void language sql set search_path='' as $$ update gm.meta set rev=rev+1 where true $$;
create or replace function gm.settle(c text,buyer bigint,bmode text,seller bigint,smode text,pr int,q int) returns void language plpgsql set search_path='' as $$
declare amt bigint:=pr::bigint*q; tx bigint:=amt*20/10000; net bigint:=amt-tx; h gm.holdings; k int; rel bigint; relp bigint; ln bigint:=0; rp bigint; ts timestamptz; lp int;
begin
  select sim_at into ts from gm.meta;
  insert into gm.holdings(cid,pid) values(c,buyer),(c,seller) on conflict do nothing;
  if bmode='margin' then ln:=amt/2; end if;
  if buyer not in(2,3) then perform gm.pay(buyer,-(amt-ln),'매수'); end if;
  select * into h from gm.holdings where cid=c and pid=buyer;
  k:=least(q,h.short_qty);
  if k>0 then
    relp:=h.short_proceeds*k/h.short_qty; rel:=h.short_margin*k/h.short_qty;
    update gm.holdings set short_qty=short_qty-k,short_proceeds=short_proceeds-relp,short_margin=short_margin-rel,called_at=null where cid=c and pid=buyer;
    update gm.holdings set qty=qty+k where cid=c and pid=2;
  end if;
  update gm.holdings set qty=qty+q-k, loan=loan+ln, interest_at=case when loan=0 and short_qty=0 then now() else interest_at end where cid=c and pid=buyer;
  if smode='short' then
    update gm.holdings set qty=qty-q where cid=c and pid=2;
    update gm.holdings set interest_at=case when short_qty=0 and loan=0 then now() else interest_at end, short_qty=short_qty+q,short_proceeds=short_proceeds+net,short_margin=short_margin+amt/2 where cid=c and pid=seller;
    perform gm.pay(seller,net,'공매도'); update gm.meta set tax=tax+tx where true;
  else
    update gm.holdings set qty=qty-q where cid=c and pid=seller;
    if seller not in(2,3) then
      select loan into rp from gm.holdings where cid=c and pid=seller; rp:=least(rp,net);
      update gm.holdings set loan=loan-rp where cid=c and pid=seller;
      perform gm.pay(seller,net-rp,'매도'); update gm.meta set tax=tax+tx where true;
    end if;
  end if;
  select last_price into lp from gm.companies where id=c;
  insert into gm.trades(cid,price,qty,buyer,seller,at,up) values(c,pr,q,buyer,seller,ts,pr>=lp);
  update gm.companies set last_price=pr,high=greatest(high,pr),low=least(low,pr),volume=volume+q where id=c;
  insert into gm.candles(cid,t,o,h,l,c,v) values(c,date_trunc('minute',ts),pr,pr,pr,pr,q)
    on conflict(cid,t) do update set h=greatest(gm.candles.h,pr),l=least(gm.candles.l,pr),c=pr,v=gm.candles.v+q;
end $$;
create or replace function gm.advance(p_focus text default null) returns void language plpgsql set search_path='' as $$
declare m gm.meta; el numeric; i int; c record; gd bigint:=gm.day(); dt numeric;
begin
  select * into m from gm.meta;
  if now()-m.last_step<interval '1 second' then return; end if;
  if not pg_try_advisory_xact_lock(7301) then return; end if;
  select * into m from gm.meta; el:=extract(epoch from now()-m.last_step);
  if el<1 then return; end if;
  if el>30 then -- 아무도 없던 시간: 종목마다 굵게 네 걸음
    dt:=least(el,14400)/4; -- 호출 하나가 3초 제한에 걸리지 않게 1초만 쓰고, 남은 종목은 다음 호출들이 이어서 채운다
    for c in select id from gm.companies order by stepped_at loop
      exit when clock_timestamp()-now()>interval '1 second';
      for i in 1..4 loop
        update gm.meta set sim_at=m.last_step+(el*i/4)*interval '1 second' where true;
        perform gm.step_one(c.id,dt);
      end loop;
    end loop;
  else
    update gm.meta set sim_at=now() where true;
    for c in (select id,stepped_at from gm.companies where id=p_focus) union (select id,stepped_at from gm.companies order by stepped_at limit 10) loop
      perform gm.step_one(c.id,greatest(1,least(60,extract(epoch from now()-c.stepped_at))));
    end loop;
  end if;
  dt:=least(el,14400);
  update gm.goods set ref_price=price,ref_day=gd where ref_day<>gd;
  update gm.goods set fair=greatest(base*0.4,least(base*2.5,fair*(1+gm.rnd()*vol*sqrt(dt))+(base-fair)*(1-exp(-0.004*dt)))) where true;
  update gm.goods set price=greatest(step,(round(fair/step)*step)::int),base=base+(case id when 'paper' then 120 when 'scrap' then 400 when 'copper' then 2400 when 'fan' then 2000 else 300 end-base)*(1-exp(-0.0005*dt)) where true;
  for i in 1..(case when el>30 then 3 else 1 end) loop
    if random()<least(0.6,0.004*dt) then perform gm.event(); end if;
  end loop;
  update gm.meta set last_step=now(),sim_at=now(),steps=steps+1,rev=rev+1 where true;
  if (m.steps+1)%120=0 then
    delete from gm.trades where at<now()-interval '10 minutes';
    delete from gm.candles where t<now()-interval '6 hours';
    delete from gm.runs where started_at<now()-interval '1 day';
    delete from gm.ledger where at<now()-interval '14 days';
    delete from gm.feed where id<(select max(id)-300 from gm.feed);
  end if;
end $$;
create or replace function gm.warmup(p_from int,p_to int) returns void language plpgsql set search_path='' as $$
declare i int; c record; begin
  for i in reverse p_from..p_to loop
    update gm.meta set sim_at=date_trunc('minute',now())-i*interval '1 minute' where true;
    for c in select id from gm.companies order by ord loop perform gm.step_one(c.id,45); end loop;
    if i%15=0 then perform gm.event(); end if;
  end loop;
  if p_to<=1 then -- 기준가는 45분 전 값으로 잡아 오른 종목과 내린 종목이 섞이게 한다
    update gm.companies co set ref_price=x.o,ref_day=gm.day(),high=x.hi,low=x.lo from (
      select cid,max(o) filter(where rn=45) o,max(h) filter(where rn<=45) hi,min(l) filter(where rn<=45) lo from (select *,row_number() over(partition by cid order by t desc) rn from gm.candles) q group by cid) x
      where x.cid=co.id and x.o is not null;
  end if;
  update gm.companies set high=greatest(high,last_price),low=least(low,last_price) where true;
  update gm.meta set last_step=now(),sim_at=now() where true;
end $$;
