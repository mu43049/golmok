# 이어서 작업하는 법

## 지금 상태
- `godot/`가 원본(Godot 4.5.1). 규칙은 `godot/core/`, 화면은 `godot/scenes/`, 그림은 `godot/assets/art/`.
- 한 기기 안에서만 돈다. 저장도 없다. 화면은 오토로드 `Game`(core/game.gd)의 함수만 부른다.
- 규칙 테스트 142건 통과(`godot/tests/run_tests.gd`).
- 웹 주소: https://mu43049.github.io/golmok/ (GitHub Pages: main, 루트)

## Godot 없이 실행하고 올리는 법
내보내기를 하지 않는다. 루트의 `golmok.js`, `golmok.wasm`(Godot 4.5.1 웹 엔진)에 pck만 새로 만들어 얹는다.
1. `python3 tools/pack.py godot golmok.pck`
2. `index.html`의 `fileSizes`에 적힌 `golmok.pck` 크기를 새 크기로 바꾼다.
3. `tools/phone.mjs`: 폰 크기 터치 시험. `tools/run.mjs '["-s","res://tests/run_tests.gd"]'`: 규칙 테스트.
   run.mjs는 엔진 파일을 g232.* 이름으로, phone.mjs는 저장소 위치를 /home/claude/golmok_repo로 찾으니 환경에 맞게 고친다.
4. main에 푸시하면 웹 주소에 반영된다.
- PNG와 글꼴은 임포트하지 않은 채 pck에 넣고 실행 중에 읽는다(`ui/art.gd`, `ui/ui.gd`의 `font_theme`).
- 글꼴 Jua에는 가운뎃점(·)이 없다. 화면 문구에 쓰지 않는다.

## 다음 일: 온라인 (Supabase, 새 계정)
- 프로젝트: nymriqbhqfrbupysuzdj (https://nymriqbhqfrbupysuzdj.supabase.co)
- 강호무쌍 서버(gangho)와 섞지 않는다.
- 순서: 로그인과 저장, 유저 간 실시간 주식 거래, 실시간 재산 순위, 주주총회 투표.
- 돈, 주식, 체결, 투표 계산은 전부 서버 함수가 한다. 클라이언트는 표를 직접 쓰지 못하게 RLS로 막는다.
- 규칙 수치는 `godot/core/economy.gd`를 따른다.

## 그 밖에 남은 일
- 그림: 고철, 구리선, 선풍기, 카드, 또래 청년 창업자(한결), 타이틀 화면. `godot/assets/art/`에 같은 이름으로 넣으면 바뀐다.
- 반대매매와 강제 환매 자동 실행, 영업일과 이자, 상하한 30%, 투표 마감 전 변경, 상하차와 중고 거래 게임.
