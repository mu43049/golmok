class_name Company
extends RefCounted
## 회사의 주식 장부: 총 주식 수, 주주별 보유, 신주 발행 한도, 지분율.

const EconomyScript = preload("res://core/economy.gd")

var id: String = ""
var display_name: String = ""
var ceo_id: String = ""
var total_shares: int = 0
var last_price: int = 0
var holders: Dictionary = {}  # 주주 id -> 보유 주식 수(int)

## 표결이 진행 중이면 true. 신주 발행이 막힌다.
var issuance_frozen: bool = false
var _quarter_base_shares: int = 0
var _issued_this_quarter: int = 0


func setup(p_id: String, p_name: String, p_ceo_id: String, p_holders: Dictionary, p_last_price: int) -> void:
	id = p_id
	display_name = p_name
	ceo_id = p_ceo_id
	holders = {}
	total_shares = 0
	for key: Variant in p_holders.keys():
		var qty: int = int(p_holders[key])
		if qty > 0:
			holders[str(key)] = qty
			total_shares += qty
	last_price = p_last_price
	issuance_frozen = false
	new_quarter()


## 분기가 바뀌면 호출한다. 발행 한도의 기준이 지금 주식 수로 다시 잡힌다.
func new_quarter() -> void:
	_quarter_base_shares = total_shares
	_issued_this_quarter = 0


func holding(holder_id: String) -> int:
	return int(holders.get(holder_id, 0))


## 지분율(%).
func share_pct(holder_id: String) -> float:
	if total_shares <= 0:
		return 0.0
	return float(holding(holder_id)) * 100.0 / float(total_shares)


## 시가총액.
func market_cap() -> int:
	return total_shares * last_price


## 이번 분기에 더 발행할 수 있는 주식 수 (기존 주식의 20%까지).
@warning_ignore("integer_division")
func issue_room() -> int:
	var limit: int = _quarter_base_shares * EconomyScript.NEW_SHARE_LIMIT_PCT / 100
	return maxi(limit - _issued_this_quarter, 0)


## 주식을 옮긴다. 보유가 모자라면 아무것도 하지 않고 false.
func transfer(from_id: String, to_id: String, qty: int) -> bool:
	if qty <= 0 or from_id == to_id:
		return qty > 0 and from_id == to_id
	var have: int = holding(from_id)
	if have < qty:
		return false
	if have == qty:
		holders.erase(from_id)
	else:
		holders[from_id] = have - qty
	holders[to_id] = holding(to_id) + qty
	return true


## 신주를 발행해 to_id에게 준다. 표결 중이거나 분기 한도를 넘으면 실패.
func issue_new(to_id: String, qty: int) -> Dictionary:
	if qty <= 0:
		return {"ok": false, "msg": "발행 수량은 1주 이상이어야 해요."}
	if issuance_frozen:
		return {"ok": false, "msg": "표결이 진행 중이라 신주를 발행할 수 없어요."}
	if qty > issue_room():
		return {
			"ok": false,
			"msg": "이번 분기 발행 한도를 넘어요. 남은 한도 %s주." % EconomyScript.comma(issue_room()),
		}
	holders[to_id] = holding(to_id) + qty
	total_shares += qty
	_issued_this_quarter += qty
	return {"ok": true, "msg": "신주 %s주를 발행했어요." % EconomyScript.comma(qty)}


## 화면용 사본.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": display_name,
		"total_shares": total_shares,
		"holders": holders.duplicate(),
		"last_price": last_price,
		"ceo": ceo_id,
		"market_cap": market_cap(),
	}
