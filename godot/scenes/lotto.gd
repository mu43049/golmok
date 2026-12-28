extends "res://ui/page.gd"
## 복권: 10분마다 추첨하는 번호 복권과 긁는 즉석 복권

const T = preload("res://ui/trade_kit.gd")
const SYM := ["", "ji_coin", "ji_cash", "ji_star", "ji_rank", "ji_ps_saver", "ji_gavel"]
const PRIZE := ["", "3,000원", "6,000원", "15,000원", "6만원", "60만원", "300만원"]

var tab := "draw"
var pick: Array = []
var cart: Array = []
var draw_at := 0        # 이번 추첨이 시작된 때(ms)
var draw_id := -1
var balls: Array = []
var rub := {}           # 칸 번호 -> 긁은 정도
var cells: Array = []
var done_text := ""
var opening := false


func _init() -> void:
	view_name = "lotto"


func build(d: Dictionary) -> void:
	balls.clear()
	cells.clear()
	T.head(self, "복권", "쓸 돈 " + K.short(d["free"]), "ji_star", "home", "홈")
	K.tabs(root, [["draw", "번호 복권"], ["scratch", "즉석 복권"]], tab, func(t):
		tab = t
		redraw())
	if tab == "scratch":
		_scratch(d)
	else:
		_draw_tab(d)


# ---------------------------------------------------------------- 번호 복권

