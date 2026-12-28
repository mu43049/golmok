class_name OrderBook
extends RefCounted
## 한 종목의 지정가 호가창. 가격-시간 우선으로 체결하고 일부 체결을 지원한다.
## 돈과 주식을 직접 옮기지 않는다. 체결 내역(fills)만 돌려주고, 정산은 호출한 쪽(Game)이 한다.
##
## 주문: {id, owner, side("buy"/"sell"), price, qty(남은 수량), mode("cash"/"margin"/"short"), seq}
## 체결: {price, qty, amount, tax, buyer, seller, buy_mode, sell_mode, taker_side}
## 체결가는 먼저 호가창에 있던 주문의 가격이다. 거래세는 매도자가 낸다.

const EconomyScript = preload("res://core/economy.gd")

var last_price: int = 0
var _bids: Array[Dictionary] = []  # 높은 가격 먼저, 같은 가격은 먼저 낸 주문 먼저
var _asks: Array[Dictionary] = []  # 낮은 가격 먼저, 같은 가격은 먼저 낸 주문 먼저
var _seq: int = 0


## 주문을 넣는다. 즉시 체결된 내역을 돌려주고 남은 수량은 호가창에 남긴다.
func place(owner_id: String, side: String, price: int, qty: int, mode: String = "cash") -> Array[Dictionary]:
	var fills: Array[Dictionary] = []
	if qty <= 0 or price <= 0:
		return fills
	if side != "buy" and side != "sell":
		return fills
	var is_buy: bool = side == "buy"
	var opposite: Array[Dictionary] = _asks if is_buy else _bids
	var remaining: int = qty
	while remaining > 0 and not opposite.is_empty():
		var best: Dictionary = opposite[0]
		var best_price: int = int(best["price"])
		var crosses: bool = (best_price <= price) if is_buy else (best_price >= price)
		if not crosses:
			break
		var take: int = mini(remaining, int(best["qty"]))
		var amount: int = best_price * take
		var fill: Dictionary = {
			"price": best_price,
			"qty": take,
			"amount": amount,
			"tax": EconomyScript.trade_tax(amount),
			"buyer": owner_id if is_buy else str(best["owner"]),
			"seller": str(best["owner"]) if is_buy else owner_id,
			"buy_mode": mode if is_buy else str(best["mode"]),
			"sell_mode": str(best["mode"]) if is_buy else mode,
			"taker_side": side,
		}
		fills.append(fill)
		best["qty"] = int(best["qty"]) - take
		remaining -= take
		last_price = best_price
		if int(best["qty"]) <= 0:
			opposite.remove_at(0)
	if remaining > 0:
		_rest(owner_id, side, price, remaining, mode)
	return fills


func _rest(owner_id: String, side: String, price: int, qty: int, mode: String) -> void:
	_seq += 1
	var order: Dictionary = {
		"id": _seq,
		"owner": owner_id,
		"side": side,
		"price": price,
		"qty": qty,
		"mode": mode,
		"seq": _seq,
	}
	if side == "buy":
		var i: int = 0
		while i < _bids.size() and int(_bids[i]["price"]) >= price:
			i += 1
		_bids.insert(i, order)
	else:
		var j: int = 0
		while j < _asks.size() and int(_asks[j]["price"]) <= price:
			j += 1
		_asks.insert(j, order)


## 최우선 매도 호가. 없으면 0.
func best_ask() -> int:
	return 0 if _asks.is_empty() else int(_asks[0]["price"])


## 최우선 매수 호가. 없으면 0.
func best_bid() -> int:
	return 0 if _bids.is_empty() else int(_bids[0]["price"])


## 화면용 호가 요약. asks는 낮은 가격부터, bids는 높은 가격부터. 같은 가격은 합친다.
func depth() -> Dictionary:
	return {
		"asks": _aggregate(_asks),
		"bids": _aggregate(_bids),
		"last": last_price,
	}


func _aggregate(orders: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in orders:
		var p: int = int(o["price"])
		if not out.is_empty() and int(out[out.size() - 1]["price"]) == p:
			var level: Dictionary = out[out.size() - 1]
			level["qty"] = int(level["qty"]) + int(o["qty"])
		else:
			out.append({"price": p, "qty": int(o["qty"])})
	return out


## 한 사람의 미체결 주문 사본.
func orders_of(owner_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Dictionary in _bids:
		if str(o["owner"]) == owner_id:
			out.append(o.duplicate())
	for o2: Dictionary in _asks:
		if str(o2["owner"]) == owner_id:
			out.append(o2.duplicate())
	return out


## 특정 방향·방식의 미체결 수량 합계. 예: resting_qty("sell", "short")
func resting_qty(side: String, mode: String) -> int:
	var total: int = 0
	var orders: Array[Dictionary] = _bids if side == "buy" else _asks
	for o: Dictionary in orders:
		if str(o["mode"]) == mode:
			total += int(o["qty"])
	return total


## 새 주문이 같은 사람의 반대편 주문과 체결될 수 있는가(자전거래 방지용).
func has_crossing_own(owner_id: String, side: String, price: int) -> bool:
	if side == "buy":
		for o: Dictionary in _asks:
			if int(o["price"]) > price:
				break
			if str(o["owner"]) == owner_id:
				return true
	else:
		for o2: Dictionary in _bids:
			if int(o2["price"]) < price:
				break
			if str(o2["owner"]) == owner_id:
				return true
	return false


## 한 사람의 미체결 주문을 모두 취소한다. 취소한 주문 사본을 돌려준다.
func cancel_owner(owner_id: String) -> Array[Dictionary]:
	var removed: Array[Dictionary] = []
	for i: int in range(_bids.size() - 1, -1, -1):
		if str(_bids[i]["owner"]) == owner_id:
			removed.append(_bids[i])
			_bids.remove_at(i)
	for j: int in range(_asks.size() - 1, -1, -1):
		if str(_asks[j]["owner"]) == owner_id:
			removed.append(_asks[j])
			_asks.remove_at(j)
	return removed
