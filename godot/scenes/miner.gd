extends "res://ui/page.gd"
## 채굴기: 초마다 코인을 캔다. 열이 오르면 직접 두드려 식혀야 한다

const T = preload("res://ui/trade_kit.gd")
const ART := {1: "ji_st_dev", 2: "ji_equip", 3: "ind_it", 4: "ind_energy", 5: "ind_finance"}

var shop := false
var coin := ""
var taps := {}      # 기계 번호 -> 아직 서버에 안 보낸 식히기 횟수
var heat_l := {}    # 기계 번호 -> [글자, 게이지 자리, 지금 열]
var send := 0.0


func _init() -> void:
	view_name = "miner"


func build(d: Dictionary) -> void:
	heat_l.clear()
	T.head(self, "채굴기", "쓸 돈 " + K.short(d["free"]), "ind_it", "invest", "투자")
	var rigs: Array = d["rigs"]
	var net := 0.0
	for r in rigs:
		net += float(r["rate"]) - (float(r["watt"]) if r["live"] and not r["broke"] else 0.0)
	var c := K.card(root, "jb_card", 10)
	var h := K.row(c)
	var v := K.col(h, 0)
	K.text(v, "전기료를 뺀 초당 수입", 28, K.DIM)
	K.text(v, "초당 %s%s" % ["+" if net > 0 else "", K.won(net)], 54, K.GOLD if net >= 0 else K.BLUE, "k")
	K.text(h, "기계 %d / 4" % rigs.size(), 32, K.SOFT, "b")
	if rigs.is_empty():
		T.empty(root, "기계를 들여놓으면 보고 있지 않아도 코인을 캐요. 대신 열이 올라서 가끔 식혀 줘야 해요.")
	for r in rigs:
		_rig(d, r)
	if rigs.size() < 4:
		K.btn(root, "닫기" if shop else "기계 들여놓기", func():
			shop = not shop
			redraw(), "dark" if shop else "gold", true)
	if shop or rigs.is_empty():
		_shop(d)
	K.section(root, "지금 캐기 좋은 코인", "제값보다 비쌀수록 이득")
	var gr := K.grid(root, 3, 10)
	for x in (d["coins"] as Array).slice(0, 6):
		var k := K.card_btn(gr, go.bind("stock:" + str(x["id"])), "jb_card", 0, Vector4(20, 12, 20, 16))
		K.cut(k, x["name"], 28, K.DIM)
		K.text(k, "효율 %d%%" % int(x["eff"]), 34, K.tone(float(x["eff"]) - 100.0, K.WHITE), "b")
		K.text(k, "%+.1f%%" % float(x["pct"]), 27, K.tone(float(x["pct"])))


func _rig(d: Dictionary, r: Dictionary) -> void:
	var id := int(r["id"])
	var broke: bool = r["broke"]
	var on: bool = r["live"] and not broke
	var heat := maxf(20.0, float(r["heat"]) - 9.0 * float(taps.get(id, 0)))
	var hot := heat >= 70.0
	var c := K.card(root, "jb_card_red" if broke or hot else ("jb_card_green" if on else "jb_card"), 12, Vector4(24, 20, 26, 26))
	var h := K.row(c, 18)
	T.thumb(h, ART[int(r["model"])], 170)
	var v := K.col(h, 2)
	var t := K.row(v)
	K.cut(t, "%s %d단계" % [r["name"], int(r["lv"])], 36, K.WHITE, "b")
	K.text(t, "고장" if broke else ("도는 중" if on else "꺼짐"), 29, K.RED if broke else (K.GREEN if on else K.DIM), "b")
	K.ticker(v, float(r["worth"]), float(r["rate"]), 46, K.GOLD)
	K.text(v, "%s %.2f개 · 초당 %.1f원" % [r["coin"], float(r["mined"]), float(r["rate"])], 28, K.SOFT)
	K.text(v, "전기료 %s 쌓임 · 초당 %.1f원" % [K.won(r["bill"]), float(r["watt"])], 28, K.BLUE)
	var hr := K.row(c, 14)
	var hl := K.text(hr, "열 %d도" % int(heat), 32, K.RED if hot else K.WHITE, "b")
	hl.custom_minimum_size.x = 150
	var gb := K.col(hr, 0)
	gb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	K.gauge(gb, heat / 100.0, _bar(heat), 34)
	heat_l[id] = [hl, gb, heat]
	if broke:
		K.text(c, "열을 못 이기고 고장 났어요. 고치면 다시 돌아요.", 30, K.ORANGE, "b", true)
	elif not on and heat >= 60.0:
		K.text(c, "너무 뜨거워 멈췄어요. 60도 아래로 식히면 다시 켜져요.", 30, K.ORANGE, "b", true)
	elif hot:
		K.text(c, "뜨거워서 40% 느려졌어요. 85도부터는 고장 날 수 있어요.", 30, K.ORANGE, "b", true)
	else:
		K.text(c, "식히지 않으면 %s 뒤에 멈춰요 · 내구도 %d%%" % [K.clock(int(r["mins"]) * 60), int(r["hp"])], 28, K.DIM)
	var cb := K.btn(c, "연타해서 식히기", func(): pass, "blue", true, 42, 130)
	cb.disabled = heat <= 20.0
	cb.button_down.connect(_cool.bind(id, cb))
	var b := K.row(c, 10)
	if broke or int(r["hp"]) < 60:
		K.btn(b, "수리 %s" % T.money(r["fix"]), func(): act("miner", {"act": "fix", "id": id}), "red", true, 32, 100)
	K.btn(b, "바로 팔기", func(): act("miner", {"act": "sell", "id": id}), "gold", true, 32, 100)
	K.btn(b, "코인으로 받기", func(): act("miner", {"act": "take", "id": id}), "dark", true, 32, 100).disabled = float(r["mined"]) < 1.0
	var u := K.row(c, 10)
	var ub := K.btn(u, "성능 최고" if int(r["lv"]) >= 10 else "성능 +15%% %s" % K.short(r["up"]), func(): act("miner", {"act": "up", "id": id}), "dark", true, 29, 96)
	ub.disabled = int(r["lv"]) >= 10
	var ob := K.btn(u, "냉각 최고" if int(r["cool"]) >= 5 else "냉각 %d단계 %s" % [int(r["cool"]) + 1, K.short(r["cooler"])], func(): act("miner", {"act": "cooler", "id": id}), "dark", true, 29, 96)
	ob.disabled = int(r["cool"]) >= 5
	var w := K.row(c, 10)
	K.btn(w, "끄기" if on else "켜기", func(): act("miner", {"act": "power", "id": id}), "dark", true, 29, 92)
	K.btn(w, "코인 바꾸기", _swap.bind(d, r), "dark", true, 29, 92)
	K.btn(w, "처분", _scrap.bind(r), "dark", true, 29, 92)


