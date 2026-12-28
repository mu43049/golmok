#!/bin/bash
# 사용: ship.sh "커밋 글" [아직 안 끝난 화면 이름...]  → 그 화면만 빼고 싸서 GitHub에 올린다
M=$1; shift; cd /home/claude; rm -rf /tmp/ship; cp -r golmok /tmp/ship; for x in "$@"; do rm -f /tmp/ship/scenes/$x.gd; done
cd golmok_repo; rm -rf godot; cp -r /tmp/ship godot; python3 ../webrun/pack.py /tmp/ship golmok.pck; sed -i "s/'golmok.pck':[0-9]*/'golmok.pck':$(stat -c%s golmok.pck)/" index.html
cp ../webrun/{look.mjs,look.sh,db.sh,ship.sh} tools/; git add -A; for f in $SKIP; do git reset -q server/$f; done; git commit -qm "$M"; git push -q origin HEAD:main; git log -1 --format=%H; git status -s | head
