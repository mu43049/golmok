extends "res://ui/page.gd"
## 선물: 종목 고르기, 선 차트(진입가와 청산가 선), 롱/숏, 배수, 넣을 돈, 열린 포지션

const MAX_MOVE := 500000000.0
const FEE := 0.0005

var arg := "":
	set(v):
		arg = v
		view_arg = v
var side := "long"
var lev := 5
var part := 10  # 가진 돈의 몇 %. 0이면 직접 입력한 돈을 쓴다
var typed := 0
var picking := false
var _chip_x := 0


## 종가 선. 가로 점선으로 진입가와 청산가를 보여 준다.
class Chart extends Control:
	var vals := PackedFloat32Array()
	var marks: Array = []  # [값, 글자, 색]
	var tone := Color.WHITE

	func _draw() -> void:
		if vals.size() < 2:
			return
		var lo := vals[0]
		var hi := vals[0]
		for v in vals:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		var span := maxf(hi - lo, hi * 0.002)
		var inside: Array = []
		for m in marks:  # 너무 먼 선까지 넣으면 가격이 일자로 눌린다
			if m[0] > lo - span * 2.0 and m[0] < hi + span * 2.0:
				inside.append(m)
				lo = minf(lo, m[0])
				hi = maxf(hi, m[0])
		span = maxf(hi - lo, hi * 0.002)
		lo -= span * 0.12
		hi += span * 0.12
		var y := func(v: float) -> float: return size.y * (1.0 - (v - lo) / (hi - lo))
		var pts := PackedVector2Array()
		for i in vals.size():
			pts.append(Vector2((size.x - 14.0) * i / (vals.size() - 1), y.call(vals[i])))
		var poly := pts.duplicate()
		poly.append(Vector2(pts[pts.size() - 1].x, size.y))
		poly.append(Vector2(0, size.y))
		draw_colored_polygon(poly, Color(tone, 0.13))
		draw_polyline(pts, tone, 4.0, true)
		draw_circle(pts[pts.size() - 1], 8.0, tone)
		var used: Array = []
		for m in inside:
			var h: float = y.call(m[0])
			draw_dashed_line(Vector2(0, h), Vector2(size.x, h), m[2], 3.0, 14.0)
			var ty := h - 10.0 if h > 46.0 else h + 34.0
			for u in used:
				if absf(u - ty) < 34.0:
					ty = h + 34.0
			used.append(ty)
			_label(ty, m[1], m[2])
		for m in marks:  # 차트 밖에 있는 선은 위나 아래 끝에 글자로만 알린다
			if not m in inside:
				_label(32.0 if m[0] > hi else size.y - 10.0, "%s %s" % [m[1], "↑" if m[0] > hi else "↓"], m[2])

	func _label(y: float, s: String, col: Color) -> void:
		draw_string_outline(K.font("b"), Vector2(0, y), s, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6.0, 27, 10, K.DARK)
		draw_string(K.font("b"), Vector2(0, y), s, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6.0, 27, col)


func _init() -> void:
	view_name = "futures"


func _ready() -> void:
	super._ready()
	if arg != "":
		g.set_focus(arg)


func _extra_sig() -> String:
	return str(g.focus_data()) + str(g.me().get("free", 0)) + str(g.market().size())


func _pick(id: String) -> void:
	arg = id
	picking = false
	g.set_view(view_name, view_arg)
	g.set_focus(id)
	redraw()


func _items() -> Array:
	return g.market().filter(func(m): return str(m.get("sector", "")) != "user")


func _money() -> int:
	if part == 0:
		return typed
	var free := maxf(0.0, float(g.me().get("free", 0)))
	var m := minf(free * part / 100.0, free / (1.0 + lev * FEE))
	return int(floorf(minf(m, MAX_MOVE / lev) / 10000.0) * 10000.0)


func build(d: Dictionary) -> void:
	var items := _items()
	if arg == "":
		for m in items:
			if m["kind"] == "coin":
				_pick.call_deferred(str(m["id"]))
				break
		K.text(root, "종목을 불러오는 중", 32, K.DIM)
		return
	if picking:
		_picker(items)
		return
	K.title(root, "선물", "종목마다 하나씩", K.SOFT, "ji_time")
	_chips(items)
	var f: Dictionary = g.focus_data()
	var mine := {}
	for p in d.get("list", []):
		if str(p["cid"]) == arg:
			mine = p
	if str(f.get("id", "")) != arg:
		K.text(root, "시세를 불러오는 중", 32, K.DIM)
	else:
		_price(f, d, mine)
		if mine.is_empty():
			_order(f, d)
		else:
			K.text(root, "이 종목에는 이미 포지션이 있어요. 정리하면 다시 열 수 있어요.", 30, K.ORANGE, "r", true)
	var ps: Array = d.get("list", [])
	K.section(root, "열린 포지션", "%d개" % ps.size())
	if ps.is_empty():
		K.text(root, "아직 열어 둔 포지션이 없어요.", 31, K.DIM)
	for p in ps:
		_position(p, d)


