# 골목상장 규칙 코어

화면과 분리된 게임 규칙이다. 화면 코드는 오토로드 `Game`(core/game.gd)의 공개 함수만 부른다.

Godot 4.5.1 웹 엔진으로 실행해 화면 이동, 수색, 주문, 투표를 확인했다. 규칙 테스트 142건 통과. 에디터와 실기기에서는 아직 확인하지 않았다.

## 실행

```
godot --headless --path . -s res://tests/run_tests.gd
```

마지막 줄에 `통과 N건, 실패 0건`이 나오면 정상이다. 실패가 있으면 종료 코드가 1이다.
파일끼리는 `preload`로 참조하므로 에디터에서 프로젝트를 한 번도 열지 않았어도 테스트가 돌도록 썼다.

## 파일

| 파일 | 역할 |
| --- | --- |
| economy.gd (`Economy`) | 상수(시세, 임금, 세율, 담보 비율)와 순수 계산. 수색 정산, 상하차 임금, 거래세, 과반 기준, 금액 표기 |
| order_book.gd (`OrderBook`) | 한 종목의 지정가 호가창. 가격-시간 우선, 일부 체결. 돈과 주식은 옮기지 않고 체결 내역만 돌려준다 |
| margin.gd (`Margin`) | 신용 매수의 담보 비율과 반대매매 선, 공매도 증거금과 강제 환매 선, 이자와 대여료 |
| company.gd (`Company`) | 총 주식 수, 주주별 보유, 주식 이동, 신주 발행(분기 20% 한도, 표결 중 동결), 지분율 |
| vote.gd (`Vote`) | 안건, 기준일 명부 고정, 찬성·반대·기권, 전체 의결권 과반 판정, 마감 |
| contract.gd (`JobContract`) | 판당 현금과 주식, 급여 예치금(12판분), 한 판 정산, 예치금 부족 시 공고 중단 |
| game.gd (오토로드 `Game`) | 한 기기 안의 상태와 화면용 인터페이스. 체결 정산(현금, 대출, 공매도 잔고, 세금)을 한다 |
| ../tests/run_tests.gd | 기획서 검산 숫자를 단언하는 테스트 |

## Game 인터페이스

```
signal changed
me() -> {id, name, cash, shares:{company_id:int}}
prices() -> {paper:120, scrap:400, copper:2400}
add_cash(player_id, amount, reason)
scavenge_payout(items) -> int            # items = [{kind, kg}]
company(id) -> {id, name, total_shares, holders, last_price, ceo, market_cap}
order_book(company_id) -> {asks:[{price,qty}], bids:[{price,qty}], last}
place_order(player_id, company_id, side, price, qty, mode) -> {ok, msg, fills}
vote_state(company_id) -> {title, yes, no, pending, total, threshold, my_votes, closed, passed, abstain, my_choice}
cast_vote(player_id, company_id, choice) -> {ok, msg}
net_worth(player_id) -> int
ranking() -> [{id, name, net_worth}]
```

요청받은 것 외에 덧붙인 함수: `reset()`, `loading_payout(streak, broken)`, `available_cash(player_id)`, `available_shares(player_id, company_id)`, `lendable_shares(company_id)`, `leverage_status(player_id, company_id)`, `close_vote(company_id)`, `job_contracts()`, `tax_collected()`.

`asks`는 낮은 가격부터, `bids`는 높은 가격부터 온다. 매도 호가를 위에 높은 가격부터 그리려면 화면에서 `asks`를 뒤집는다.

## 시작 상태

- 회사 `saebyeok`(새벽상회) 10,000주: hangyeol 4,300 / yujin 600 / seoa 300 / doyun_co 3,900 / public 900. 현재가 2,000원.
- 나는 `seoa`, 현금 24,340원.
- 호가창: `public`의 매도 2,010원 40주, 2,020원 60주, 2,030원 80주, 2,040원 120주. `npc_mm`의 매수 1,990원 60주, 1,980원 150주, 1,970원 100주, 1,960원 210주.
- 대표 해임안: 찬성 4,800(doyun_co + public), 반대 4,900(hangyeol + yujin), seoa 300주 미투표.

## 규칙을 이렇게 정했다 (기획서에 없어 임의로 정한 것)

- 거래세 0.2%는 매도자가 낸다. 원 미만은 버린다.
- 체결가는 먼저 호가창에 있던 주문의 가격이다.
- 신용 매수는 체결 금액의 절반을 대출로 잡는다. 주식을 팔면 그 대금으로 대출부터 갚는다.
- 공매도는 `public`이 가진 주식 중 매도 주문에 걸리지 않은 수량만 빌릴 수 있다. 직전 체결가보다 낮게 낼 수 없다. 체결될 때 주식이 `public`에서 매수자로 넘어가고, 매도 대금과 증거금(50%)은 묶인다.
- 공매도 잔고가 있는 사람이 주식을 사면 그 주식으로 먼저 갚는다.
- 자기 주문끼리 체결되는 주문은 거절한다.
- `cast_vote`는 미투표 의결권이 0이 되면 자동으로 마감한다. 시각에 따른 마감은 화면이나 타이머가 `close_vote`를 부른다.
- 표결이 열려 있는 동안 신주 발행은 막힌다.
- hangyeol, yujin, doyun_co, npc_mm의 시작 현금(150,000 / 800,000 / 300,000 / 5,000,000원)은 임의 값이다.

## 아직 없는 것

- 반대매매와 강제 환매의 자동 실행. 선을 넘었는지 알려 주는 `leverage_status`까지만 있다. 3영업일 유예에는 시간 흐름이 필요하다.
- 영업일 진행, 이자와 대여료 차감, 상하한 30%.
- 주문 취소 화면용 함수(호가창의 `cancel_owner`만 있다).
- 고용 계약의 주식 지급을 회사 장부에 반영하는 연결. `JobContract`는 지급할 금액과 주식 수만 돌려준다.
- 서버. 지금은 한 기기 안의 상태다.
