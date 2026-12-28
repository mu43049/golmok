extends "res://ui/page.gd"
## 중고장터: 싸게 사서 비싸게 판다. 살펴보기, 깎기 흥정, 감정, 가품 신고

const T = preload("res://ui/trade_kit.gd")
const GC := {1: K.GOLD, 2: K.GREEN, 3: K.WHITE, 4: K.ORANGE, 5: K.RED}

var tab := "market"
var filt := "all"
var pick := -1
var seen: Array = []  # 물건을 고른 동안에는 새 매물이 끼어들어 줄이 밀리지 않게 한다
var arg := "":
	set(v):
		arg = v
		if v in ["mine", "price"]:
			tab = v


func _init() -> void:
	view_name = "flea"


func build(d: Dictionary) -> void:
	T.head(self, "중고장터", "쓸 돈 " + T.money(d["free"]), "ind_shop", "life", "생활")
	var mine: Array = d["mine"]
	var asks := 0
	for m in mine:
		asks += (m["deals"] as Array).size()
	K.tabs(root, [["market", "장터"], ["mine", "내 물건 %d" % mine.size() + (" · 제안 %d" % asks if asks > 0 else "")], ["price", "시세"]], tab, func(t):
		tab = t
		pick = -1
		scroll.scroll_vertical = 0
		redraw())
	match tab:
		"mine": _mine(d, mine)
		"price": _price(d)
		_: _market(d)


# ---------------------------------------------------------------- 장터

func _market(d: Dictionary) -> void:
	var s := K.scene(root, "bg_market_used", "", 250)
	T.stand(s, "ch_junk_owner", 0.2, 200, 62)
	T.stand(s, "ch_citizen_b", 0.78, 190, 62)
	var r := T.ribbon(s)
	K.text(r, "매너 %.1f도" % float(d["temp"]), 30, K.GOLD, "b")
	K.push(r)
	K.text(r, "이번 달 주민에게 %d개 팖" % int(d["sold"]), 28, K.SOFT)
	K.chips(root, [["all", "전체"], ["cheap", "시세보다 싼 것"], ["user", "유저가 올린 것"], ["risky", "명품·골동품"], ["small", "10만원 아래"]], filt, func(f):
		filt = f
		redraw())
	var list := (d["market"] as Array).filter(func(x):
		match filt:
			"cheap": return float(x["ask"]) < float(x["val"]) * 0.93
			"user": return x["user"]
			"risky": return x["risky"]
			"small": return float(x["ask"]) < 100000.0
		return true)
	if pick < 0:
		seen = list.map(func(x): return int(x["id"]))
	else:
		var at := func(x) -> int:
			var i := seen.find(int(x["id"]))
			return i if i >= 0 else 9999
		list.sort_custom(func(a, b): return at.call(a) < at.call(b) if at.call(a) != at.call(b) else int(a["id"]) > int(b["id"]))
	if list.is_empty():
		T.empty(root, "지금은 없어요. 매물이 계속 올라오니 조금만 기다리세요.")
	for x in list:
		_goods(x)
	var lg: Array = d["log"]
	if not lg.is_empty():
		K.section(root, "방금 팔린 물건")
		var c := K.card(root, "jb_inset", 6)
		for l in lg:
			var h := K.row(c)
			K.cut(h, "%s (%s)" % [l["name"], l["grade_n"]], 28, K.SOFT)
			K.text(h, T.money(l["amt"]), 28, K.WHITE, "b")
			K.text(h, K.ago(int(l["ago"])), 26, K.DIM)