func _chips(items: Array) -> void:
	var r := K.row(root, 10)
	var list: Array = []
	var seen := false
	for m in items:
		if m["kind"] == "coin":
			list.append([m["id"], m["name"]])
			seen = seen or m["id"] == arg
	if not seen:
		for m in items:
			if m["id"] == arg:
				list.push_front([m["id"], m["name"]])
	var s := K.chips(r, list, arg, _pick)
	s.get_h_scroll_bar().value_changed.connect(func(v): _chip_x = int(v))
	var x := _chip_x
	s.ready.connect(func(): s.set_deferred("scroll_horizontal", x))
	K.btn(r, "전 종목", func():
		picking = true
		scroll.scroll_vertical = 0
		redraw(), "dark", false, 30, 92)


func _picker(items: Array) -> void:
	K.title(root, "종목 고르기", "%d개" % items.size())
	K.btn(root, "닫기", func():
		picking = false
		redraw(), "dark", false, 32, 92)
	for k in [["coin", "코인"], ["stock", "주식"]]:
		K.section(root, k[1])
		var gr := K.grid(root, 3)
		for m in items:
			if m["kind"] != k[0]:
				continue
			var c := K.card_btn(gr, _pick.bind(str(m["id"])), "jb_card_gold" if m["id"] == arg else "jb_card", 0, Vector4(22, 12, 22, 16))
			K.cut(c, m["name"], 30, K.WHITE, "b")
			K.text(c, K.comma(m["last"]), 28, K.SOFT)
			K.text(c, K.pct(m["last"], m["ref"]), 27, K.tone(float(m["last"]) - float(m["ref"])), "b")


func _price(f: Dictionary, d: Dictionary, mine: Dictionary) -> void:
	var last := float(f.get("last", 0))
	var ref := float(f.get("ref", 0))
	var r := K.row(root)
	var v := K.col(r, 0)
	K.text(v, "%s 선물" % f.get("name", ""), 36, K.WHITE, "b")
	K.text(v, K.won(last), 62, K.tone(last - ref, K.WHITE), "k")
	var cs: Array = f.get("candles", [])
	var move := "오늘 " + K.pct(last, ref)
	if not cs.is_empty():
		var old: Array = []
		for c in cs:
			if float(c[0]) >= float(cs[cs.size() - 1][0]) - 3600.0:
				old = c
				break
		if float(cs[0][0]) <= float(cs[cs.size() - 1][0]) - 3600.0:
			move += " · 1시간 " + K.pct(last, float(old[1]))
	K.text(v, move, 29, K.tone(last - ref), "b")
	var v2 := K.col(r, 2)
	v2.size_flags_horizontal = Control.SIZE_SHRINK_END
	v2.size_flags_vertical = Control.SIZE_SHRINK_END
	v2.custom_minimum_size = Vector2(380, 0)
	var cr: Dictionary = d.get("crowd") if d.get("crowd") is Dictionary else {}
	var lo := float(cr.get("long", 0))
	var sh := float(cr.get("short", 0))
	K.kv(v2, "롱 / 숏", "%d : %d" % [roundi(lo * 100.0 / (lo + sh)), 100 - roundi(lo * 100.0 / (lo + sh))] if lo + sh > 0 else "아직 없음", K.WHITE, 28)
	K.kv(v2, "열린 금액", K.short(lo + sh), K.WHITE, 28)
	K.kv(v2, "수수료", "0.05%", K.WHITE, 28)
	var box := K.card(root, "jb_inset", 0, Vector4(16, 16, 16, 16))
	var ch := Chart.new()
	ch.custom_minimum_size = Vector2(0, 380)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in cs:
		ch.vals.append(float(c[4]))
	ch.vals.append(last)
	ch.tone = K.tone(last - ref)
	if not mine.is_empty():
		var sn := "롱" if int(mine["side"]) == 1 else "숏"
		ch.marks = [[float(mine["entry"]), "내 진입가 %s (%s)" % [K.comma(mine["entry"]), sn], K.GOLD], [float(mine["liq"]), "청산가 %s" % K.comma(mine["liq"]), K.ORANGE]]
	box.add_child(ch)
	if ch.vals.size() < 3:
		K.text(box, "아직 기록이 짧아요.", 28, K.DIM)


