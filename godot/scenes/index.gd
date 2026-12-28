extends "res://ui/page.gd"
## 지수 상품: 시장이나 업종 전체에 거는 상품. 인버스와 2배

const T = preload("res://ui/trade_kit.gd")

var sec := "all"
var lev := 1
var qty := 10.0


func _init() -> void:
	view_name = "index"


func build(d: Dictionary) -> void:
	T.head(self, "지수 상품", "쓸 돈 " + K.short(d["free"]), "ind_finance", "invest", "투자")
	var s: Dictionary = {}
	for x in d["list"]:
		if x["id"] == sec:
			s = x
	_board(d, s)
	var mine: Array = d["mine"]
	if not mine.is_empty():
		K.section(root, "내 지수 상품", "%d개" % mine.size())
	for m in mine:
		var c := K.card(root, "jb_card", 10)
		var h := K.row(c)
		var v := K.col(h, 0)
		K.text(v, m["name"], 36, K.WHITE, "b")
		K.text(v, "%s주 · 산 값 %s" % [K.comma(m["qty"]), T.money(m["cost"])], 28, K.DIM)
		var g2 := float(m["val"]) - float(m["cost"])
		var w := K.col(h, 0)
		w.size_flags_horizontal = Control.SIZE_SHRINK_END
		K.text(w, T.money(m["val"]), 36, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(w, "%s%s (%s)" % ["+" if g2 > 0 else "", T.money(g2), K.pct(m["val"], m["cost"])], 28, K.tone(g2), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		var b := K.row(c, 10)
		var wait := int(m["wait"]) > 0
		K.btn(b, "절반 팔기", _sell.bind(m, maxi(1, int(m["qty"]) / 2)), "dark", true, 32, 96).disabled = wait
		K.btn(b, "%d초 뒤에 팔 수 있어요" % int(m["wait"]) if wait else "다 팔기", _sell.bind(m, int(m["qty"])), "blue", true, 32, 96).disabled = wait
	K.section(root, "업종별 지수", "오늘 기준가 대비")
	var gr := K.grid(root, 3, 10)
	for x in d["list"]:
		var on: bool = x["id"] == sec
		var c := K.card_btn(gr, func():
			sec = x["id"]
			scroll.scroll_vertical = 0
			redraw(), "jb_card_gold" if on else "jb_card", 2, Vector4(18, 14, 18, 18))
		K.cut(c, x["name"], 30, K.WHITE, "b")
		K.text(c, "%+.2f%%" % float(x["pct"]), 36, K.tone(float(x["pct"])), "k")
		T.spark(c, x["hist"], 260, 54)
	K.text(root, "값은 묶음 안 종목들의 실제 시세로 초마다 계산해요. 2배와 인버스는 하루(게임 한 달) 수익률의 배수라서, 오래 들고 있으면 지수와 벌어질 수 있어요. 사고팔 때 0.15%씩 수수료가 있어요.", 28, K.DIM, "r", true)


func _board(d: Dictionary, s: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold", 14, Vector4(30, 24, 30, 30))
	var h := K.row(c)
	K.text(h, s["name"], 42, K.WHITE, "k")
	K.push(h)
	K.text(h, "%+.2f%%" % float(s["pct"]), 48, K.tone(float(s["pct"])), "k")
	T.spark(c, s["hist"], 930, 190)
	var gr := K.grid(c, 4, 10)
	var it: Dictionary = {}
	for x in s["items"]:
		var on := int(x["lev"]) == lev
		if on:
			it = x
		var k := K.card_btn(gr, func():
			lev = int(x["lev"])
			redraw(), "jb_card_blue" if on else "jb_inset", 0, Vector4(10, 14, 10, 18))
		K.text(k, {1: "그대로", 2: "2배", -1: "인버스", -2: "인버스 2배"}[int(x["lev"])], 28, K.WHITE if on else K.DIM, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.text(k, K.comma(x["px"]), 32, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.text(k, "%+.2f%%" % float(x["pct"]), 27, K.tone(float(x["pct"])), "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, {1: "오르면 오른 만큼 벌어요.", 2: "오르면 두 배로 벌고, 내리면 두 배로 잃어요.", -1: "내리면 벌어요.", -2: "내리면 두 배로 벌고, 오르면 두 배로 잃어요."}[lev], 30, K.SOFT, "r", true)
	var px := float(it["px"])
	var most := maxf(1.0, floorf(float(d["free"]) / (px * 1.0016)))
	qty = clampf(qty, 1.0, most)
	var r := K.row(c, 10)
	for p in [[0.1, "10%"], [0.25, "25%"], [0.5, "50%"], [1.0, "최대"]]:
		K.btn(r, p[1], func():
			qty = maxf(1.0, floorf(most * p[0]))
			redraw(), "dark", true, 30, 92)
	K.btn(r, "직접", func():
		var n := await T.ask_num(self, "몇 주를 살까요?", "수량(주)", int(qty), "정하기")
		if n > 0:
			qty = float(n)
			redraw(), "dark", true, 30, 92)
	K.btn(c, "%s주 사기 · %s" % [K.comma(qty), T.money(qty * px)], func(): act("index", {"act": "buy", "id": it["id"], "qty": int(qty)}), "red", true, 40, 124).disabled = float(d["free"]) < px * 1.002


func _sell(m: Dictionary, n: int) -> void:
	await act("index", {"act": "sell", "id": m["id"], "qty": n})
