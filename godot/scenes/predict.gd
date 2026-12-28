extends "res://ui/page.gd"
## 경기 예측: 가짜 리그. 건 돈을 모아 맞힌 사람끼리 나눈다. 경기는 90초 문자 중계

const T = preload("res://ui/trade_kit.gd")

var amt := 50000
var goals := {}


func _init() -> void:
	view_name = "predict"


func build(d: Dictionary) -> void:
	T.head(self, "경기 예측", "쓸 돈 " + K.short(d["free"]), "ji_ps_sense", "home", "홈")
	for x in d["live"]:
		_live(x)
	var c := K.card(root, "jb_inset", 10)
	var h := K.row(c)
	K.text(h, "한 번에 걸 돈", 32, K.SOFT, "b")
	K.push(h)
	K.text(h, K.won(amt), 38, K.GOLD, "k")
	var r := K.row(c, 10)
	for n in [10000, 50000, 100000, 300000]:
		K.btn(r, "%d만" % (n / 10000), func():
			amt = n
			redraw(), "gold" if amt == n else "dark", true, 31, 92)
	K.btn(r, "직접", func():
		var n := await T.ask_num(self, "걸 돈", "금액(원)", amt, "정하기", "한 경기에 모두 합쳐 50만원까지예요.")
		if n > 0:
			amt = clampi(n, 1000, 500000)
			redraw(), "dark", true, 31, 92)
	K.section(root, "곧 시작하는 경기", "배당은 계속 바뀌어요")
	if (d["next"] as Array).is_empty():
		T.empty(root, "다음 경기를 준비하고 있어요.")
	for x in d["next"]:
		_next(x)
	var past: Array = d["past"]
	if not past.is_empty():
		K.section(root, "끝난 경기")
		var p := K.card(root, "jb_inset", 8)
		for x in past:
			var q := K.row(p)
			K.cut(q, "%s %d : %d %s" % [x["h"]["name"], int(x["sh"]), int(x["sa"]), x["a"]["name"]], 30, K.SOFT)
			if x["won"] != null:
				var put := 0.0
				for k in x["mine"]:
					put += float(x["mine"][k])
				var net := float(x["won"]) - put
				K.text(q, "%s%s" % ["+" if net > 0 else "", K.won(net)], 30, K.tone(net), "b")
	K.section(root, "리그 순위")
	var t := K.card(root, "jb_card", 8)
	for i in (d["table"] as Array).size():
		var x: Dictionary = d["table"][i]
		var q := K.row(t, 14)
		K.text(q, str(i + 1), 30, K.GOLD if i < 3 else K.DIM, "k").custom_minimum_size.x = 40
		K.icon(q, x["art"], 56)
		K.cut(q, x["name"], 30, K.WHITE, "b")
		K.text(q, "%d승 %d무 %d패" % [int(x["w"]), int(x["d"]), int(x["l"])], 27, K.DIM)
		K.text(q, "%d점" % int(x["pt"]), 30, K.WHITE, "b")


func _team(parent: Node, x: Dictionary, size: float) -> void:
	var v := K.col(parent, 2)
	v.size_flags_stretch_ratio = 1.4
	K.icon(v, x["art"], size).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	K.text(v, x["name"], 31, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(v, "전력 %d · %s" % [int(x["power"]), x["rec"]], 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)


func _live(x: Dictionary) -> void:
	var id := int(x["id"])
	var c := K.card(root, "jb_card_red", 12, Vector4(28, 22, 28, 28))
	var h := K.row(c)
	K.icon(h, "ji_live", 44)
	K.text(h, "실시간 중계", 32, K.RED, "k")
	K.push(h)
	K.text(h, "%d분" % int(x["min"]), 40, K.GOLD, "k")
	K.gauge(c, float(x["min"]) / 90.0, "jb_bar_green", 22)
	var s := K.row(c, 8)
	_team(s, x["h"], 120)
	var m := K.col(s, 0)
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var now := "%d : %d" % [int(x["sh"]), int(x["sa"])]
	var l := K.text(m, now, 90, K.WHITE, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	if goals.has(id) and goals[id] != now:  # 골이 들어가면 점수가 번쩍인다
		l.modulate = Color(3, 2.4, 0.6)
		l.create_tween().tween_property(l, "modulate", Color.WHITE, 1.2)
	goals[id] = now
	_team(s, x["a"], 120)
	_mine(c, x)
	var lg := K.card(c, "jb_inset", 8)
	if (x["log"] as Array).is_empty():
		K.text(lg, "심판이 호루라기를 불었어요!", 30, K.SOFT)
	for i in (x["log"] as Array).size():
		var e: Dictionary = x["log"][i]
		var goal: bool = e["k"] != "n"
		var q := K.row(lg)
		K.text(q, "%d분" % int(e["m"]), 28, K.GOLD, "b").custom_minimum_size.x = 80
		K.text(q, "%s, %s" % [e["who"], e["t"]], 30, K.GOLD if goal else (K.WHITE if i == 0 else K.DIM), "b" if goal else "r", true)


func _mine(c: Node, x: Dictionary) -> void:
	var m: Dictionary = x["mine"]
	for k in m:
		K.kv(c, "내가 건 돈: %s" % ("무승부" if k == "d" else str(x[k]["name"]) + " 승"), "%s, 맞히면 %s" % [T.money(m[k]), T.money(float(m[k]) * float(x["odds"][k]))], K.GREEN, 29)


func _next(x: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold" if int(x["left"]) < 60 else "jb_card", 12, Vector4(24, 20, 24, 26))
	K.timer(c, int(x["left"]), 38, K.RED if int(x["left"]) < 60 else K.ORANGE, "시작까지 %s").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := K.row(c, 8)
	_team(s, x["h"], 100)
	var v := K.text(s, "대", 40, K.DIM, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	v.custom_minimum_size.x = 90
	_team(s, x["a"], 100)
	var p: Dictionary = x["pool"]
	var tot := float(p["h"]) + float(p["d"]) + float(p["a"])
	var r := K.row(c, 10)
	for k in ["h", "d", "a"]:
		var b := K.card_btn(r, _bet.bind(x, k), "jb_card_blue", 0, Vector4(10, 14, 10, 18))
		K.text(b, "무승부" if k == "d" else ("왼쪽 승" if k == "h" else "오른쪽 승"), 28, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.text(b, "%.2f배" % float(x["odds"][k]), 42, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.gauge(b, float(p[k]) / tot, "jb_bar_gold", 16)
		K.text(b, "%d%%" % int(round(float(p[k]) / tot * 100.0)), 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, "모인 돈 %s" % K.short(tot), 28, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	_mine(c, x)
	for b in x["bets"]:
		if str(b["who"]) != str(g.me().get("name", "")):
			K.text(c, "%s 님이 %s에 %s" % [b["who"], "무승부" if b["side"] == "d" else str(x[b["side"]]["name"]), T.money(b["amt"])], 28, K.BLUE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)


func _bet(x: Dictionary, k: String) -> void:
	await act("predict", {"id": int(x["id"]), "side": k, "amt": amt})