func _bar(heat: float) -> String:
	return "jb_bar_red" if heat >= 70.0 else ("jb_bar_gold" if heat >= 45.0 else "jb_bar_blue")


func _cool(id: int, b: Button) -> void:
	taps[id] = int(taps.get(id, 0)) + 1
	var a: Array = heat_l.get(id, [])
	if a.is_empty():
		return
	a[2] = maxf(20.0, float(a[2]) - 9.0)
	a[0].text = "열 %d도" % int(a[2])
	K.clear(a[1])
	K.gauge(a[1], a[2] / 100.0, _bar(a[2]), 34)
	b.pivot_offset = b.size / 2.0
	b.scale = Vector2(0.96, 0.96)
	b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.12)


func _process(dt: float) -> void:
	super(dt)
	send -= dt
	if send <= 0.0 and not taps.is_empty() and not _acting:
		send = 0.7
		var id: int = taps.keys()[0]
		var n: int = taps[id]
		await act("miner", {"act": "cool", "id": id, "n": n}, true)
		taps[id] = int(taps.get(id, 0)) - n
		if taps[id] <= 0:
			taps.erase(id)


func _shop(d: Dictionary) -> void:
	var cs: Array = d["coins"]
	if coin == "":
		coin = str(cs[0]["id"])
	K.section(root, "캘 코인", "시세가 곧 수입이에요")
	K.chips(root, cs.map(func(x): return [x["id"], "%s %d%%" % [x["name"], int(x["eff"])]]), coin, func(x):
		coin = x
		redraw())
	for m in d["models"]:
		var n := int(m["n"])
		var c := K.card(root, "jb_card", 10, Vector4(22, 18, 24, 24))
		var h := K.row(c, 18)
		T.thumb(h, ART[n], 130)
		var v := K.col(h, 2)
		K.text(v, m["name"], 36, K.WHITE, "b")
		K.text(v, "초당 %s 캠 · 전기료 %s" % [K.won(m["rate"]), K.won(m["watt"])], 29, K.GREEN)
		K.text(v, "식히지 않으면 %d분 뒤 멈춤" % int(m["mins"]), 28, K.DIM)
		var b := K.btn(h, K.short(m["cost"]), _buy.bind(m), "gold", false, 34, 104)
		b.disabled = float(m["cost"]) > float(d["free"])


func _buy(m: Dictionary) -> void:
	var month := (float(m["rate"]) - float(m["watt"])) * 14400.0
	if await confirm(m["name"], "%s이에요. 계속 식혀 주면 한 달에 %s쯤 벌어요. 코인 시세가 떨어지면 덜 벌어요." % [K.short(m["cost"]), K.short(month)], "사기"):
		shop = false
		await act("miner", {"act": "buy", "n": int(m["n"]), "cid": coin})


func _swap(d: Dictionary, r: Dictionary) -> void:
	var best: Dictionary = {}
	for x in d["coins"]:
		if x["id"] != r["cid"]:
			best = x
			break
	if await confirm("%s 캐기" % best["name"], "지금 가장 이득인 코인은 %s이에요(효율 %d%%). 바꿀까요?" % [best["name"], int(best["eff"])], "바꾸기"):
		await act("miner", {"act": "coin", "id": int(r["id"]), "cid": best["id"]})


func _scrap(r: Dictionary) -> void:
	if await confirm("%s 처분" % r["name"], "기계값으로 %s과 캔 코인 값을 받아요. 강화한 돈은 돌아오지 않아요." % K.short(r["scrap"]), "처분하기"):
		await act("miner", {"act": "scrap", "id": int(r["id"])})
