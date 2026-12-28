extends Node
## 오토로드 "Game". 한 기기 안의 게임 상태와 화면이 부르는 인터페이스.
## 화면 코드는 이 파일의 공개 함수만 부르고, 규칙은 core/ 의 다른 파일이 계산한다.
## 나중에 서버로 옮길 때는 이 파일의 함수 본문만 서버 호출로 바꾸면 된다.

signal changed

const EconomyScript = preload("res://core/economy.gd")
const OrderBookScript = preload("res://core/order_book.gd")
const MarginScript = preload("res://core/margin.gd")
const CompanyScript = preload("res://core/company.gd")
const VoteScript = preload("res://core/vote.gd")
const JobContractScript = preload("res://core/contract.gd")

const ME_ID: String = "seoa"
## 주식을 빌려주는 쪽(일반 주주 묶음). 공매도는 여기서 빌린 주식만 팔 수 있다.
const LENDER_ID: String = "public"
const MARKET_MAKER_ID: String = "npc_mm"

var _players: Dictionary = {}  # id -> {id, name, cash, ranked, loans:{cid:int}, shorts:{cid:{qty,proceeds,margin}}}
var _companies: Dictionary = {}  # id -> Company
var _books: Dictionary = {}  # 회사 id -> OrderBook
var _votes: Dictionary = {}  # 회사 id -> Vote
var _contracts: Array = []  # JobContract
var _ledger: Array[Dictionary] = []  # 현금 변동 기록 {player, amount, reason}
var _tax_collected: int = 0


func _ready() -> void:
	reset()


## 시작 상태로 되돌린다. 기획서의 주총 장면 직전이다.
func reset() -> void:
	_players = {}
	_companies = {}
	_books = {}
	_votes = {}
	_contracts = []
	_ledger = []
	_tax_collected = 0

	_add_player("seoa", "서아", 24340, true)
	_add_player("hangyeol", "한결", 150000, true)
	_add_player("yujin", "유진", 800000, true)
	_add_player("doyun_co", "달리는냉장", 300000, true)
	_add_player(LENDER_ID, "일반 주주", 0, false)
	_add_player(MARKET_MAKER_ID, "시장조성자", 5000000, false)

	var comp: CompanyScript = CompanyScript.new()
	comp.setup("saebyeok", "새벽상회", "hangyeol", {
		"hangyeol": 4300,
		"yujin": 600,
		"seoa": 300,
		"doyun_co": 3900,
		LENDER_ID: 900,
	}, 2000)
	_companies[comp.id] = comp

	var book: OrderBookScript = OrderBookScript.new()
	book.last_price = 2000
	# NPC 매도 2,010~2,040원 (일반 주주 물량 300주)
	book.place(LENDER_ID, "sell", 2010, 40, "cash")
	book.place(LENDER_ID, "sell", 2020, 60, "cash")
	book.place(LENDER_ID, "sell", 2030, 80, "cash")
	book.place(LENDER_ID, "sell", 2040, 120, "cash")
	# NPC 매수 1,960~1,990원
	book.place(MARKET_MAKER_ID, "buy", 1990, 60, "cash")
	book.place(MARKET_MAKER_ID, "buy", 1980, 150, "cash")
	book.place(MARKET_MAKER_ID, "buy", 1970, 100, "cash")
	book.place(MARKET_MAKER_ID, "buy", 1960, 210, "cash")
	_books[comp.id] = book

	# 대표 해임안: 찬성 4,800(달리는냉장 3,900 + 일반 주주 위임 900), 반대 4,900(한결 4,300 + 유진 600)
	var vote: VoteScript = VoteScript.new()
	vote.open("대표 해임안", comp.id, comp.holders, comp.total_shares)
	vote.cast("doyun_co", VoteScript.YES)
	vote.cast(LENDER_ID, VoteScript.YES)
	vote.cast("hangyeol", VoteScript.NO)
	vote.cast("yujin", VoteScript.NO)
	_votes[comp.id] = vote
	comp.issuance_frozen = true

	# 서아의 야간 근무 계약: 판당 5,000원 + 20주, 예치금 12판분
	var job: JobContractScript = JobContractScript.new()
	job.setup("hangyeol", "seoa", comp.id, 5000, 20)
	job.deposit(job.required_escrow())
	job.post()
	_contracts.append(job)

	changed.emit()


