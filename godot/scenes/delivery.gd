extends "res://ui/page.gd"
## 배달 콜: 떴다 사라지는 콜을 먼저 잡고 직접 달린다

const T = preload("res://ui/trade_kit.gd")
const Ride = preload("res://scenes/ride.gd")

var game: Control
var tab := "call"


func _init() -> void:
	view_name = "delivery"


func build(d: Dictionary) -> void:
	T.head(self, "배달 콜", "별점 %.1f" % float(d["stars"]), "ind_logistics", "life", "생활")
	K.tabs(root, [["call", "콜 받기"], ["bike", "내 탈것"]], tab, func(t):
		tab = t
		redraw())
	if tab == "bike":
		_bikes(d)
		return
	var s := K.scene(root, "bg_street_rain" if float(d["boost"]) > 1.0 else "bg_street_day", "", 300)
	T.stand(s, "ch_player_sort", 0.5, 220, 66)
	var r := T.ribbon(s)
	var b: Dictionary = d["bikes"][int(d["bike"]) - 1]
	K.text(r, b["name"], 31, K.WHITE, "b")
	K.push(r)
	K.text(r, "지금까지 %d번, %s" % [int(d["cnt"]), T.money(d["earned"])], 28, K.SOFT)
	var c := K.card(root, "jb_inset", 8)
	var h := K.row(c)
	K.text(h, "이번 달 배달 %d / %d" % [int(d["runs"]), int(d["max"])], 32, K.WHITE, "b")
	K.push(h)
	K.timer(h, int(d["month_left"]), 28, K.DIM, "%s 뒤 다시 채워져요")
	K.gauge(c, float(d["runs"]) / float(d["max"]), "jb_bar_gold")
	if float(d["boost"]) > 1.0:
		K.text(c, "도시 사건으로 배달료 x%.1f" % float(d["boost"]), 31, K.ORANGE, "b")
	var run: Variant = d.get("run")
	if run is Dictionary:
		var u := K.card(root, "jb_card_gold", 12)
		K.text(u, "하던 배달이 있어요", 38, K.GOLD, "k")
		K.text(u, "%s → %s, %.1fkm" % [run["shop"], run["dest"], float(run["km"])], 32, K.WHITE, "r", true)
		var q := K.row(u)
		K.btn(q, "포기", _drop.bind(run), "dark", true)
		K.btn(q, "이어서 달리기", _ride.bind(d, run), "gold", true)
		return
	K.section(root, "들어온 콜", "먼저 잡는 사람이 임자", K.RED)
	var full := int(d["runs"]) >= int(d["max"])
	var list: Array = d["list"]
	if list.is_empty():
		T.empty(root, "콜을 기다리는 중이에요. 몇 초마다 새로 떠요.")
	for x in list:
		var k := K.card(root, "jb_card_red" if int(x["left"]) <= 6 else "jb_card", 0, Vector4(22, 18, 24, 22))
		var w := K.row(k, 18)
		T.thumb(w, x["art"], 130)
		var v := K.col(w, 2)
		K.cut(v, x["shop"], 35, K.WHITE, "b")
		K.cut(v, "→ " + str(x["dest"]), 29, K.SOFT)
		var e := K.row(v, 14)
		K.text(e, K.won(x["pay"]), 36, K.GOLD, "k")
		K.text(e, "%.1fkm · %d초" % [float(x["km"]), int(x["secs"])], 28, K.DIM)
		var z := K.col(w, 4)
		z.size_flags_horizontal = Control.SIZE_SHRINK_END
		K.timer(z, int(x["left"]), 29, K.RED, "%s").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var bt := K.btn(z, "잡기", _take.bind(int(x["id"])), "gold", false, 38, 104)
		bt.custom_minimum_size.x = 160
		bt.disabled = full
	var top: Array = d["top"]
	if not top.is_empty():
		K.section(root, "배달왕")
		var tc := K.card(root, "jb_inset", 6)
		for x in top:
			K.kv(tc, "%s, %s" % [x["name"], x["bike"]], "%d번 · 별 %.1f" % [int(x["cnt"]), float(x["stars"])], K.WHITE, 30)


func _take(id: int) -> void:
	var r := await act("delivery", {"act": "take", "id": id}, true)
	if r.get("ok", false) and last.get("run") is Dictionary:
		_ride(last, last["run"])


func _drop(run: Dictionary) -> void:
	if await confirm("배달 포기", "별점이 떨어지고 이번 달 배달 횟수도 돌아오지 않아요.", "포기하기"):
		await act("delivery", {"act": "drop", "id": int(run["id"])})


func _ride(d: Dictionary, run: Dictionary) -> void:
	if game != null and is_instance_valid(game):
		return
	game = Ride.new()
	game.info = run
	game.hp = int(d["hp"])
	game.speed = float(d["speed"])
	game.rain = float(d["boost"]) > 1.0 or bool(run["seed"] as int % 4 == 0)
	game.arrived.connect(func(hits: int, route: String):
		var r := await act("delivery", {"act": "done", "id": int(run["id"]), "hits": hits, "route": route}, true)
		if is_instance_valid(game):
			game.result(r))
	T.cover(self, game)


func _bikes(d: Dictionary) -> void:
	K.text(root, "좋은 탈것일수록 길이 짧아지고, 배달료가 오르고, 더 많이 부딪혀도 버텨요.", 30, K.SOFT, "r", true)
	var cur := int(d["bike"])
	for b in d["bikes"]:
		var n := int(b["n"])
		var c := K.card(root, "jb_card_gold" if n == cur else ("jb_inset" if n < cur else "jb_card"), 10)
		var h := K.row(c)
		K.cut(h, "%d단계 %s" % [n, b["name"]], 38, K.GOLD if n == cur else K.WHITE, "b")
		if n == cur:
			K.badge(h, "타는 중")
		elif n < cur:
			K.text(h, "지나온 단계", 28, K.DIM)
		var gr := K.grid(c, 3, 10)
		K.tile(gr, "배달료", "x%.2f" % float(b["mul"]), K.GREEN)
		K.tile(gr, "속도", "x%.2f" % float(b["speed"]))
		K.tile(gr, "버티는 횟수", "%d번" % int(b["hp"]))
		if n == cur + 1:
			K.btn(c, "%s에 사기" % K.short(b["cost"]), _buy.bind(b), "gold", true)


func _buy(b: Dictionary) -> void:
	if await confirm(b["name"], "%s을 내고 바꿔 타요. 한 달 20번을 다 뛰면 배달료가 그만큼 더 들어와요." % K.short(b["cost"]), "사기"):
		await act("delivery", {"act": "bike"})
