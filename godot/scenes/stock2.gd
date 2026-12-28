extends "res://ui/page.gd"
## 종목 상세: 봉 차트, 호가 10단, 실시간 체결, 내 잔고, 주문. 값은 g.focus_data()에서 1초마다 온다.

const Candles = preload("res://ui/candles.gd")

var arg := "":
	set(v):
		arg = v
var chart: Control
var labels := {}
var book: Array = []
var ticks: Array = []
var built := false
var mode := "limit"  # limit 지정가, market 시장가, margin 신용 2배, short 공매도
var price := 0
var qty := 10
var tf := 1
var order_box: VBoxContainer
var _osig := ""


func _ready() -> void:
	super()
	K.clear(root)
	g.set_focus(arg)
	_on_data()


func _on_data() -> void:
	var f: Dictionary = g.focus_data()
	if f.is_empty() or str(f.get("id")) != arg:
		return
	last = f
	if not built:
		_dirty = true
	else:
		_update()


func _lab(k: String, l: Label) -> Label:
	labels[k] = l
	return l


func build(f: Dictionary) -> void:
	built = true
	labels.clear()
	book.clear()
	ticks.clear()
	if price == 0:
		price = int(f["last"])
	var h := K.row(root)
	K.btn(h, "← 목록", go.bind("back"), "dark", false, 30, 88)
	K.push(h)
	if f.get("ceo") != null:
		K.btn(h, "대표 %s" % f["ceo"], go.bind("meeting:" + arg), "dark", false, 30, 88)
	if g.focus_data().get("kind", "stock") != "coin":
		K.btn(h, "공개매수", go.bind("tender:" + arg), "dark", false, 30, 88)
	K.btn(h, "선물", go.bind("futures:" + arg), "dark", false, 30, 88)
	var t := K.row(root)
	var v := K.col(t, -6)
	K.text(v, f["name"], 40, K.WHITE, "b")
	_lab("last", K.text(v, "", 80, K.WHITE, "k"))
	_lab("chg", K.text(v, "", 34, K.WHITE, "b"))
	var s := K.grid(t, 2, 6)
	s.size_flags_horizontal = Control.SIZE_SHRINK_END
	s.size_flags_vertical = Control.SIZE_SHRINK_END
	for k in [["high", "고가"], ["low", "저가"], ["volume", "거래량"], ["power", "체결강도"]]:
		K.text(s, k[1], 28, K.DIM).custom_minimum_size = Vector2(120, 0)
		_lab(k[0], K.text(s, "", 30, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)).custom_minimum_size = Vector2(150, 0)
	var tr := K.row(root, 10)
	for x in [[1, "1분"], [3, "3분"], [5, "5분"], [10, "10분"]]:
		var b := K.btn(tr, x[1], func():
			tf = x[0]
			redraw(), "gold" if tf == x[0] else "dark", false, 28, 84)
		b.custom_minimum_size.x = 130
	K.push(tr)
	K.text(tr, "5평균", 27, K.GOLD, "b")
	K.text(tr, "20평균", 27, K.PURPLE, "b")
	var cb := K.card(root, "jb_inset", 0, Vector4(14, 10, 10, 10))
	chart = Candles.new()
	chart.custom_minimum_size = Vector2(0, 560)
	chart.set("group", tf)
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cb.add_child(chart)
	var m := K.row(root, 12)
	var bk := K.card(m, "jb_inset", 0, Vector4(16, 12, 16, 12))
	var hd := K.row(bk, 0)
	for x in ["팔 물량", "가격", "살 물량"]:
		var l := K.text(hd, x, 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in 10:
		_book_row(bk, i)
	var tk := K.card(m, "jb_inset", 0, Vector4(18, 12, 18, 12))
	var tp := tk.get_parent() as Control
	tp.size_flags_horizontal = Control.SIZE_FILL
	tp.custom_minimum_size = Vector2(300, 0)
	K.text(tk, "실시간 체결", 26, K.DIM)
	for i in 8:
		var r := K.row(tk, 0)
		r.custom_minimum_size = Vector2(0, 62)
		var a := K.text(r, "", 30, K.WHITE, "b")
		K.push(r)
		ticks.append([a, K.text(r, "", 28, K.WHITE)])
	var pc := K.card(root, "jb_card", 4)
	_lab("hold", K.text(pc, "", 32, K.WHITE, "b", true))
	_lab("warn", K.text(pc, "", 30, K.RED, "b", true))
	order_box = K.col(foot, 10)
	K.gap(foot, 12)
	_osig = ""
	_order()
	_update()


func _book_row(p: Node, i: int) -> void:
	var c := Button.new()
	c.flat = true
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.custom_minimum_size = Vector2(0, 54)
	for s in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		c.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	p.add_child(c)
	var bar := ColorRect.new() # 잔량 막대는 데이터 표시
	bar.color = Color("24406e") if i < 5 else Color("6e2630")
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bar)
	var pl := K.text(c, "", 33, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	pl.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ql := K.text(c, "", 28, K.SOFT, "r", false, HORIZONTAL_ALIGNMENT_LEFT if i >= 5 else HORIZONTAL_ALIGNMENT_RIGHT)
	ql.anchor_bottom = 1.0
	c.pressed.connect(func():
		if pl.text != "":
			price = int(pl.get_meta("v", 0))
			if mode == "market":
				mode = "limit"
			_order())
	book.append([c, bar, pl, ql])


func _update() -> void:
	var f := last
	var lp := int(f["last"])
	var df := lp - int(f["ref"])
	var col := K.tone(df)
	labels["last"].text = K.comma(lp)
	labels["last"].add_theme_color_override("font_color", col)
	labels["chg"].text = "%s %s (%s)" % ["▲" if df > 0 else ("▼" if df < 0 else "-"), K.comma(absi(df)), K.pct(lp, f["ref"])]
	labels["chg"].add_theme_color_override("font_color", col)
	labels["high"].text = K.comma(f["high"])
	labels["high"].add_theme_color_override("font_color", K.RED)
	labels["low"].text = K.comma(f["low"])
	labels["low"].add_theme_color_override("font_color", K.BLUE)
	labels["volume"].text = K.comma(f["volume"])
	var up := 0.0
	var dn := 0.0
	var tr: Array = f.get("trades", [])
	for i in ticks.size():
		var a: Label = ticks[i][0]
		var b: Label = ticks[i][1]
		if i < tr.size():
			var c := K.RED if bool(tr[i]["up"]) else K.BLUE
			a.text = K.comma(tr[i]["price"])
			b.text = K.comma(tr[i]["qty"])
			a.add_theme_color_override("font_color", c)
			b.add_theme_color_override("font_color", c)
			if bool(tr[i]["up"]):
				up += float(tr[i]["qty"])
			else:
				dn += float(tr[i]["qty"])
		else:
			a.text = ""
			b.text = ""
	labels["power"].text = "%d%%" % int(minf(999.0, up * 100.0 / maxf(1.0, dn)))
	labels["power"].add_theme_color_override("font_color", K.tone(up - dn))
	var pos: Dictionary = g.pos()
	chart.set_data(f.get("candles", []), lp)
	var asks: Array = f.get("asks", [])
	var bids: Array = f.get("bids", [])
	var mx := 1.0
	for x in asks + bids:
		mx = maxf(mx, float(x["qty"]))
	for i in 10:
		var r: Array = book[i]
		var e: Variant = null
		if i < 5 and 4 - i < asks.size():
			e = asks[4 - i]
		elif i >= 5 and i - 5 < bids.size():
			e = bids[i - 5]
		var bar: ColorRect = r[1]
		var pl: Label = r[2]
		var ql: Label = r[3]
		bar.visible = e != null
		pl.text = K.comma(e["price"]) if e != null else ""
		ql.text = K.comma(e["qty"]) if e != null else ""
		if e == null:
			continue
		pl.set_meta("v", int(e["price"]))
		pl.add_theme_color_override("font_color", K.tone(int(e["price"]) - int(f["ref"]), K.WHITE))
		var w := (r[0] as Control).size.x
		var side := w / 2.0 - 90.0
		var bw := side * 0.62 * float(e["qty"]) / mx
		bar.size = Vector2(maxf(4.0, bw), 34)
		bar.position = Vector2(side - bar.size.x if i < 5 else w - side, 10)
		ql.size = Vector2(120, 54)
		ql.position = Vector2(side - bar.size.x - 130 if i < 5 else w - side + bar.size.x + 10, 0)
	var q := int(pos.get("qty", 0))
	var sh := int(pos.get("short_qty", 0))
	var ln := int(pos.get("loan", 0))
	if sh > 0:
		labels["hold"].text = "공매도 %s주 갚아야 해요 (지금 값 %s)" % [K.comma(sh), K.short(sh * lp)]
	elif q > 0:
		labels["hold"].text = "보유 %s주, 평가 %s%s" % [K.comma(q), K.short(q * lp), ", 빌린 돈 %s" % K.short(ln) if ln > 0 else ""]
	else:
		labels["hold"].text = "아직 안 샀어요. 쓸 수 있는 돈 %s" % K.short(g.me().get("free", 0))
	labels["warn"].text = "담보가 모자라요. 12시간 안에 채우지 않으면 강제로 정리돼요." if bool(pos.get("called", false)) else ""
	labels["warn"].visible = labels["warn"].text != ""
	var os := str(g.orders()) + str(q) + str(sh)
	if os != _osig:
		_osig = os
		_order()


func _step() -> int:
	return int(last.get("tick", 1))


func _order() -> void:
	if order_box == null or not is_instance_valid(order_box):
		return
	K.clear(order_box)
	var os: Array = g.orders()
	if not os.is_empty():
		var r := K.row(order_box)
		var n := 0
		for o in os:
			n += int(o["qty"])
		K.text(r, "걸어 둔 주문 %d건, %s주" % [os.size(), K.comma(n)], 30, K.ORANGE, "b")
		K.push(r)
		K.btn(r, "모두 취소", func():
			var d: Dictionary = await g.cancel_orders(arg)
			toast.emit(str(d.get("msg", "")), bool(d.get("ok", false))), "dark", false, 29, 84)
	K.tabs(order_box, [["limit", "지정가"], ["market", "시장가"], ["margin", "신용 2배"], ["short", "공매도"]], mode, func(m):
		mode = m
		_order(), 92)
	var t := _step()
	if mode != "market":
		var r := K.row(order_box)
		K.text(r, "가격", 32, K.DIM)
		K.push(r)
		K.stepper(r, price, t, 2000000000, t, func(x): return K.comma(x), func(x):
			price = int(x)
			_order())
	var r2 := K.row(order_box)
	K.text(r2, "수량", 32, K.DIM)
	K.push(r2)
	for p in [10, 50, 100]:
		K.btn(r2, "최대" if p == 100 else "%d%%" % p, func():
			qty = _max_qty(p)
			_order(), "dark", false, 28, 92)
	K.btn(r2, K.comma(qty), func():
		var a := await ask("몇 주?", [{"label": "수량", "value": str(qty), "type": "num"}])
		if a.size() == 1:
			qty = clampi(int(a[0]), 1, 1000000)
			_order(), "dark", false, 34, 92).custom_minimum_size.x = 200
	K.text(order_box, "합계 %s" % K.won(float(_price("buy")) * qty) + (", 내 돈은 절반만" if mode == "margin" else (", 증거금 절반" if mode == "short" else "")), 29, K.SOFT, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	var b := K.row(order_box, 16)
	if mode == "margin":
		K.btn(b, "신용 매수", _send.bind("buy", "margin"), "red", true, 42, 124)
	elif mode == "short":
		K.btn(b, "공매도", _send.bind("sell", "short"), "blue", true, 42, 124)
	else:
		K.btn(b, "매도", _send.bind("sell", "cash"), "blue", true, 42, 124)
		K.btn(b, "매수", _send.bind("buy", "cash"), "red", true, 42, 124)


## 시장가는 호가창 맨 끝 가격으로 내서 바로 체결되게 한다
func _price(side: String) -> int:
	if mode != "market":
		return price
	var a: Array = last.get("asks" if side == "buy" else "bids", [])
	return int(a[-1]["price"]) if not a.is_empty() else int(last.get("last", 1))


func _max_qty(p: int) -> int:
	var q := int(g.pos().get("qty", 0))
	var free := float(g.me().get("free", 0)) * (2.0 if mode == "margin" or mode == "short" else 1.0)
	var can := int(free / maxf(1.0, _price("buy")))
	return maxi(1, (q if q > 0 and mode in ["limit", "market"] and can < q else can) * p / 100)


func _send(side: String, m: String) -> void:
	if _acting:
		return
	_acting = true
	var d: Dictionary = await g.place_order(arg, side, _price(side), qty, m)
	_acting = false
	toast.emit(str(d.get("msg", "")), bool(d.get("ok", false)))