func _goods(x: Dictionary) -> void:
	var id := int(x["id"])
	var on := pick == id
	var c := K.card_btn(root, func():
		pick = -1 if on else id
		redraw(), "jb_card_gold" if on else ("jb_card_blue" if x["user"] else "jb_card"), 12, Vector4(22, 18, 26, 22))
	var r := K.row(c, 20)
	T.thumb(r, x["art"], 150)
	var v := K.col(r, 2)
	var h := K.row(v, 10)
	K.cut(h, x["name"], 36, K.WHITE, "b")
	if x["cert"]:
		K.badge(h, "감정서", 26)
	K.timer(h, int(x["left"]), 28, K.DIM)
	var g := K.row(v, 10)
	K.text(g, x["grade_n"], 29, GC[int(x["grade"])], "b")
	K.cut(g, "%s %s, %.1f도" % ["유저" if x["user"] else "주민", x["by"], float(x["temp"])], 28, K.BLUE if x["user"] else K.DIM)
	var p := K.row(v, 12)
	K.text(p, T.money(x["ask"]), 42, K.GOLD, "k")
	var gapv := roundf((float(x["ask"]) / float(x["val"]) - 1.0) * 100.0)
	K.push(p)
	K.text(p, "시세보다 %d%% %s" % [int(absf(gapv)), "쌈" if gapv < 0 else "비쌈"] if gapv != 0.0 else "시세와 같음", 28, K.GREEN if gapv < 0 else K.DIM, "b")
	if x["look"] != null:
		K.text(c, "내가 보기엔 진품 같아요" if x["look"] else "내가 보기엔 가품일지도 몰라요", 29, K.GREEN if x["look"] else K.RED, "b")
	if not on:
		return
	if str(x.get("line", "")) != "":
		K.text(c, "\"%s\"" % x["line"], 31, K.SOFT, "r", true)
	K.kv(c, "이 상태의 시세", K.won(x["val"]))
	if x["mine"]:
		K.text(c, "내가 올린 물건이에요.", 30, K.DIM)
		return
	var b := K.row(c, 10)
	var lk := K.btn(b, "살펴보기", func(): act("flea", {"act": "look", "id": id}), "dark", true, 33, 104)
	lk.disabled = x["look"] != null or x["cert"]
	var of := K.btn(b, "답 대기" if x["wait"] else "깎기", _offer.bind(x), "blue", true, 34, 104)
	of.disabled = x["ban"] or x["wait"]
	K.btn(b, "바로 사기", func(): act("flea", {"act": "buy", "id": id, "price": int(x["ask"])}), "gold", true, 34, 104)


func _offer(x: Dictionary) -> void:
	var n := await T.ask_num(self, "%s 깎기" % x["name"], "부를 값(원)", int(float(x["ask"]) * 0.9 / 1000.0) * 1000, "이 값에 주세요", "너무 낮게 부르면 판매자가 화를 내고 다시 상대해 주지 않아요.")
	if n >= 0:
		await act("flea", {"act": "offer", "id": int(x["id"]), "amt": n})


# ---------------------------------------------------------------- 내 물건

func _mine(d: Dictionary, mine: Array) -> void:
	K.text(root, "창고 %d / 12 · 판매 중 %d / 6 · 팔리면 수수료 5%%" % [mine.size(), mine.filter(func(x): return x["sale"]).size()], 29, K.DIM)
	if mine.is_empty():
		T.empty(root, "아직 산 물건이 없어요. 시세보다 싼 매물을 사서 되팔아 보세요.")
	for x in mine:
		var id := int(x["id"])
		var c := K.card(root, "jb_card_red" if x["fake"] else ("jb_card_green" if x["sale"] else "jb_card"), 12, Vector4(22, 18, 26, 24))
		var r := K.row(c, 20)
		T.thumb(r, x["art"], 150)
		var v := K.col(r, 2)
		var h := K.row(v, 10)
		K.cut(h, x["name"], 36, K.WHITE, "b")
		if x["checked"]:
			K.badge(h, "가품" if x["fake"] else "진품", 26, Color("1a1400"), "jb_badge_dark" if x["fake"] else "jb_badge")
		K.text(h, x["grade_n"], 28, GC[int(x["grade"])], "b")
		var k := K.row(v, 12)
		var kv := K.col(k, 0)
		K.text(kv, "산 값 %s" % T.money(x["cost"]), 28, K.DIM)
		K.text(kv, "시세 %s" % T.money(x["val"]), 34, K.WHITE, "b")
		T.spark(k, x["spark"], 170, 64)
		var gain := float(x["val"]) - float(x["cost"])
		K.text(v, "%s%s" % ["+" if gain > 0 else "", T.money(gain)], 30, K.tone(gain), "b")
		if x["sale"]:
			var s := K.row(c)
			K.text(s, "%s에 파는 중" % T.money(x["ask"]), 32, K.GREEN, "b")
			K.push(s)
			K.timer(s, int(x["left"]), 29, K.DIM, "%s 남음")
		for o in x["deals"]:
			var oc := K.card(c, "jb_card_gold", 10, Vector4(22, 14, 22, 18))
			var h2 := K.row(oc)
			K.cut(h2, "%s %s" % ["유저" if o["user"] else "주민", o["by"]], 31, K.SOFT)
			K.text(h2, T.money(o["amt"]), 38, K.GOLD, "k")
			K.timer(h2, int(o["left"]), 28)
			var b2 := K.row(oc, 10)
			K.btn(b2, "거절", func(): act("flea", {"act": "no", "id": int(o["id"])}), "dark", true, 32, 96)
			if not o["user"]:
				K.btn(b2, "더 불러 보기", _up.bind(x, o), "blue", true, 32, 96)
			K.btn(b2, "팔기", func(): act("flea", {"act": "yes", "id": int(o["id"])}), "gold", true, 32, 96)
		var b := K.row(c, 10)
		if x["sale"]:
			K.btn(b, "내리기", func(): act("flea", {"act": "pull", "id": id}), "dark", true, 32, 96)
			K.btn(b, "값 바꾸기", _sell.bind(x), "gold", true, 32, 96)
		else:
			if x["can_report"]:
				K.btn(b, "판매자 신고", func(): act("flea", {"act": "report", "id": id}), "red", true, 31, 96)
			elif not x["checked"]:
				K.btn(b, "감정 %s" % T.money(x["fee"]), func(): act("flea", {"act": "check", "id": id}), "blue", true, 31, 96)
			K.btn(b, "고물상 %s" % T.money(x["junk"]), _junk.bind(x), "dark", true, 31, 96)
			K.btn(b, "올리기", _sell.bind(x), "gold", true, 33, 96)


