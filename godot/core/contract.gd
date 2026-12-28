class_name JobContract
extends RefCounted
## 고용 계약 하나: 판당 현금, 판당 주식, 급여 예치금.
## 임금은 판이 끝나는 즉시 예치금에서 나간다. 예치금이 모자라면 공고가 멈춰 미지급이 생기지 않는다.
## 이 클래스는 돈과 주식을 직접 옮기지 않는다. 지급할 금액만 돌려준다.

const EconomyScript = preload("res://core/economy.gd")

var employer_id: String = ""
var worker_id: String = ""
var company_id: String = ""
var cash_per_run: int = 0
var shares_per_run: int = 0
var escrow: int = 0
var active: bool = false
var runs_done: int = 0


func setup(p_employer_id: String, p_worker_id: String, p_company_id: String, p_cash_per_run: int, p_shares_per_run: int) -> void:
	employer_id = p_employer_id
	worker_id = p_worker_id
	company_id = p_company_id
	cash_per_run = maxi(p_cash_per_run, 0)
	shares_per_run = maxi(p_shares_per_run, 0)
	escrow = 0
	active = false
	runs_done = 0


## 공고를 올리거나 유지하는 데 필요한 예치금: 12판분.
func required_escrow() -> int:
	return cash_per_run * EconomyScript.ESCROW_RUNS


## 예치금을 넣는다. 넣은 뒤 잔액을 돌려준다.
func deposit(amount: int) -> int:
	if amount > 0:
		escrow += amount
	return escrow


## 공고를 올린다. 예치금이 12판분 이상이어야 한다.
func post() -> Dictionary:
	if escrow < required_escrow():
		active = false
		return {
			"ok": false,
			"msg": "급여 예치금이 모자라요. 12판분 %s이 필요해요." % EconomyScript.won(required_escrow()),
		}
	active = true
	return {"ok": true, "msg": "채용 공고를 올렸어요."}


## 한 판을 정산한다. 성공하면 {ok, cash, shares, msg}. 예치금이 한 판분보다 적으면 공고를 멈춘다.
func settle_run() -> Dictionary:
	if not active:
		return {"ok": false, "cash": 0, "shares": 0, "msg": "공고가 멈춰 있어 일할 수 없어요."}
	if escrow < cash_per_run:
		active = false
		return {"ok": false, "cash": 0, "shares": 0, "msg": "급여 예치금이 떨어져 공고가 멈췄어요."}
	escrow -= cash_per_run
	runs_done += 1
	if escrow < cash_per_run:
		active = false
	return {
		"ok": true,
		"cash": cash_per_run,
		"shares": shares_per_run,
		"msg": "%s과 주식 %d주를 받았어요." % [EconomyScript.won(cash_per_run), shares_per_run],
	}


func to_dict() -> Dictionary:
	return {
		"employer": employer_id,
		"worker": worker_id,
		"company_id": company_id,
		"cash_per_run": cash_per_run,
		"shares_per_run": shares_per_run,
		"escrow": escrow,
		"active": active,
		"runs_done": runs_done,
	}
