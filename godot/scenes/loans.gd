extends "res://ui/page.gd"
## 유저 대출: 빌려주고 빌리기, 담보, 추심. 급하면 사채

const T = preload("res://ui/trade_kit.gd")
const MINS := [[60, "1시간"], [240, "4시간(한 달)"], [720, "12시간"], [1440, "하루"]]

var tab := "open"
var amt := 1000000
var rate := 5
var mins := 240
var coll := 130
var pick := -1       # 빌리려는 대출
var shark := -1
var share := ""      # 담보로 맡길 종목
var arg := "":
	set(v):
		arg = v
		if v in ["mine", "give", "shark"]:
			tab = v


func _init() -> void:
	view_name = "loans"


func build(d: Dictionary) -> void:
	T.head(self, "유저 대출", "신용 %d점" % int(d["credit"]), "ji_loan", "home", "홈")
	var mine: Array = d["mine"]
	var late := mine.any(func(x): return x["state"] == "late" and not x["lend"])
	K.tabs(root, [["open", "빌리기"], ["give", "빌려주기"], ["mine", "내 대출 %d" % mine.size()], ["shark", "사채"]], tab, func(t):
		tab = t
		scroll.scroll_vertical = 0
		redraw())
	if late and tab != "mine":
		var c := K.card_btn(root, func():
			tab = "mine"
			redraw(), "jb_card_red", 0)
		K.text(c, "추심이 시작됐어요. 눌러서 갚으세요.", 34, K.WHITE, "b")
	match tab:
		"give": _give(d)
		"mine": _mine(d, mine)
		"shark": _sharks(d)
		_: _open(d)


func _span(m: int) -> String:
	return "%d시간" % (m / 60)


