#!/bin/bash
# 사용: look.sh <이름표> <포트> <유저> <높이px> link ...  → /tmp/<이름표>_1.png ... 와 한 장으로 모은 /tmp/<이름표>_all.png
T=$1; P="psql -h /tmp -p 5544 -U postgres"
/usr/lib/postgresql/16/bin/pg_ctl -D /tmp/pgd status >/dev/null 2>&1 || su postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /tmp/pgd -o '-p 5544 -k /tmp' -l /tmp/pg.log start" >/dev/null 2>&1; sleep 0.5
if [ -n "$FRESH" ] || ! $P -d $T -c 'select 1 from gm.meta' >/dev/null 2>&1; then
 $P -Atc "select pg_terminate_backend(pid) from pg_stat_activity where datname='$T'" >/dev/null; $P -qc "drop database if exists $T"; $P -qc "create database $T"; S=/home/claude/golmok_repo/server
 $P -d $T -q -v ON_ERROR_STOP=1 -f $S/001_core.sql -f $S/002_market.sql -f $S/004_jibun_a.sql -f $S/005_jibun_b.sql -f $S/006_life.sql -f $S/007_hooks.sql $(for x in $EXTRA; do echo -f $S/$x.sql; done) -c 'select gm.warmup(40,1)' -f /home/claude/webrun/seed.sql 2>&1 | grep -i "error"
fi
cd /home/claude/webrun && python3 pack.py ../golmok /tmp/$T.pck >/dev/null && rm -f /tmp/${T}_*.png && timeout 280 node look.mjs "$@"
python3 -c "
from PIL import Image
import glob
f=sorted(glob.glob('/tmp/${T}_[0-9]*.png'),key=lambda s:int(s.split('_')[-1][:-4]))
if f:
 I=[Image.open(x).convert('RGB') for x in f];w,h=I[0].size;W=Image.new('RGB',(w*len(I)+8*len(I),h))
 for i,x in enumerate(I):W.paste(x,(i*(w+8),0))
 W.save('/tmp/${T}_all.png')"