func _sell(x: Dictionary) -> void:
	var a := await ask("%s 올리기" % x["name"], [{"label": "파는 값(원)", "value": str(int(x["ask"]) if x["sale"] else int(x["val"])), "type": "num"}, {"label": "한 줄 소개", "value": "직접 쓰던 거예요", "max": 30}], "올리기", "시세는 %s이에요. 시세에 가까울수록 빨리 팔려요. 가품을 진품인 척 팔면 신고당할 수 있어요." % T.money(x["val"]))
	if a.size() == 2:
		await act("flea", {"act": "price" if x["sale"] else "sell", "id": int(x["id"]), "amt": int(a[0]), "line": a[1]})


func _up(x: Dictionary, o: Dictionary) -> void:
	var n := await T.ask_num(self, "더 불러 보기", "받고 싶은 값(원)", int((float(o["amt"]) * 1.05) / 1000.0) * 1000, "이 값 주세요", "너무 높게 부르면 손님이 가 버릴 수 있어요.")
	if n >= 0:
		await act("flea", {"act": "up", "id": int(o["id"]), "amt": n})


func _junk(x: Dictionary) -> void:
	if await confirm("고물상에 넘기기", "%s을 바로 %s에 넘겨요. 고물상은 가품을 알아봐서 가품이면 훨씬 덜 줘요." % [x["name"], T.money(x["junk"])], "넘기기"):
		await act("flea", {"act": "junk", "id": int(x["id"])})


# ---------------------------------------------------------------- 시세

func _price(d: Dictionary) -> void:
	K.text(root, "거의 새것 기준이에요. 많이 움직인 물건부터 보여요.", 29, K.DIM)
	for k in d["kinds"]:
		var c := K.card(root, "jb_card_gold" if k["lim"] else "jb_card", 0, Vector4(20, 12, 26, 16))
		var r := K.row(c, 18)
		K.icon(r, k["art"], 84)
		var v := K.col(r, 0)
		K.cut(v, k["name"], 33, K.WHITE, "b")
		if k["lim"]:
			K.text(v, "한정판", 26, K.GOLD, "b")
		T.spark(r, k["spark"], 190, 66)
		var p := K.col(r, 0)
		p.size_flags_horizontal = Control.SIZE_SHRINK_END
		p.custom_minimum_size.x = 210
		K.text(p, T.money(k["price"]), 34, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(p, "%+.1f%%" % float(k["pct"]), 28, K.tone(float(k["pct"])), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