func _add_player(id: String, display_name: String, cash: int, ranked: bool) -> void:
	_players[id] = {
		"id": id,
		"name": display_name,
		"cash": cash,
		"ranked": ranked,
		"loans": {},
		"shorts": {},
	}


# ---------------------------------------------------------------- 조회

## 나: {id, name, cash, shares:{company_id:int}}
func me() -> Dictionary:
	var p: Dictionary = _players[ME_ID]
	var shares: Dictionary = {}
	for cid: Variant in _companies.keys():
		var comp: CompanyScript = _companies[cid]
		shares[str(cid)] = comp.holding(ME_ID)
	return {
		"id": ME_ID,
		"name": str(p["name"]),
		"cash": int(p["cash"]),
		"shares": shares,
	}


## 고물 시세: {paper:120, scrap:400, copper:2400}
func prices() -> Dictionary:
	return EconomyScript.PRICES.duplicate()


## 회사: {id, name, total_shares, holders:{pid:int}, last_price} (+ ceo, market_cap). 없으면 빈 Dictionary.
func company(id: String) -> Dictionary:
	if not _companies.has(id):
		return {}
	var comp: CompanyScript = _companies[id]
	return comp.to_dict()


## 호가창: {asks:[{price,qty}], bids:[{price,qty}], last}. asks는 낮은 가격부터, bids는 높은 가격부터.
func order_book(company_id: String) -> Dictionary:
	if not _books.has(company_id):
		return {"asks": [], "bids": [], "last": 0}
	var book: OrderBookScript = _books[company_id]
	return book.depth()


## 표결 상태: {title, yes, no, pending, total, threshold, my_votes, closed, passed} (+ abstain, my_choice)
func vote_state(company_id: String) -> Dictionary:
	if not _votes.has(company_id):
		return {
			"title": "", "yes": 0, "no": 0, "pending": 0, "total": 0, "threshold": 0,
			"my_votes": 0, "closed": true, "passed": false, "abstain": 0, "my_choice": "",
		}
	var vote: VoteScript = _votes[company_id]
	return {
		"title": vote.title,
		"yes": vote.yes_count(),
		"no": vote.no_count(),
		"pending": vote.pending_count(),
		"total": vote.total,
		"threshold": vote.threshold(),
		"my_votes": vote.votes_of(ME_ID),
		"closed": vote.closed,
		"passed": vote.passed,
		"abstain": vote.abstain_count(),
		"my_choice": vote.choice_of(ME_ID),
	}


## 순자산 = 현금 + 주식 시가 - 신용 대출 - 공매도로 갚아야 할 주식의 시가.
func net_worth(player_id: String) -> int:
	if not _players.has(player_id):
		return 0
	var p: Dictionary = _players[player_id]
	var worth: int = int(p["cash"])
	var loans: Dictionary = p["loans"]
	var shorts: Dictionary = p["shorts"]
	for cid: Variant in _companies.keys():
		var comp: CompanyScript = _companies[cid]
		worth += comp.holding(player_id) * comp.last_price
		worth -= int(loans.get(cid, 0))
		if shorts.has(cid):
			var pos: Dictionary = shorts[cid]
			worth -= int(pos["qty"]) * comp.last_price
	return worth


## 재산 순위: [{id, name, net_worth}] 순자산 내림차순. 부를 때마다 최신 값으로 계산한다.
func ranking() -> Array:
	var rows: Array = []
	for pid: Variant in _players.keys():
		var p: Dictionary = _players[pid]
		if not bool(p["ranked"]):
			continue
		rows.append({"id": str(pid), "name": str(p["name"]), "net_worth": net_worth(str(pid))})
	rows.sort_custom(_rank_before)
	return rows


func _rank_before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["net_worth"]) == int(b["net_worth"]):
		return str(a["id"]) < str(b["id"])
	return int(a["net_worth"]) > int(b["net_worth"])


