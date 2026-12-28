extends SceneTree
## 규칙 코어 검산. 실행: godot --headless -s res://tests/run_tests.gd
## 기획서의 검산 숫자를 그대로 단언한다. 실패가 있으면 종료 코드 1.

const EconomyScript = preload("res://core/economy.gd")
const OrderBookScript = preload("res://core/order_book.gd")
const MarginScript = preload("res://core/margin.gd")
const CompanyScript = preload("res://core/company.gd")
const VoteScript = preload("res://core/vote.gd")
const JobContractScript = preload("res://core/contract.gd")
const GameScript = preload("res://core/game.gd")

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	_test_economy()
	_test_margin()
	_test_order_book()
	_test_company()
	_test_vote()
	_test_contract()
	_test_game_trade_and_vote()
	_test_game_short()
	print("")
	print("통과 %d건, 실패 %d건" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _eq(label: String, got: Variant, want: Variant) -> void:
	if got == want:
		_passed += 1
	else:
		_failed += 1
		print("실패: %s -> 얻은 값 %s, 기대한 값 %s" % [label, str(got), str(want)])


func _test_economy() -> void:
	print("[economy]")
	_eq("수색: 폐지 12kg + 고철 3kg", EconomyScript.scavenge_value([
		{"kind": "paper", "kg": 12.0}, {"kind": "scrap", "kg": 3.0},
	]), 2640)
	_eq("수색: 구리선 2kg + 폐지 2.5kg", EconomyScript.scavenge_value([
		{"kind": "copper", "kg": 2.0}, {"kind": "paper", "kg": 2.5},
	]), 5100)
	_eq("수색: 모르는 종류는 0원", EconomyScript.scavenge_value([{"kind": "gold", "kg": 1.0}]), 0)
	_eq("상하차: 9연속, 파손 0", EconomyScript.loading_pay(9, 0), 8800)
	_eq("상하차: 연속 수당 상한", EconomyScript.loading_pay(40, 0), 10000)
	_eq("상하차: 파손 변상 상한", EconomyScript.loading_pay(0, 9), 3500)
	_eq("거래세 0.2%", EconomyScript.trade_tax(600000), 1200)
	_eq("과반: 10,000주", EconomyScript.majority_threshold(10000), 5001)
	_eq("과반: 9,999주", EconomyScript.majority_threshold(9999), 5000)
	_eq("금액 표기", EconomyScript.won(24340), "24,340원")
	_eq("금액 표기: 백만", EconomyScript.won(5850000), "5,850,000원")


func _test_margin() -> void:
	print("[margin]")
	# 신용: 자기 돈 400,000 + 대출 400,000 으로 400주(2,000원)
	_eq("빌릴 수 있는 돈", MarginScript.max_loan(400000), 400000)
	_eq("반대매매 선", MarginScript.margin_call_price(400, 400000), 1300)
	_eq("2,600원일 때 내 돈", MarginScript.margin_equity(400, 2600, 400000), 640000)
	_eq("1,300원일 때 내 돈", MarginScript.margin_equity(400, 1300, 400000), 120000)
	_eq("1,300원은 아직 반대매매 아님", MarginScript.is_margin_call(400, 1300, 400000), false)
	_eq("1,299원은 반대매매", MarginScript.is_margin_call(400, 1299, 400000), true)
	_eq("담보 비율 1,300원", MarginScript.collateral_ratio_pct(400, 1300, 400000), 130)
	# 공매도: 300주를 2,000원에 매도, 증거금 300,000
	_eq("공매도 증거금", MarginScript.short_required_margin(600000), 300000)
	_eq("강제 환매 선", MarginScript.short_force_price(300, 600000, 300000), 2500)
	_eq("2,500원은 아직 강제 환매 아님", MarginScript.is_short_forced(300, 2500, 600000, 300000), false)
	_eq("2,501원은 강제 환매", MarginScript.is_short_forced(300, 2501, 600000, 300000), true)
	_eq("대여료 6영업일", MarginScript.lending_fee(600000, 6), 3600)
	_eq("1,400원 환매 손익", MarginScript.short_pnl(300, 2000, 1400, 3600), 176400)
	_eq("2,500원 환매 손익", MarginScript.short_pnl(300, 2000, 2500, 0), -150000)


func _test_order_book() -> void:
	print("[order_book]")
	var book: OrderBookScript = OrderBookScript.new()
	book.place("a", "sell", 2010, 40)
	book.place("b", "sell", 2020, 60)
	book.place("c", "sell", 2010, 10)
	_eq("최우선 매도", book.best_ask(), 2010)
	var fills: Array[Dictionary] = book.place("x", "buy", 2020, 70)
	_eq("체결 건수", fills.size(), 3)
	_eq("1번 체결: 가격 우선", fills[0]["seller"], "a")
	_eq("1번 체결 수량", fills[0]["qty"], 40)
	_eq("1번 체결 금액", fills[0]["amount"], 80400)
	_eq("1번 체결 거래세", fills[0]["tax"], 160)
	_eq("2번 체결: 같은 가격은 시간 우선", fills[1]["seller"], "c")
	_eq("2번 체결 수량", fills[1]["qty"], 10)
	_eq("3번 체결 가격", fills[2]["price"], 2020)
	_eq("3번 체결: 일부 체결", fills[2]["qty"], 20)
	_eq("직전 체결가", book.last_price, 2020)
	var d: Dictionary = book.depth()
	_eq("남은 매도 잔량", d["asks"][0]["qty"], 40)
	# 체결되지 않는 매수는 호가창에 남는다
	_eq("안 닿는 매수는 체결 없음", book.place("x", "buy", 1990, 30).size(), 0)
	_eq("최우선 매수", book.best_bid(), 1990)
	# 매도 50주: 30주 체결, 20주는 남는다
	var fills2: Array[Dictionary] = book.place("y", "sell", 1990, 50)
	_eq("매도 체결 건수", fills2.size(), 1)
	_eq("매도 체결 수량", fills2[0]["qty"], 30)
	_eq("매도 체결: 매수자", fills2[0]["buyer"], "x")
	var d2: Dictionary = book.depth()
	_eq("남은 매도 최우선 가격", d2["asks"][0]["price"], 1990)
	_eq("남은 매도 최우선 잔량", d2["asks"][0]["qty"], 20)
	_eq("매수 호가 비었음", d2["bids"].size(), 0)
	_eq("자전거래 감지", book.has_crossing_own("y", "buy", 2000), true)
	_eq("남의 주문은 자전거래 아님", book.has_crossing_own("x", "buy", 2000), false)


func _test_company() -> void:
	print("[company]")
	var comp: CompanyScript = CompanyScript.new()
	comp.setup("saebyeok", "새벽상회", "hangyeol", {
		"hangyeol": 4300, "yujin": 600, "seoa": 300, "doyun_co": 3900, "public": 900,
	}, 2000)
	_eq("총 주식", comp.total_shares, 10000)
	_eq("한결 지분율", comp.share_pct("hangyeol"), 43.0)
	_eq("서아 지분율", comp.share_pct("seoa"), 3.0)
	_eq("시가총액", comp.market_cap(), 20000000)
	_eq("주식 이동", comp.transfer("yujin", "doyun_co", 400), true)
	_eq("이동 뒤 유진", comp.holding("yujin"), 200)
	_eq("보유보다 많이는 못 옮김", comp.transfer("seoa", "yujin", 301), false)
	_eq("분기 발행 한도", comp.issue_room(), 2000)
	_eq("한도 안 발행", comp.issue_new("seoa", 2000)["ok"], true)
	_eq("발행 뒤 총 주식", comp.total_shares, 12000)
	_eq("한도 초과 발행 실패", comp.issue_new("seoa", 1)["ok"], false)
	comp.new_quarter()
	comp.issuance_frozen = true
	_eq("표결 중 발행 실패", comp.issue_new("seoa", 1)["ok"], false)


func _new_vote() -> VoteScript:
	var vote: VoteScript = VoteScript.new()
	vote.open("대표 해임안", "saebyeok", {
		"hangyeol": 4300, "yujin": 600, "seoa": 300, "doyun_co": 3900, "public": 900,
	}, 10000)
	vote.cast("doyun_co", "yes")
	vote.cast("public", "yes")
	vote.cast("hangyeol", "no")
	vote.cast("yujin", "no")
	return vote


func _test_vote() -> void:
	print("[vote]")
	var v0: VoteScript = _new_vote()
	_eq("사전 투표 찬성", v0.yes_count(), 4800)
	_eq("사전 투표 반대", v0.no_count(), 4900)
	_eq("미투표", v0.pending_count(), 300)
	_eq("가결 기준", v0.threshold(), 5001)
	_eq("명부에 없는 사람", v0.cast("stranger", "yes")["ok"], false)

	var v1: VoteScript = _new_vote()
	v1.cast("seoa", "yes")
	_eq("찬성 시 찬성 합계", v1.yes_count(), 5100)
	_eq("찬성 시 가결", v1.close(), true)

	var v2: VoteScript = _new_vote()
	v2.cast("seoa", "no")
	_eq("반대 시 반대 합계", v2.no_count(), 5200)
	_eq("반대 시 부결", v2.close(), false)

	var v3: VoteScript = _new_vote()
	v3.cast("seoa", "abstain")
	_eq("기권 시 찬성 합계", v3.yes_count(), 4800)
	_eq("기권 시 기권 합계", v3.abstain_count(), 300)
	_eq("기권 시 미투표 없음", v3.pending_count(), 0)
	_eq("기권 시 부결", v3.close(), false)
	_eq("마감 뒤 투표 불가", v3.cast("seoa", "yes")["ok"], false)

	# 마감 전에는 바꿀 수 있다
	var v4: VoteScript = _new_vote()
	v4.cast("seoa", "no")
	v4.cast("seoa", "yes")
	_eq("바꾼 표가 반영됨", v4.yes_count(), 5100)


func _test_contract() -> void:
	print("[contract]")
	var job: JobContractScript = JobContractScript.new()
	job.setup("hangyeol", "seoa", "saebyeok", 5000, 20)
	_eq("필요 예치금 12판분", job.required_escrow(), 60000)
	job.deposit(59999)
	_eq("예치금 모자라면 공고 불가", job.post()["ok"], false)
	job.deposit(1)
	_eq("예치금 채우면 공고", job.post()["ok"], true)
	var cash: int = 0
	var shares: int = 0
	for i: int in range(12):
		var r: Dictionary = job.settle_run()
		if bool(r["ok"]):
			cash += int(r["cash"])
			shares += int(r["shares"])
	_eq("12판 현금", cash, 60000)
	_eq("12판 주식", shares, 240)
	_eq("예치금 소진", job.escrow, 0)
	_eq("예치금 떨어지면 공고 중단", job.active, false)
	_eq("중단 뒤 정산 불가", job.settle_run()["ok"], false)
	job.deposit(60000)
	job.post()
	var r13: Dictionary = job.settle_run()
	_eq("다시 채우면 정산", r13["ok"], true)
	_eq("13판째 판 수", job.runs_done, 13)


func _test_game_trade_and_vote() -> void:
	print("[game: 거래와 표결]")
	var g: Node = GameScript.new()
	g.reset()
	_eq("시작 현금", g.me()["cash"], 24340)
	_eq("시작 보유", g.me()["shares"]["saebyeok"], 300)
	_eq("시작 순자산", g.net_worth("seoa"), 624340)
	_eq("순위 1위", g.ranking()[0]["id"], "hangyeol")
	_eq("시세", g.prices()["copper"], 2400)
	var ob: Dictionary = g.order_book("saebyeok")
	_eq("최우선 매도 호가", ob["asks"][0]["price"], 2010)
	_eq("최우선 매수 호가", ob["bids"][0]["price"], 1990)
	_eq("직전가", ob["last"], 2000)

	_eq("수색 정산", g.scavenge_payout([{"kind": "paper", "kg": 12.0}, {"kind": "scrap", "kg": 3.0}]), 2640)
	_eq("수색 뒤 현금", g.me()["cash"], 26980)

	var vs: Dictionary = g.vote_state("saebyeok")
	_eq("표결 찬성", vs["yes"], 4800)
	_eq("표결 반대", vs["no"], 4900)
	_eq("표결 미투표", vs["pending"], 300)
	_eq("표결 기준", vs["threshold"], 5001)
	_eq("내 의결권", vs["my_votes"], 300)

	_eq("돈이 모자란 매수 실패", g.place_order("seoa", "saebyeok", "buy", 2010, 100, "cash")["ok"], false)
	_eq("가진 것보다 많은 매도 실패", g.place_order("seoa", "saebyeok", "sell", 2100, 301, "cash")["ok"], false)

	var r1: Dictionary = g.place_order("seoa", "saebyeok", "buy", 2010, 10, "cash")
	_eq("현금 매수 성공", r1["ok"], true)
	_eq("현금 매수 체결 수", r1["fills"].size(), 1)
	_eq("현금 매수 뒤 현금", g.me()["cash"], 6880)
	_eq("현금 매수 뒤 보유", g.me()["shares"]["saebyeok"], 310)
	_eq("회사 직전가", g.company("saebyeok")["last_price"], 2010)

	var r2: Dictionary = g.place_order("seoa", "saebyeok", "buy", 2010, 6, "margin")
	_eq("신용 매수 성공", r2["ok"], true)
	_eq("신용 매수 뒤 현금", g.me()["cash"], 850)
	_eq("신용 대출", g.leverage_status("seoa", "saebyeok")["loan"], 6030)
	_eq("신용 매수 뒤 보유", g.me()["shares"]["saebyeok"], 316)
	_eq("거래 뒤 순자산", g.net_worth("seoa"), 629980)
	_eq("기준일 뒤에 산 주식은 표결권 없음", g.vote_state("saebyeok")["my_votes"], 300)
	_eq("주식 총합 유지", _sum_holders(g.company("saebyeok")), 10000)

	var r3: Dictionary = g.cast_vote("seoa", "saebyeok", "yes")
	_eq("투표 성공", r3["ok"], true)
	var vs2: Dictionary = g.vote_state("saebyeok")
	_eq("가결 찬성 합계", vs2["yes"], 5100)
	_eq("자동 마감", vs2["closed"], true)
	_eq("가결", vs2["passed"], true)
	_eq("대표 해임", g.company("saebyeok")["ceo"], "")
	_eq("마감 뒤 재투표 불가", g.cast_vote("seoa", "saebyeok", "no")["ok"], false)
	g.free()

	# 반대와 기권은 부결
	var g2: Node = GameScript.new()
	g2.reset()
	g2.cast_vote("seoa", "saebyeok", "no")
	_eq("반대: 부결", g2.vote_state("saebyeok")["passed"], false)
	_eq("반대: 반대 합계", g2.vote_state("saebyeok")["no"], 5200)
	_eq("반대: 대표 유지", g2.company("saebyeok")["ceo"], "hangyeol")
	g2.free()

	var g3: Node = GameScript.new()
	g3.reset()
	g3.cast_vote("seoa", "saebyeok", "abstain")
	_eq("기권: 마감", g3.vote_state("saebyeok")["closed"], true)
	_eq("기권: 부결", g3.vote_state("saebyeok")["passed"], false)
	_eq("기권: 찬성 합계 그대로", g3.vote_state("saebyeok")["yes"], 4800)
	g3.free()


func _test_game_short() -> void:
	print("[game: 공매도]")
	var g: Node = GameScript.new()
	g.reset()
	_eq("직전가보다 낮은 공매도 실패", g.place_order("seoa", "saebyeok", "sell", 1990, 10, "short")["ok"], false)
	_eq("매수에 공매도 방식 실패", g.place_order("seoa", "saebyeok", "buy", 2010, 1, "short")["ok"], false)
	_eq("빌릴 수 있는 주식", g.lendable_shares("saebyeok"), 600)
	var r: Dictionary = g.place_order("seoa", "saebyeok", "sell", 2050, 10, "short")
	_eq("공매도 주문 성공", r["ok"], true)
	_eq("공매도 주문은 호가창에 남음", r["fills"].size(), 0)
	_eq("증거금만큼 묶임", g.available_cash("seoa"), 14090)
	_eq("빌려줄 주식 줄어듦", g.lendable_shares("saebyeok"), 590)

	# 유진이 2,050원까지 310주를 사면 NPC 매도 300주와 서아의 공매도 10주가 체결된다
	var r2: Dictionary = g.place_order("yujin", "saebyeok", "buy", 2050, 310, "cash")
	_eq("유진 매수 성공", r2["ok"], true)
	_eq("유진 체결 건수", r2["fills"].size(), 5)
	_eq("공매도 잔고", g.leverage_status("seoa", "saebyeok")["short_qty"], 10)
	_eq("공매도 뒤 서아 현금", g.me()["cash"], 44799)
	_eq("공매도 대금과 증거금은 묶임", g.available_cash("seoa"), 14090)
	_eq("공매도 뒤 서아 순자산", g.net_worth("seoa"), 639299)
	var c: Dictionary = g.company("saebyeok")
	_eq("유진 보유", c["holders"]["yujin"], 910)
	_eq("일반 주주 보유", c["holders"]["public"], 590)
	_eq("주식 총합 유지", _sum_holders(c), 10000)
	_eq("거래세 합계", g.tax_collected(), 160 + 242 + 324 + 489 + 41)
	g.free()


func _sum_holders(company: Dictionary) -> int:
	var total: int = 0
	var holders: Dictionary = company["holders"]
	for key: Variant in holders.keys():
		total += int(holders[key])
	return total