func _ball(parent: Node, s: String, size: float, on: bool = true) -> Label:
	var b := K.badge(parent, s, int(size * 0.5), Color("1a1400"), "jb_badge" if on else "jb_badge_dark")
	b.custom_minimum_size = Vector2(size * 1.25, size)
	var l := b.get_child(0) as Label
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _draw_tab(d: Dictionary) -> void:
	var n: Dictionary = d["now"]
	var c := K.card(root, "jb_card_gold", 8, Vector4(30, 26, 30, 30))
	var h := K.row(c)
	K.text(h, "%d회 1등 당첨금" % int(n["id"]), 32, K.SOFT, "b")
	K.push(h)
	K.timer(h, int(n["left"]), 40, K.RED, "추첨 %s")
	K.text(c, K.won(n["pot"]), 76, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, "지금까지 %s장 팔림 · 살 때마다 당첨금이 쌓여요" % K.comma(n["sold"]), 28, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	var l: Variant = d.get("last")
	if l is Dictionary:
		_last(l)
	var mine: Array = n["mine"]
	var k := K.card(root, "jb_card", 14)
	var r := K.row(k)
	K.text(r, "번호 네 개 고르기", 36, K.WHITE, "b")
	K.push(r)
	K.text(r, "%d / 4" % pick.size(), 34, K.GOLD, "b")
	var gr := K.grid(k, 5, 10)
	for i in range(1, 21):
		var b := K.btn(gr, str(i), func():
			if pick.has(i):
				pick.erase(i)
			elif pick.size() < 4:
				pick.append(i)
			if pick.size() == 4 and cart.size() + mine.size() < 10:
				var p := pick.duplicate()
				p.sort()
				cart.append(p)
				pick.clear()
			redraw(), "gold" if pick.has(i) else "dark", true, 40, 100)
	var a := K.row(k, 10)
	K.btn(a, "자동 1장", _auto.bind(1, mine.size()), "blue", true, 33, 100)
	K.btn(a, "자동 5장", _auto.bind(5, mine.size()), "blue", true, 33, 100)
	K.btn(a, "비우기", func():
		cart.clear()
		pick.clear()
		redraw(), "dark", true, 33, 100)
	for t in cart:
		_ticket(k, t, [])
	K.btn(k, "%d장 사기 · %s" % [cart.size(), K.won(cart.size() * 5000)] if not cart.is_empty() else "한 장 5,000원", _buy, "gold", true, 42, 124).disabled = cart.is_empty()
	if not mine.is_empty():
		K.section(root, "이번 회차 내 복권", "%d / 10장" % mine.size())
		var m := K.card(root, "jb_inset", 8)
		for t in mine:
			_ticket(m, t, [])
	K.text(root, "4개 다 맞히면 1등(4,845분의 1), 3개는 5만원(76분의 1), 2개는 5,000원(7분의 1)이에요. 1등이 없으면 다음 회차로 넘어가요. 오래 할수록 잃는 놀이예요.", 28, K.DIM, "r", true)
	var past: Array = d["past"]
	if not past.is_empty():
		K.section(root, "지난 회차")
		var p := K.card(root, "jb_inset", 8)
		for x in past:
			var q := K.row(p, 8)
			K.text(q, "%d회" % int(x["id"]), 28, K.DIM)
			for z in x["nums"]:
				_ball(q, str(int(z)), 54)
			K.push(q)
			K.text(q, "1등 %d명" % int(x["winners"]) if int(x["winners"]) > 0 else "이월", 28, K.GOLD if int(x["winners"]) > 0 else K.DIM, "b")


func _ticket(parent: Node, t: Array, hit: Array) -> HBoxContainer:
	var r := K.row(parent, 10)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	for z in t:
		_ball(r, str(int(z)), 66, hit.is_empty() or hit.has(int(z)))
	return r


## 갓 추첨했으면 공이 하나씩 굴러 나온다
func _last(l: Dictionary) -> void:
	if int(l["id"]) != draw_id:
		draw_id = int(l["id"])
		draw_at = Time.get_ticks_msec() - int(float(l["ago"]) * 1000.0)
	var going := Time.get_ticks_msec() - draw_at < 11000
	if not going and float(l["ago"]) > 240.0 and (l["mine"] as Array).is_empty():
		return
	var c := K.card(root, "jb_card_red" if going else "jb_card", 12)
	K.text(c, "%d회 추첨 중!" % draw_id if going else "%d회 당첨 번호" % draw_id, 38, K.WHITE, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	var r := K.row(c, 16)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	for z in l["nums"]:
		balls.append([_ball(r, str(int(z)), 130), int(z)])
	if going:
		return
	K.text(c, ("1등 %d명, 한 명에 %s" % [int(l["winners"]), K.short(l["share"])]) if int(l["winners"]) > 0 else "1등이 없어 %s이 넘어갔어요" % K.short(l["pot"]), 30, K.GOLD, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	var nums := (l["nums"] as Array).map(func(z): return int(z))
	for m in (l["mine"] as Array).slice(0, 10):
		var t := _ticket(c, m["nums"], nums)
		K.text(t, K.won(m["win"]) if float(m["win"]) > 0 else "꽝", 32, K.GOLD if float(m["win"]) > 0 else K.DIM, "b")


func _auto(n: int, have: int) -> void:
	for i in n:
		if cart.size() + have >= 10:
			break
		var a := range(1, 21)
		a.shuffle()
		var p := a.slice(0, 4)
		p.sort()
		cart.append(p)
	redraw()


func _buy() -> void:
	var r := await act("lotto", {"act": "buy", "nums": cart})
	if r.get("ok", false):
		cart.clear()
		redraw()


func _process(dt: float) -> void:
	super(dt)
	if balls.is_empty() or draw_at == 0:
		return
	var t := Time.get_ticks_msec() - draw_at
	if t < 11500:
		for i in balls.size():
			if is_instance_valid(balls[i][0]):
				balls[i][0].text = str(balls[i][1]) if t > 2500 + i * 2200 else str(randi_range(1, 20))
		if t > 11000:
			redraw()


# ---------------------------------------------------------------- 즉석 복권

func _scratch(d: Dictionary) -> void:
	var card: Variant = d.get("card")
	var c := K.card(root, "jb_card_gold", 16, Vector4(30, 28, 30, 34))
	K.text(c, "같은 그림 세 개면 당첨!", 44, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	if card is Dictionary or done_text != "":
		if card is Dictionary:
			set_meta("grid", card["grid"])
		var gr := K.grid(c, 3, 14)
		var g: Array = get_meta("grid", [])
		for i in g.size():
			var p := PanelContainer.new()
			p.add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(10, 10, 10, 10)))
			p.custom_minimum_size = Vector2(0, 260)
			p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gr.add_child(p)
			K.icon(p, SYM[int(g[i])], 200).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var cv := Panel.new()
			cv.add_theme_stylebox_override("panel", K.box("jb_btn_off", Vector4(0, 0, 0, 0)))
			cv.modulate.a = 1.0 - float(rub.get(i, 0.0))
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_child(cv)
			cells.append([p, cv])
	if done_text != "":
		K.text(c, done_text, 44, K.WHITE, "k", true, HORIZONTAL_ALIGNMENT_CENTER)
	elif card is Dictionary:
		K.text(c, "손가락으로 문질러 긁으세요", 34, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.btn(c, "한 번에 긁기", func():
			for i in 9:
				rub[i] = 1.0
			_check(), "dark", true, 34, 100)
	if not card is Dictionary:
		var left := 30 - int(d["scratch"])
		K.btn(c, "즉석 복권 사기 · 3,000원", _new, "gold", true, 42, 130).disabled = left <= 0
		K.text(c, "이번 달에 %d장 더 살 수 있어요" % left, 30, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	var t := K.card(root, "jb_inset", 10)
	K.text(t, "당첨금", 34, K.WHITE, "b")
	var pg := K.grid(t, 3, 12)
	for i in range(1, 7):
		var r := K.row(pg, 10)
		K.icon(r, SYM[i], 70)
		K.text(r, PRIZE[i], 30, K.GOLD, "b")
	K.text(root, "세 장에 한 장쯤 당첨되지만 돌려받는 돈은 평균 80%쯤이에요.", 28, K.DIM, "r", true)



func _new() -> void:
	done_text = ""
	rub.clear()
	await act("lotto", {"act": "scratch"}, true)


func _input(e: InputEvent) -> void:
	if tab != "scratch" or cells.is_empty() or done_text != "" or not last.get("card") is Dictionary:
		return
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		for i in cells.size():
			var p: Control = cells[i][0]
			if is_instance_valid(p) and p.get_global_rect().has_point(e.global_position):
				rub[i] = minf(1.0, float(rub.get(i, 0.0)) + 0.06 + e.relative.length() / 500.0)
				cells[i][1].modulate.a = 1.0 - rub[i]
				get_viewport().set_input_as_handled()
		_check()


func _check() -> void:
	for i in 9:
		if float(rub.get(i, 0.0)) < 0.7:
			return
	if opening:
		return
	opening = true
	for i in 9:
		rub[i] = 1.0
	var r := await act("lotto", {"act": "open"}, true)
	done_text = str(r.get("msg", ""))
	if float(r.get("win", 0)) >= 15000.0 and get_tree().current_scene.has_method("burst"):
		get_tree().current_scene.burst("fx_money")
	opening = false
	redraw()