## 주문에 쓸 수 있는 현금 = 현금 - 미체결 주문에 묶인 돈 - 공매도 대금과 증거금.
@warning_ignore("integer_division")
func available_cash(player_id: String) -> int:
	if not _players.has(player_id):
		return 0
	var p: Dictionary = _players[player_id]
	var avail: int = int(p["cash"])
	for cid: Variant in _books.keys():
		var book: OrderBookScript = _books[cid]
		for o: Dictionary in book.orders_of(player_id):
			var amount: int = int(o["price"]) * int(o["qty"])
			if str(o["side"]) == "buy":
				if str(o["mode"]) == "margin":
					avail -= amount - amount / 2
				else:
					avail -= amount
			elif str(o["mode"]) == "short":
				avail -= MarginScript.short_required_margin(amount)
	var shorts: Dictionary = p["shorts"]
	for cid2: Variant in shorts.keys():
		var pos: Dictionary = shorts[cid2]
		avail -= int(pos["proceeds"]) + int(pos["margin"])
	return avail


## 팔 수 있는 주식 = 보유 - 미체결 매도 주문 수량. 대여자는 공매도용으로 빌려주기로 한 수량도 뺀다.
func available_shares(player_id: String, company_id: String) -> int:
	if not _companies.has(company_id):
		return 0
	var comp: CompanyScript = _companies[company_id]
	var book: OrderBookScript = _books[company_id]
	var avail: int = comp.holding(player_id)
	for o: Dictionary in book.orders_of(player_id):
		if str(o["side"]) == "sell" and str(o["mode"]) != "short":
			avail -= int(o["qty"])
	if player_id == LENDER_ID:
		avail -= book.resting_qty("sell", "short")
	return avail


## 지금 빌릴 수 있는 주식 수.
func lendable_shares(company_id: String) -> int:
	return maxi(available_shares(LENDER_ID, company_id), 0)


## 신용·공매도 상태: {loan, call_price, margin_called, short_qty, short_force_price, short_forced}
func leverage_status(player_id: String, company_id: String) -> Dictionary:
	var out: Dictionary = {
		"loan": 0, "call_price": 0, "margin_called": false,
		"short_qty": 0, "short_force_price": 0, "short_forced": false,
	}
	if not _players.has(player_id) or not _companies.has(company_id):
		return out
	var p: Dictionary = _players[player_id]
	var comp: CompanyScript = _companies[company_id]
	var loans: Dictionary = p["loans"]
	var loan: int = int(loans.get(company_id, 0))
	var held: int = comp.holding(player_id)
	out["loan"] = loan
	out["call_price"] = MarginScript.margin_call_price(held, loan)
	out["margin_called"] = MarginScript.is_margin_call(held, comp.last_price, loan)
	var shorts: Dictionary = p["shorts"]
	if shorts.has(company_id):
		var pos: Dictionary = shorts[company_id]
		var q: int = int(pos["qty"])
		out["short_qty"] = q
		out["short_force_price"] = MarginScript.short_force_price(q, int(pos["proceeds"]), int(pos["margin"]))
		out["short_forced"] = MarginScript.is_short_forced(q, comp.last_price, int(pos["proceeds"]), int(pos["margin"]))
	return out


## 걷힌 거래세 합계(소각되는 돈).
func tax_collected() -> int:
	return _tax_collected


# ---------------------------------------------------------------- 행동

## 현금을 더하거나(양수) 뺀다(음수). 사유를 기록한다.
func add_cash(player_id: String, amount: int, reason: String) -> void:
	if not _players.has(player_id):
		return
	var p: Dictionary = _players[player_id]
	p["cash"] = int(p["cash"]) + amount
	_ledger.append({"player": player_id, "amount": amount, "reason": reason})
	changed.emit()


## 골목 수색 정산. items = [{kind:String, kg:float}]. 내 현금에 더하고 금액을 돌려준다.
func scavenge_payout(items: Array) -> int:
	var amount: int = EconomyScript.scavenge_value(items)
	if amount > 0:
		add_cash(ME_ID, amount, "골목 수색")
	return amount


## 택배 상하차 정산. 내 현금에 더하고 금액을 돌려준다.
func loading_payout(streak: int, broken: int) -> int:
	var amount: int = EconomyScript.loading_pay(streak, broken)
	add_cash(ME_ID, amount, "택배 상하차")
	return amount