func _order(f: Dictionary, d: Dictionary) -> void:
	var m := _money()
	var c := K.card(root, "jb_card", 14)
	var r := K.row(c)
	for o in [["long", "상승 (롱)", "red"], ["short", "하락 (숏)", "blue"]]:
		K.btn(r, o[1], func():
			side = o[0]
			redraw(), o[2] if side == o[0] else "dark", true, 38)
	_choice(c, "배수", [[2, "2배"], [5, "5배"], [10, "10배"], [20, "20배"]], lev, func(v):
		lev = v
		redraw())
	_choice(c, "넣을 돈", [[10, "10%"], [25, "25%"], [50, "50%"], [0, "직접"]], part, func(v):
		if v == 0:
			_type_money()
		else:
			part = v
			redraw())
	var gr := K.grid(c, 3)
	K.tile(gr, "증거금", K.short(m), K.WHITE, 32)
	K.tile(gr, "움직이는 금액", K.short(float(m) * lev), K.WHITE, 32)
	var away := float(d.get("liq_at", 90)) / lev
	K.tile(gr, "강제 청산", "%s%.1f%% %s" % ["-" if side == "long" else "+", away, "내리면" if side == "long" else "오르면"], K.ORANGE, 30)
	var last := float(f.get("last", 0))
	K.text(c, "청산 예상가 %s원 · 수수료 %s · 쓸 수 있는 돈 %s" % [K.comma(last * (1.0 - (1.0 if side == "long" else -1.0) * away / 100.0)), K.short(float(m) * lev * FEE), K.short(maxf(0.0, float(g.me().get("free", 0))))], 27, K.DIM, "r", true)
	var why := ""
	if m < 10000:
		why = "1만원부터 넣을 수 있어요"
	elif float(m) * lev > MAX_MOVE:
		why = "움직이는 금액은 5억원까지예요"
	var b := K.btn(c, why if why != "" else "%s %d배 열기" % ["롱" if side == "long" else "숏", lev], func():
		await act("fut", {"cid": arg, "side": side, "lev": lev, "margin": m}), "red" if side == "long" else "blue", true, 42, 128)
	b.disabled = why != ""


func _choice(parent: Node, name_: String, opts: Array, cur: int, cb: Callable) -> void:
	var r := K.row(parent, 10)
	K.text(r, name_, 31, K.SOFT).custom_minimum_size = Vector2(130, 0)
	for o in opts:
		K.btn(r, o[1], func(): cb.call(o[0]), "gold" if o[0] == cur else "dark", true, 31, 92)


func _type_money() -> void:
	var a := await ask("증거금", [{"label": "넣을 돈(원)", "value": str(maxi(10000, _money())), "type": "num"}], "정하기")
	if a.size() == 1:
		typed = int(a[0])
		part = 0
		redraw()


func _position(p: Dictionary, d: Dictionary) -> void:
	var pnl := float(p["pnl"])
	var margin := float(p["margin"])
	var up := int(p["side"]) == 1
	# 잃은 돈이 증거금의 liq_at%에 닿으면 청산된다
	var room := clampf(1.0 + minf(pnl, 0.0) / (margin * float(d.get("liq_at", 90)) / 100.0), 0.0, 1.0)
	var bad := room < 0.3
	var c := K.card(root, "jb_card_red" if bad else "jb_card", 10)
	var r := K.row(c)
	K.text(r, p["name"], 36, K.WHITE, "b")
	K.text(r, "%s %d배" % ["롱" if up else "숏", int(p["lev"])], 34, K.RED if up else K.BLUE, "b")
	K.push(r)
	K.text(r, "%s%s (%s%.1f%%)" % ["+" if pnl > 0 else "", K.short(pnl), "+" if pnl > 0 else "", pnl * 100.0 / margin], 34, K.tone(pnl), "b")
	K.gauge(c, room, "jb_bar_red" if bad else "jb_bar_green")
	K.text(c, "증거금 %s · 진입 %s → 지금 %s · 청산 %s" % [K.short(margin), K.comma(p["entry"]), K.comma(p["last"]), K.comma(p["liq"])], 27, K.DIM, "r", true)
	var r2 := K.row(c)
	var gap_pct := absf(float(p["last"]) - float(p["liq"])) * 100.0 / maxf(1.0, float(p["last"]))
	K.text(r2, "청산 임박 · %.1f%% 더 %s 정리돼요" % [gap_pct, "내리면" if up else "오르면"] if bad else "청산까지 여유 %d%%" % roundi(room * 100.0), 30, K.ORANGE if bad else K.SOFT, "b", true)
	if str(p["cid"]) != arg:
		K.btn(r2, "차트", _pick.bind(str(p["cid"])), "dark", false, 32, 96)
	K.btn(r2, "정리하기", func(): await act("fut", {"act": "close", "id": int(p["id"])}), "gold", false, 34, 96)
