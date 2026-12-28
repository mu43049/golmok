cd /home/claude/webrun; psql -h /tmp -p 5544 -U postgres -Atc "select pg_terminate_backend(pid) from pg_stat_activity where datname='gt'" >/dev/null; sleep 1; psql -h /tmp -p 5544 -U postgres -qc "drop database gt"; psql -h /tmp -p 5544 -U postgres -qc "create database gt"; psql -h /tmp -p 5544 -U postgres -d gt -q -f /home/claude/golmok_repo/server/001_core.sql -f /home/claude/golmok_repo/server/002_market.sql -c 'select gm.warmup(90,61)' -c 'select gm.warmup(60,31)' -c 'select gm.warmup(30,1)' >/dev/null
python3 pack.py ../golmok ../golmok_repo/golmok.pck; sed -i "s/'golmok.pck':[0-9]*/'golmok.pck':$(stat -c %s ../golmok_repo/golmok.pck)/" ../golmok_repo/index.html
rm -f o*.png; timeout 400 node online.mjs
python3 -c "
from PIL import Image,glob
" 2>/dev/null; python3 -c "
from PIL import Image
import glob
f=sorted(glob.glob('o*.png'),key=lambda s:int(s[1:-4]));W=Image.new('RGB',(7*300,2*650))
for i,x in enumerate(f[:14]): W.paste(Image.open(x).convert('RGB').resize((294,636)),(i%7*300,i//7*650))
W.save('all.png')"