## 주문. side "buy"/"sell", mode "cash"/"margin"(신용 매수)/"short"(공매도).
## 반환 {ok:bool, msg:String, fills:Array}
@warning_ignore("integer_division")
func place_order(player_id: String, company_id: String, side: String, price: int, qty: int, mode: String) -> Dictionary:
	if not _players.has(player_id):
		return _fail("없는 플레이어예요.")
	if not _companies.has(company_id):
		return _fail("없는 종목이에요.")
	if price <= 0 or qty <= 0:
		return _fail("가격과 수량은 1 이상이어야 해요.")
	if side != "buy" and side != "sell":
		return _fail("매수와 매도 중에서 골라 주세요.")
	if mode != "cash" and mode != "margin" and mode != "short":
		return _fail("알 수 없는 주문 방식이에요.")
	if side == "buy" and mode == "short":
		return _fail("공매도는 매도 주문에서만 쓸 수 있어요.")
	if side == "sell" and mode == "margin":
		return _fail("신용은 매수 주문에서만 쓸 수 있어요.")

	var comp: CompanyScript = _companies[company_id]
	var book: OrderBookScript = _books[company_id]
	if book.has_crossing_own(player_id, side, price):
		return _fail("내가 낸 반대편 주문과 체결될 수 없어요.")

	var cost: int = price * qty
	var cash_free: int = available_cash(player_id)
	if side == "buy":
		var need: int = cost if mode == "cash" else cost - cost / 2
		if cash_free < need:
			return _fail("현금이 모자라요. 필요한 돈 %s, 쓸 수 있는 돈 %s." % [EconomyScript.won(need), EconomyScript.won(cash_free)])
	elif mode == "cash":
		var shares_free: int = available_shares(player_id, company_id)
		if shares_free < qty:
			return _fail("팔 수 있는 주식이 모자라요. 보유 %s주." % EconomyScript.comma(maxi(shares_free, 0)))
	else:
		if player_id == LENDER_ID:
			return _fail("주식을 빌려주는 쪽은 공매도할 수 없어요.")
		if price < book.last_price:
			return _fail("공매도는 직전 체결가 %s보다 낮게 팔 수 없어요." % EconomyScript.won(book.last_price))
		var lendable: int = lendable_shares(company_id)
		if lendable < qty:
			return _fail("빌릴 수 있는 주식이 모자라요. 지금 %s주까지 빌릴 수 있어요." % EconomyScript.comma(lendable))
		var margin_need: int = MarginScript.short_required_margin(cost)
		if cash_free < margin_need:
			return _fail("증거금이 모자라요. 필요한 돈 %s, 쓸 수 있는 돈 %s." % [EconomyScript.won(margin_need), EconomyScript.won(cash_free)])

	var fills: Array[Dictionary] = book.place(player_id, side, price, qty, mode)
	var filled: int = 0
	for f: Dictionary in fills:
		_apply_fill(comp, f)
		filled += int(f["qty"])
	comp.last_price = book.last_price
	changed.emit()

	var msg: String = ""
	if filled == qty:
		msg = "%s주가 모두 체결됐어요." % EconomyScript.comma(filled)
	elif filled > 0:
		msg = "%s주가 체결됐고 %s주는 호가창에 남았어요." % [EconomyScript.comma(filled), EconomyScript.comma(qty - filled)]
	else:
		msg = "주문 %s주가 호가창에 올라갔어요." % EconomyScript.comma(qty)
	return {"ok": true, "msg": msg, "fills": fills}


## 투표. choice "yes"/"no"/"abstain". 모든 의결권이 투표를 마치면 자동으로 마감한다.
func cast_vote(player_id: String, company_id: String, choice: String) -> Dictionary:
	if not _votes.has(company_id):
		return {"ok": false, "msg": "진행 중인 표결이 없어요."}
	var vote: VoteScript = _votes[company_id]
	var result: Dictionary = vote.cast(player_id, choice)
	if not bool(result["ok"]):
		return {"ok": false, "msg": str(result["msg"])}
	var msg: String = "투표했어요. 마감 전에는 바꿀 수 있어요."
	if vote.pending_count() == 0:
		msg = _close_vote_internal(company_id)
	changed.emit()
	return {"ok": true, "msg": msg}


## 표결을 지금 마감한다(마감 시각이 됐을 때 화면이나 타이머가 부른다).
func close_vote(company_id: String) -> Dictionary:
	if not _votes.has(company_id):
		return {"ok": false, "msg": "진행 중인 표결이 없어요."}
	var vote: VoteScript = _votes[company_id]
	if vote.closed:
		return {"ok": false, "msg": "이미 마감된 표결이에요."}
	var msg: String = _close_vote_internal(company_id)
	changed.emit()
	return {"ok": true, "msg": msg}


