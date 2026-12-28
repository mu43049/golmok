extends "res://ui/page.gd"
## 도시 사건: 예고 → 진행 → 끝. 업종 수요와 동네, 배달료가 흔들린다

const T = preload("res://ui/trade_kit.gd")
const PIC := {"rain": "bg_street_rain", "snow": "bg_street_rain", "dark": "bg_street_night", "fest": "bg_market_used", "strike": "bg_subway_exit", "expo": "bg_stock_street", "heat": "bg_street_day", "sale": "bg_logistics"}


func _init() -> void:
	view_name = "city"


func build(d: Dictionary) -> void:
	T.head(self, "도시 사건", "", "ji_alert", "home", "홈")
	var n: Variant = d.get("now")
	if n is Dictionary:
		_now(d, n)
	else:
		var s := K.scene(root, "bg_street_day", "", 420)
		T.stand(s, "ch_citizen_a", 0.3, 220, 70)
		T.stand(s, "ch_citizen_b", 0.62, 220, 70)
		var r := T.ribbon(s)
		K.text(r, "오늘 도시는 조용해요", 32, K.WHITE, "b")
		T.empty(root, "몇 시간마다 폭염, 장마, 파업, 축제 같은 일이 벌어져요. 시작하기 10분 전에 예고가 떠요.")
	K.section(root, "지금 잘되는 업종")
	var gr := K.grid(root, 3, 10)
	for x in d["inds"]:
		var c := K.card_btn(gr, go.bind("news:ind"), "jb_card", 2, Vector4(16, 14, 16, 18))
		K.icon(c, "ind_" + str(x["id"]), 72).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.cut(c, x["name"], 28, K.SOFT, "b", HORIZONTAL_ALIGNMENT_CENTER)
		K.text(c, "x%.2f" % float(x["demand"]), 34, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	var past: Array = d["past"]
	if not past.is_empty():
		K.section(root, "지나간 일")
		var c := K.card(root, "jb_inset", 10)
		for x in past:
			var r := K.row(c, 14)
			K.icon(r, x["art"], 52)
			K.cut(r, x["name"], 31, K.SOFT)
			K.text(r, K.ago(int(x["ago"])), 28, K.DIM)


func _now(d: Dictionary, n: Dictionary) -> void:
	var live: bool = n["state"] == "live"
	var c := K.card(root, "jb_card_red" if live else "jb_card_gold", 14, Vector4(24, 22, 24, 28))
	var h := K.row(c, 14)
	K.badge(h, "진행 중" if live else "예고", 30)
	K.text(h, n["name"], 48, K.WHITE, "k")
	K.push(h)
	K.timer(h, int(n["left"]), 44, K.GOLD, "%s" if live else "%s 뒤")
	var s := K.scene(c, PIC.get(n["kind"], "bg_street_day"), "", 420)
	if not live:
		s.modulate = Color(0.75, 0.75, 0.8)
	if n["kind"] == "dark" and live:
		(s.get_child(0) as Control).modulate = Color(0.25, 0.27, 0.4)
	var a := T.stand(s, n["art"], 0.8, 210, 180)
	a.pivot_offset = Vector2(105, 105)
	for i in (5 if n["kind"] == "fest" else 2):
		T.stand(s, ["ch_citizen_a", "ch_citizen_b", "ch_seoa_happy", "ch_doyun_happy", "ch_cat"][i], 0.14 + i * 0.15, 190 if i < 4 else 110, 20)
	K.text(c, n["body"], 33, K.WHITE, "r", true)
	if live:
		K.gauge(c, float(n["left"]) / float(n["span"]), "jb_bar_red", 22)
	var t := K.grid(c, 2, 10)
	K.tile(t, "배달료", "x%.2f" % float(n["deliver"]), K.tone(float(n["deliver"]) - 1.0), 40)
	K.tile(t, "거리의 사람", "x%.2f" % float(n["foot"]), K.tone(float(n["foot"]) - 1.0), 40)
	var mine: Variant = n["mine"]
	var f: Variant = d.get("firm")
	if f is Dictionary:
		var k := K.card(c, "jb_inset", 10)
		if mine == null:
			K.text(k, "우리 업종(%s)에는 영향이 없어요." % f["ind_name"], 31, K.SOFT, "r", true)
		else:
			var m := float(mine)
			var p := 1.0 - (1.0 - m) * 0.4 if m < 1.0 else 1.0 + (m - 1.0) * 1.5
			K.text(k, "%s 매출 x%.2f%s" % [f["name"], p if n["prep"] else m, " (대비함)" if n["prep"] else ""], 36, K.tone(m - 1.0), "k")
			if not n["prep"] and not live:
				K.text(k, "미리 대비하면 x%.2f가 돼요." % p, 30, K.SOFT)
				K.btn(k, "20만원으로 대비하기", func(): act("city", {}), "gold", true, 36, 108)
	if float(n["deliver"]) > 1.1:
		K.btn(c, "배달하러 가기", go.bind("delivery"), "blue", true, 36, 108)
	K.section(root, "업종 매출 변화")
	var g2 := K.card(root, "jb_card", 12)
	for x in n["inds"]:
		var m := float(x["m"])
		var r := K.row(g2, 14)
		K.icon(r, "ind_" + str(x["id"]), 60)
		K.text(r, x["name"], 31, K.WHITE, "b").custom_minimum_size.x = 260
		K.gauge(r, m / 1.4, "jb_bar_red" if m > 1.0 else "jb_bar_blue", 28)
		K.text(r, "x%.2f" % m, 34, K.tone(m - 1.0), "k", false, HORIZONTAL_ALIGNMENT_RIGHT).custom_minimum_size.x = 120
	for x in (n["areas"] if n["areas"] is Array else []):
		K.kv(g2, "%s 땅값" % x["name"], "%+.0f%%" % ((float(x["m"]) - 1.0) * 100.0), K.tone(float(x["m"]) - 1.0))
