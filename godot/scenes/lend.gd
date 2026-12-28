extends "res://ui/page.gd"
## 주식 대여: 가진 주식을 빌려주고 이자를 받는다. 빌려준 동안은 팔 수 없다

const T = preload("res://ui/trade_kit.gd")


func _init() -> void:
	view_name = "lend"


func build(d: Dictionary) -> void:
	T.head(self, "주식 대여", "", "ji_cash", "invest", "투자")
	var mine: Array = d["mine"]
	var got := 0.0
	var ps := 0.0
	for x in mine:
		got += float(x["got"])
		ps += float(x["ps"])
	var c := K.card(root, "jb_card_gold", 10)
	var h := K.row(c)
	var v := K.col(h, 0)
	K.text(v, "쌓인 이자", 28, K.DIM)
	K.ticker(v, got, ps, 58, K.GOLD)
	K.text(v, "초당 +%.1f원" % ps, 30, K.GREEN, "b")
	K.btn(h, "이자 받기", func(): act("lend", {"act": "all"}), "gold", false, 36, 116).disabled = got < 1.0
	if not mine.is_empty():
		K.section(root, "빌려준 주식", "%d / 10" % mine.size())
	for x in mine:
		var k := K.card(root, "jb_card_red" if x["hot"] else "jb_card", 10)
		var r := K.row(k)
		var a := K.col(r, 0)
		K.text(a, x["name"], 36, K.WHITE, "b")
		K.text(a, "%s주 · %s" % [K.comma(x["qty"]), K.short(x["val"])], 28, K.DIM)
		var b := K.col(r, 0)
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		K.text(b, "월 %.2f%%" % float(x["rate"]), 34, K.RED if x["hot"] else K.GREEN, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(b, "지금까지 %s" % T.money(x["total"]), 28, K.SOFT, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
		if x["hot"]:
			K.text(k, "빌리려는 사람이 몰렸어요. 이자가 세 배예요!", 30, K.ORANGE, "b")
		if x["back"] != null:
			K.timer(k, int(x["back"]), 34, K.ORANGE, "돌아오는 중 %s")
		else:
			K.btn(k, "돌려받기 (3분 걸려요)", func(): act("lend", {"act": "back", "id": int(x["id"])}), "dark", true, 33, 100)
	K.section(root, "빌려줄 수 있는 내 주식")
	var sh: Array = d["shares"]
	if sh.is_empty():
		T.empty(root, "가진 주식이 없어요. 신용으로 산 주식은 빌려줄 수 없어요.")
	for x in sh:
		var k := K.card(root, "jb_card", 0, Vector4(26, 16, 24, 20))
		var r := K.row(k)
		var a := K.col(r, 0)
		K.text(a, x["name"], 34, K.WHITE, "b")
		var val := float(x["qty"]) * float(x["last"])
		K.text(a, "%s주 · %s" % [K.comma(x["qty"]), K.short(val)], 28, K.DIM)
		K.text(a, "월 %.2f%% · 초당 %.1f원" % [float(x["rate"]), val * float(x["rate"]) / 100.0 / 14400.0], 29, K.GREEN, "b")
		K.btn(r, "빌려주기", _lend.bind(x), "gold", false, 34, 104).disabled = val < 100000.0
	K.section(root, "지금 이자가 높은 종목")
	K.timer(root, int(d["turn"]), 29, K.DIM, "%s 뒤에 바뀌어요")
	var gr := K.grid(root, 3, 10)
	for x in d["hot"]:
		var k := K.card_btn(gr, go.bind("stock:" + str(x["cid"])), "jb_card", 0, Vector4(18, 12, 18, 16))
		K.cut(k, x["name"], 29, K.SOFT)
		K.text(k, "월 %.2f%%" % float(x["rate"]), 34, K.RED, "b")
	K.text(root, "빌려준 주식의 배당과 의결권은 그대로 내 것이에요. 다만 돌려받기 전에는 팔 수 없어서, 값이 떨어져도 3분은 기다려야 해요.", 28, K.DIM, "r", true)


func _lend(x: Dictionary) -> void:
	var n := await T.ask_num(self, "%s 빌려주기" % x["name"], "수량(주)", int(x["qty"]), "빌려주기", "빌려준 동안은 팔 수 없고, 돌려받는 데 3분 걸려요.")
	if n > 0:
		await act("lend", {"act": "lend", "cid": x["cid"], "qty": n})