func _close_vote_internal(company_id: String) -> String:
	var vote: VoteScript = _votes[company_id]
	var comp: CompanyScript = _companies[company_id]
	var passed: bool = vote.close()
	comp.issuance_frozen = false
	if passed:
		comp.ceo_id = ""
		return "찬성 %s주로 가결됐어요. 대표가 해임됩니다." % EconomyScript.comma(vote.yes_count())
	return "찬성 %s주로 가결 기준 %s주에 못 미쳐 부결됐어요." % [EconomyScript.comma(vote.yes_count()), EconomyScript.comma(vote.threshold())]


## 내 고용 계약 목록(화면용 사본).
func job_contracts() -> Array:
	var out: Array = []
	for c: Variant in _contracts:
		var job: JobContractScript = c
		out.append(job.to_dict())
	return out


# ---------------------------------------------------------------- 내부 정산

func _fail(msg: String) -> Dictionary:
	return {"ok": false, "msg": msg, "fills": []}


func _short_pos(player_id: String, company_id: String) -> Dictionary:
	var p: Dictionary = _players[player_id]
	var shorts: Dictionary = p["shorts"]
	if not shorts.has(company_id):
		shorts[company_id] = {"qty": 0, "proceeds": 0, "margin": 0}
	return shorts[company_id]


## 체결 한 건의 돈과 주식을 옮긴다.
@warning_ignore("integer_division")
func _apply_fill(comp: CompanyScript, f: Dictionary) -> void:
	var cid: String = comp.id
	var qty: int = int(f["qty"])
	var amount: int = int(f["amount"])
	var tax: int = int(f["tax"])
	var buyer_id: String = str(f["buyer"])
	var seller_id: String = str(f["seller"])
	var buyer: Dictionary = _players[buyer_id]
	var seller: Dictionary = _players[seller_id]

	# 1) 매수자가 돈을 낸다. 신용이면 절반은 대출이다.
	if str(f["buy_mode"]) == "margin":
		var loan_part: int = amount / 2
		buyer["cash"] = int(buyer["cash"]) - (amount - loan_part)
		var buyer_loans: Dictionary = buyer["loans"]
		buyer_loans[cid] = int(buyer_loans.get(cid, 0)) + loan_part
	else:
		buyer["cash"] = int(buyer["cash"]) - amount

	# 2) 주식이 넘어가고 매도자가 세금을 뺀 돈을 받는다.
	var net: int = amount - tax
	if str(f["sell_mode"]) == "short":
		comp.transfer(LENDER_ID, buyer_id, qty)
		var pos: Dictionary = _short_pos(seller_id, cid)
		pos["qty"] = int(pos["qty"]) + qty
		pos["proceeds"] = int(pos["proceeds"]) + net
		pos["margin"] = int(pos["margin"]) + MarginScript.short_required_margin(amount)
		seller["cash"] = int(seller["cash"]) + net
	else:
		comp.transfer(seller_id, buyer_id, qty)
		seller["cash"] = int(seller["cash"]) + net
		var seller_loans: Dictionary = seller["loans"]
		var loan: int = int(seller_loans.get(cid, 0))
		if loan > 0:
			var repay: int = mini(loan, net)
			seller["cash"] = int(seller["cash"]) - repay
			seller_loans[cid] = loan - repay
	_tax_collected += tax

	# 3) 매수자에게 공매도 잔고가 있으면 산 주식으로 먼저 갚는다(환매).
	var buyer_shorts: Dictionary = buyer["shorts"]
	if buyer_shorts.has(cid):
		var bpos: Dictionary = buyer_shorts[cid]
		var owed: int = int(bpos["qty"])
		if owed > 0:
			var cover: int = mini(owed, qty)
			comp.transfer(buyer_id, LENDER_ID, cover)
			var release_proceeds: int = int(bpos["proceeds"]) * cover / owed
			var release_margin: int = int(bpos["margin"]) * cover / owed
			bpos["qty"] = owed - cover
			bpos["proceeds"] = int(bpos["proceeds"]) - release_proceeds
			bpos["margin"] = int(bpos["margin"]) - release_margin
