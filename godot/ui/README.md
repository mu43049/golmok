# 골목상장 화면 코드

Godot 4.5.1, GDScript, 세로 1080×1920 기준. 웹 엔진으로 실행해 화면을 확인했다. 에디터와 실기기에서는 아직 확인하지 않았다.

## 폴더

```
project.godot        프로젝트 설정. 오토로드 Game = res://core/game.gd
scenes/main.tscn     시작 장면(루트 Control + main.gd 만 있음)
scenes/main.gd       위 정보 줄(현금, 친구 중 N위) + 아래 탭 5개 + 화면 전환
scenes/street.gd     골목 화면, "수색 시작"
scenes/scavenge.gd   골목 수색 미니게임(30초, 4×4 손수레)
scenes/stock.gd      증권: 현재가, 호가창, 매수·매도·신용 2배·공매도
scenes/meeting.gd    주주총회: 전광판, 가결 기준, 찬성·반대·기권
scenes/info.gd       가방(보유 주식), 지갑(순자산과 실시간 재산 순위)
ui/art.gd            그림 찾기. Art.tex("이름")
ui/ui.gd             패널·버튼·글자를 놓는 도우미
assets/art/          그림 PNG
assets/font/jua.ttf  기본 글꼴(OFL)
core/, tests/        규칙 코어. 다른 담당이 만든다. 여기서는 건드리지 않는다.
```

장면 파일은 `main.tscn` 하나뿐이고, 나머지 노드는 각 스크립트의 `_ready()`에서 코드로 만든다.

## 그림 바꾸는 법

`assets/art/`에 **아래 이름 그대로** PNG를 넣으면 다음 실행부터 자동으로 바뀐다. 코드는 고칠 필요가 없다. 파일이 없으면 회색 네모(자리표시)가 보인다.

UI 모양은 코드로 그리지 않는다. 패널·버튼·아이콘은 전부 이 PNG에서 온다.

지금 들어 있는 것(지피티 제작):

- `bg_street_night.png`, `bg_meeting_hall.png`
- `ch_player_walk_cart.png`, `ch_player_point.png`, `ch_founder_angry.png`, `ch_clerk_worried.png`

아직 없어서 회색으로 보이는 것:

- 배경·로고: `bg_title`, `logo_golmok` (코드에서 아직 쓰지 않음. 타이틀 화면 미구현)
- 소품: `prop_box_paper`, `prop_scrap_metal`, `prop_copper_wire`, `prop_broken_fan`, `prop_mystery_card`, `prop_cart_grid`
- 패널·버튼: `ui_panel_cream`, `ui_panel_dark`, `ui_btn_orange`, `ui_btn_red`, `ui_btn_blue`, `ui_btn_gray`, `ui_pill_dark`, `ui_tabbar`, `ui_badge_red`, `ui_speech_bubble`, `ui_phone_frame`, `ui_board_vote`
- 아이콘: `ic_coin`, `ic_trophy`, `ic_menu`, `ic_back`, `ic_help`, `ic_tab_street`, `ic_tab_bag`, `ic_tab_stock`, `ic_tab_vote`, `ic_tab_wallet`

그림 규격:

- 패널·버튼(`ui_*`)은 9분할로 늘여 쓴다. 모서리 장식은 바깥 40~64px 안에 두고 가운데는 단색에 가깝게, 글자 없이 그린다.
- `prop_cart_grid`는 정사각형 한 장에 4×4 칸이 그려진 손수레 바닥이다. 560×560으로 늘여 놓는다.
- 소품(`prop_*`)은 칸 크기에 맞춰 늘어난다(1×1, 2×1, 2×2). 투명 배경, 꽉 차게.
- 캐릭터·아이콘은 투명 배경. 비율을 지켜 가운데에 놓는다.

## 규칙 코어와 맞닿는 곳

오토로드 `Game`의 다음 것만 쓴다: `changed` 신호, `me`, `prices`, `scavenge_payout`, `company`, `order_book`, `place_order`, `vote_state`, `cast_vote`, `net_worth`, `ranking`. 회사 id는 `"saebyeok"`.

코어와 맞춰 봐야 하는 가정:

- `me().shares`는 `{회사id: 주식 수}` 사전으로 읽는다.
- `scavenge_payout`에 넘기는 `kind`는 `paper`, `scrap`, `copper` 외에 `fan`(고장 난 선풍기), `card`(감정 전 카드)도 있다. 코어가 이 둘의 값을 정해야 한다.
- 신용 2배는 `place_order(..., "buy", ..., "margin")`, 공매도는 `place_order(..., "sell", ..., "short")`로 보낸다.

## 아직 없는 것

타이틀 화면, 채용 계약서, 메신저, 뉴스, 가방의 물건 목록.
