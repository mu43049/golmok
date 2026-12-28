P="psql -h /tmp -p 5544 -U postgres"
/usr/lib/postgresql/16/bin/pg_ctl -D /tmp/pgd status >/dev/null 2>&1 || su postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /tmp/pgd -o '-p 5544 -k /tmp' -l /tmp/pg.log start" >/dev/null; sleep 1
$P -Atc "select pg_terminate_backend(pid) from pg_stat_activity where datname='gt'" >/dev/null; $P -qc "drop database if exists gt"; $P -qc "create database gt"
S=/home/claude/golmok_repo/server
$P -d gt -q -v ON_ERROR_STOP=1 -f $S/001_core.sql -f $S/002_market.sql -f $S/004_jibun_a.sql -f $S/005_jibun_b.sql -f $S/006_life.sql -f $S/007_hooks.sql $(for x in $EXTRA; do echo -f $S/$x.sql; done) -c 'select gm.warmup(12,1)' 2>&1 | grep -v "^ *$\|warmup\|---\|row" 