func _open(d: Dictionary) -> void:
	var list: Array = d["open"]
	if list.is_empty():
		T.empty(root, "지금 빌려주겠다는 유저가 없어요. 빌려주기에서 먼저 돈을 내걸어 보세요. 주민들도 빌려 가요.")
	for x in list:
		var id := int(x["id"])
		var on := pick == id
		var c := K.card_btn(root, func():
			pick = -1 if on else id
			redraw(), "jb_card_gold" if on else "jb_card", 10)
		var h := K.row(c, 16)
		K.portrait(h, "ch_npc_banker", 110)
		var v := K.col(h, 0)
		K.text(v, "%s%s" % [x["who"], " · 접속 중" if x["online"] else ""], 28, K.GREEN if x["online"] else K.DIM, "b")
		K.text(v, K.short(x["amt"]), 44, K.GOLD, "k")
		var w := K.col(h, 0)
		w.size_flags_horizontal = Control.SIZE_SHRINK_END
		K.text(w, "이자 %d%%" % int(x["rate"]), 36, K.RED, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(w, "%s · %s" % [_span(int(x["mins"])), "담보 %d%%" % int(x["coll"]) if int(x["coll"]) > 0 else "담보 없음"], 28, K.SOFT, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
		if not on:
			continue
		if x["mine"]:
			K.btn(c, "거둬들이기", func(): act("loans", {"act": "pull", "id": id}), "dark", true, 34, 104)
			continue
		K.kv(c, "갚을 돈", K.won(x["owed"]))
		var q := 0
		if int(x["coll"]) > 0:
			q = _shares(c, d, float(x["amt"]) * float(x["coll"]) / 100.0)
		K.btn(c, "빌리기", _take.bind(x, q), "gold", true, 40, 120).disabled = int(x["coll"]) > 0 and q <= 0


## 담보로 맡길 주식 고르기. 필요한 주식 수를 돌려준다(모자라면 0)
func _shares(c: Node, d: Dictionary, need: float) -> int:
	var sh: Array = d["shares"]
	K.text(c, "담보로 맡길 주식 (%s어치 필요)" % K.short(need), 30, K.SOFT, "b")
	if sh.is_empty():
		K.text(c, "맡길 수 있는 주식이 없어요.", 30, K.RED)
		return 0
	if not sh.any(func(x): return x["cid"] == share):
		share = str(sh[0]["cid"])
	K.chips(c, sh.slice(0, 10).map(func(x): return [x["cid"], "%s %s" % [x["name"], K.short(float(x["qty"]) * float(x["last"]))]]), share, func(s):
		share = s
		redraw())
	for x in sh:
		if x["cid"] == share:
			var q := int(ceil(need * 1.01 / float(x["last"])))
			if q > int(x["qty"]):
				K.text(c, "%s로는 모자라요. %s주가 필요해요." % [x["name"], K.comma(q)], 30, K.RED, "r", true)
				return 0
			K.kv(c, "맡길 수량", "%s %s주" % [x["name"], K.comma(q)])
			return q
	return 0


func _take(x: Dictionary, q: int) -> void:
	var n := "%s 안에 %s을 갚아야 해요. 기한이 되면 통장에서 자동으로 나가고, 모자라면 추심이 와요. " % [_span(int(x["mins"])), K.short(x["owed"])]
	if await confirm("%s 빌리기" % K.short(x["amt"]), n + ("끝내 못 갚으면 담보가 통째로 넘어가요." if q > 0 else "못 갚으면 가진 돈을 가져가고 신용이 크게 떨어져요."), "빌리기"):
		pick = -1
		var r := await act("loans", {"act": "take", "id": int(x["id"]), "cid": share, "qty": q})
		if r.get("ok", false):
			tab = "mine"
			redraw()


func _give(d: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold", 16)
	K.text(c, "얼마를 빌려줄까요?", 36, K.WHITE, "b")
	var h := K.row(c)
	K.text(h, K.short(amt), 58, K.GOLD, "k")
	K.push(h)
	K.btn(h, "직접 적기", func():
		var n := await T.ask_num(self, "빌려줄 돈", "금액(원)", amt, "정하기")
		if n > 0:
			amt = n
			redraw(), "dark", false, 32, 96)
	var r := K.row(c, 10)
	for n in [500000, 1000000, 3000000, 10000000]:
		K.btn(r, K.short(n), func():
			amt = n
			redraw(), "gold" if amt == n else "dark", true, 30, 92)
	var a := K.row(c)
	K.text(a, "이자", 34, K.SOFT, "b")
	K.push(a)
	K.stepper(a, rate, 0, 50, 1, func(v): return "%d%%" % int(v), func(v):
		rate = int(v)
		redraw())
	var b := K.row(c)
	K.text(b, "담보", 34, K.SOFT, "b")
	K.push(b)
	K.stepper(b, coll, 0, 300, 10, func(v): return "%d%%" % int(v) if v > 0 else "없음", func(v):
		coll = int(v)
		redraw())
	K.chips(c, MINS, str(mins), func(m):
		mins = int(m)
		redraw())
	K.line(c)
	K.kv(c, "돌려받을 돈", K.won(amt + amt * rate / 100), K.GOLD, 36)
	var per := rate * 240.0 / mins
	K.text(c, "한 달로 치면 이자 %.0f%%예요. %s" % [per, "주민도 금방 빌려 갈 거예요." if per <= 7.0 and coll <= 150 else ("주민에게는 비싸요. 급한 유저를 기다려야 해요." if per > 15.0 else "주민이 빌려 가려면 시간이 걸려요.")], 30, K.SOFT, "r", true)
	K.btn(c, "내걸기", func():
		var x := await act("loans", {"act": "open", "amt": amt, "rate": rate, "mins": mins, "coll": coll})
		if x.get("ok", false):
			tab = "mine"
			redraw(), "gold", true, 42, 124).disabled = float(d["free"]) < amt
	K.text(root, "담보를 받으면 못 갚을 때 그 주식이 통째로 내 것이 돼요. 담보가 없으면 떼일 수 있어요. 주민에게는 합쳐서 500만원까지 나가요.", 29, K.DIM, "r", true)


func _mine(d: Dictionary, mine: Array) -> void:
	if mine.is_empty():
		T.empty(root, "빌려주거나 빌린 돈이 없어요.")
	for x in mine:
		var id := int(x["id"])
		var lend: bool = x["lend"]
		var st := str(x["state"])
		var c := K.card(root, "jb_card_red" if st == "late" else ("jb_card_green" if lend else "jb_card"), 10)
		var h := K.row(c)
		K.badge(h, "빌려줌" if lend else "빌림", 27, Color("1a1400"), "jb_badge" if lend else "jb_badge_dark")
		K.cut(h, "기다리는 중" if st == "open" else str(x["who"]), 34, K.WHITE, "b")
		if x["left"] != null:
			K.timer(h, int(x["left"]), 34, K.RED if st == "late" or int(x["left"]) < 600 else K.ORANGE)
		var gr := K.grid(c, 3, 10)
		K.tile(gr, "원금", K.short(x["amt"]))
		K.tile(gr, "받을 돈" if lend else "갚을 돈", K.short(x["owed"]), K.GREEN if lend else K.RED)
		K.tile(gr, "담보", K.short(x["cval"]) if int(x["cqty"]) > 0 else ("%d%%" % int(x["coll"]) if st == "open" and int(x["coll"]) > 0 else "없음"))
		if int(x["cqty"]) > 0:
			K.text(c, "%s %s주" % [x["cname"], K.comma(x["cqty"])], 29, K.DIM)
		if st == "late":
			K.text(c, "기한을 넘겼어요. 시간이 다 되면 %s" % ("담보가 넘어와요." if lend else "담보나 가진 돈이 넘어가요."), 31, K.ORANGE, "b", true)
		if x["left"] != null and st == "live":
			K.gauge(c, float(x["left"]) / float(x["span"]), "jb_bar_gold")
		if not lend:
			K.btn(c, "%s 갚기" % K.short(x["owed"]), func(): act("loans", {"act": "pay", "id": id}), "gold", true, 36, 108).disabled = float(d["free"]) < float(x["owed"])
		elif st == "open":
			K.btn(c, "거둬들이기", func(): act("loans", {"act": "pull", "id": id}), "dark", true, 34, 100)
		elif x["user"]:
			K.btn(c, "갚으라고 재촉하기", func(): act("loans", {"act": "press", "id": id}), "blue", true, 34, 100)
	var past: Array = d["past"]
	if not past.is_empty():
		K.section(root, "지난 대출")
		var p := K.card(root, "jb_inset", 6)
		for x in past:
			K.kv(p, "%s %s" % ["빌려줌" if x["lend"] else "빌림", x["who"]], "%s %s" % [K.short(x["owed"]), "갚음" if x["state"] == "done" else "못 갚음"], K.GREEN if x["state"] == "done" else K.RED, 30)


func _sharks(d: Dictionary) -> void:
	K.text(root, "은행 한도가 꽉 찼을 때 마지막으로 찾는 곳이에요. 이자가 아주 비싸요.", 30, K.ORANGE, "r", true)
	for x in d["sharks"]:
		var n := int(x["n"])
		var on := shark == n
		var c := K.card(root, "jb_card_red" if on else "jb_card", 12)
		var h := K.row(c, 18)
		K.portrait(h, ["ch_junk_owner", "ch_npc_scout", "ch_npc_banker"][n - 1], 150)
		var v := K.col(h, 2)
		K.text(v, x["name"], 38, K.WHITE, "b")
		K.text(v, "%s까지, %s 동안 이자 %d%%" % [K.short(x["amt"]), _span(int(x["mins"])), int(x["rate"])], 30, K.RED, "b", true)
		K.text(v, "주식 담보 %d%% 필요" % int(x["coll"]) if int(x["coll"]) > 0 else "담보 없음, 신용 %d점부터" % int(x["credit"]), 28, K.DIM)
		if not on:
			K.btn(c, "빌려 볼까", func():
				shark = n
				amt = mini(amt, int(x["amt"]))
				redraw(), "dark", true, 34, 100).disabled = int(d["credit"]) < int(x["credit"])
			continue
		var r := K.row(c, 10)
		for p in [0.1, 0.3, 0.5, 1.0]:
			var m := int(float(x["amt"]) * p)
			K.btn(r, K.short(m), func():
				amt = m
				redraw(), "gold" if amt == m else "dark", true, 30, 92)
		var q := 0
		if int(x["coll"]) > 0:
			q = _shares(c, d, amt * float(x["coll"]) / 100.0)
		K.kv(c, "빌릴 돈", K.won(amt), K.GOLD)
		K.kv(c, "%s 뒤 갚을 돈" % _span(int(x["mins"])), K.won(amt + amt * int(x["rate"]) / 100), K.RED)
		K.btn(c, "각서 쓰고 빌리기", _shark.bind(x, q), "red", true, 38, 116).disabled = int(x["coll"]) > 0 and q <= 0


func _shark(x: Dictionary, q: int) -> void:
	if await confirm("%s" % x["name"], "%s을 빌리고 %s 안에 %s을 갚아야 해요. 못 갚으면 추심이 오고 신용이 크게 떨어져요." % [K.short(amt), _span(int(x["mins"])), K.short(amt + amt * int(x["rate"]) / 100)], "빌리기"):
		var r := await act("loans", {"act": "shark", "n": int(x["n"]), "amt": amt, "cid": share, "qty": q})
		if r.get("ok", false):
			shark = -1
			tab = "mine"
			redraw()
