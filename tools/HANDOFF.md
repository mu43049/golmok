# 이어서 작업하는 법

## 지금 상태
- `godot/`가 클라이언트 원본(Godot 4.5.1). 화면은 `godot/scenes/`, 그림은 `godot/assets/art/`, 서버와 통신은 `godot/core/online.gd`(오토로드 `Game`).
- `server/`가 서버(Supabase 프로젝트 golmok, id llbaxqescgbwaihrirjh, 서울). `001_core.sql` 다음 `002_market.sql` 순서로 올리고 `select gm.warmup(90,61)`, `(60,31)`, `(30,1)`을 차례로 부른다.
- 돈, 주식, 체결, 투표, 수색 정산은 전부 서버 함수가 계산한다. 표는 `gm` 스키마에 있고 밖에서는 `public.gm_*` 함수만 부를 수 있다.
- 살아 있는 시장: 누가 `gm_state`를 부를 때마다 `gm.advance()`가 지난 시간만큼 시장을 돌린다. 보고 있는 종목은 매초, 나머지는 돌아가며 몇 초에 한 번. AI 계정 2번(호가를 내는 쪽)과 3번(시장가로 치는 쪽)이 실제 주문을 낸다.
- 종목 61개(주식 48, 코인 13), 고물 시세 5종, 속보 40종(`gm.events`).
- `godot/core/*.gd` 중 online.gd 말고는 혼자 하던 시험판의 규칙 코드다. 지금은 쓰지 않는다.
- 웹 주소: https://mu43049.github.io/golmok/ (GitHub Pages: main, 루트)

## Godot 없이 실행하고 올리는 법
내보내기를 하지 않는다. 루트의 `golmok.js`, `golmok.wasm`(Godot 4.5.1 웹 엔진)에 pck만 새로 만들어 얹는다.
1. `python3 tools/pack.py godot golmok.pck`
2. `index.html`의 `fileSizes`에 적힌 `golmok.pck` 크기를 새 크기로 바꾼다.
3. `tools/on.sh`: 로컬 PostgreSQL에 서버를 올리고(`server/test.sql`이 규칙 시험) 폰 크기 브라우저로 처음부터 끝까지 눌러 본다. 경로는 환경에 맞게 고친다.
4. main에 푸시하면 웹 주소에 반영된다.
- 그림은 임포트하지 않은 채 pck에 넣고 실행 중에 읽는다(`ui/art.gd`). webp와 png를 찾는다.
- 새 그림은 `tools/artproc.py`로 줄여 `godot/assets/art/`에 같은 이름으로 넣는다. 9분할 여백은 `ui/ui.gd`의 MARGINS, PADS.
- 글꼴 Jua에는 가운뎃점과 화살표 기호가 없다. 화면 문구에 쓰지 않는다.

## 남은 일
- 주주총회는 새벽상회만 된다. 다른 회사, 유저가 세운 회사의 상장은 아직 없다.
- 고용 계약, 창업, 택배 상하차, 중고 거래, 코인 채굴, 복권과 경기, 부동산은 아직 없다.
- 타이틀 음악과 효과음 없음.
