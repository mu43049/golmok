extends Control
## 시장 화면. 목록(주식과 코인 전 종목)과 상세(차트, 호가창, 주문) 두 상태를 오간다.
## 값은 매초 바뀌므로 노드는 처음 한 번만 만들고 글자와 크기만 갱신한다.

const UI = preload("res://ui/ui.gd")

const LEVELS := 5
const ROW_H := 50.0
const BOOK_POS := Vector2(60, 784)
const BOOK_W := 960.0
const CHART_POS := Vector2(60, 370)
const CHART_SIZE := Vector2(960, 400)
const CHART_PAD := Vector2(24, 26)
const GREEN := Color("2e8b57")
const ROW := 104.0
const SECTORS := [["all", "전체"], ["mine", "내 종목"], ["up", "급등"], ["down", "급락"], ["food", "식품 유통"], ["logi", "물류"], ["tech", "기술"],
	["game", "게임"], ["build", "건설"], ["fin", "금융"], ["ent", "엔터"], ["auto", "자동차"], ["bio", "바이오"], ["energy", "에너지"], ["coin", "코인"]]

var g: Node
var detail := false
var busy := false

# 목록
var list_root: Control
var list_rows: VBoxContainer
var list_scroll: ScrollContainer
var count_label: Label
var chips := {}
var sector := "all"
var list_ids := PackedStringArray()
var list_cells := {}   # id -> {price: Label, pct: Label}
var list_last := {}    # id -> 직전 현재가

# 상세
var detail_root: Control
var shown_id := ""
var shown_last := 0
var name_label: Label
var price_label: Label
var pct_label: Label
var stat_label: Label
var chart_line: Line2D
var ref_line: Line2D
var chart_note: Label
var chart_hi: Label
var chart_lo: Label
var book_rows: Array = []   # [{price: Label, qty: Label, bar: Control, hit: TextureButton, value: int}]
var trade_labels: Array = []
var hold_label: Label
var limit_label: Label
var qty_label: Label
var msg_label: Label
var cancel_btn: TextureButton
var qty := 10
var limit_price := 0
var tick := 10


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_stock_street").modulate = Color(0.6, 0.6, 0.75)
	_build_list()
	_build_detail()
	# 골목에서 가게를 눌러 들어오면 그 종목의 상세부터 연다.
	if bool(g.get("open_detail")):
		g.set("open_detail", false)
		detail = true
	else:
		g.set_focus("")
	_show()
	g.changed.connect(_refresh)
	_refresh()


func _show() -> void:
	list_root.visible = not detail
	detail_root.visible = detail


# ---------------------------------------------------------------- 목록

func _build_list() -> void:
	list_root = Control.new()
	list_root.size = Vector2(1080, 1920)
	list_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(list_root)
	UI.panel(list_root, "ui_panel_cream", Vector2(40, 200), Vector2(1000, 1510))
	UI.label(list_root, "시장", Vector2(80, 214), Vector2(300, 96), 64, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	count_label = UI.label(list_root, "24시간 열려 있어요", Vector2(380, 222), Vector2(620, 80), 36, GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	# 업종 고르기(옆으로 민다)
	var hs := ScrollContainer.new()
	hs.position = Vector2(60, 312)
	hs.size = Vector2(960, 96)
	hs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	list_root.add_child(hs)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hs.add_child(hb)
	for sc in SECTORS:
		var w := 70.0 + 38.0 * str(sc[1]).length()
		var b := TextureButton.new()
		b.custom_minimum_size = Vector2(w, 84)
		b.ignore_texture_size = true
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		hb.add_child(b)
		UI.panel(b, "ui_pill_dark", Vector2.ZERO, Vector2(w, 84))
		chips[sc[0]] = UI.label(b, sc[1], Vector2.ZERO, Vector2(w, 80), 36, UI.CREAM)
		b.pressed.connect(_pick_sector.bind(sc[0]))
	# 종목 줄(위아래로 민다)
	var vs := ScrollContainer.new()
	vs.position = Vector2(60, 416)
	vs.size = Vector2(960, 1276)
	vs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_root.add_child(vs)
	list_scroll = vs
	list_rows = VBoxContainer.new()
	list_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_rows.add_theme_constant_override("separation", 0)
	vs.add_child(list_rows)
	_pick_sector("all")


func _pick_sector(id: String) -> void:
	sector = id
	for k in chips:
		(chips[k] as Label).add_theme_color_override("font_color", UI.YELLOW if k == id else UI.CREAM)
	list_ids = PackedStringArray()
	if list_scroll != null:
		list_scroll.scroll_vertical = 0
	if g != null and not detail:
		_refresh_list()


func _one_line(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	return l


func _rate(e: Dictionary) -> float:
	return (int(e.get("last", 0)) - int(e.get("ref", 0))) / maxf(1.0, float(e.get("ref", 1)))


## 고른 업종에 맞는 종목만 추린다. 급등과 급락은 등락률 순으로 15개.
func _filtered(m: Array) -> Array:
	var out: Array = []
	if sector == "all":
		return m
	if sector == "up" or sector == "down":
		out = m.duplicate()
		if sector == "up":
			out.sort_custom(func(a, b): return _rate(a) > _rate(b))
		else:
			out.sort_custom(func(a, b): return _rate(a) < _rate(b))
		return out.slice(0, 15)
	var mine := {}
	if sector == "mine":
		for h in g.holdings():
			mine[str(h.get("id"))] = true
	for e in m:
		if sector == "mine":
			if mine.has(str(e.get("id"))):
				out.append(e)
		elif sector == "coin":
			if str(e.get("kind")) == "coin":
				out.append(e)
		elif str(e.get("sector")) == sector:
			out.append(e)
	return out


## 보여 줄 종목 구성이 바뀌었을 때만 줄을 새로 만든다.
func _rebuild_list(m: Array) -> void:
	UI.clear(list_rows)
	list_cells.clear()
	if m.is_empty():
		var l := Label.new()
		l.text = "가진 종목이 없어요" if sector == "mine" else "불러오는 중"
		l.add_theme_font_size_override("font_size", 44)
		l.add_theme_color_override("font_color", UI.NAVY)
		list_rows.add_child(l)
	for e in m:
		var id := str(e.get("id"))
		var b := TextureButton.new()
		b.custom_minimum_size = Vector2(940, ROW)
		b.ignore_texture_size = true
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		list_rows.add_child(b)
		b.pressed.connect(_open.bind(id))
		_one_line(UI.label(b, str(e.get("name")), Vector2(20, 0), Vector2(420, ROW), 48, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT))
		var pl := _one_line(UI.label(b, "", Vector2(400, 0), Vector2(330, ROW), 50, UI.NAVY, HORIZONTAL_ALIGNMENT_RIGHT))
		var cl := _one_line(UI.label(b, "", Vector2(736, 0), Vector2(200, ROW), 38, UI.NAVY, HORIZONTAL_ALIGNMENT_RIGHT))
		list_cells[id] = {"price": pl, "pct": cl}


func _refresh_list() -> void:
	var all: Array = g.market()
	count_label.text = "%d종목  24시간 열려 있어요" % all.size() if not all.is_empty() else "24시간 열려 있어요"
	var m := _filtered(all)
	var ids := PackedStringArray()
	for e in m:
		ids.append(str(e.get("id")))
	if ids != list_ids:
		list_ids = ids
		_rebuild_list(m)
	for e in m:
		var id := str(e.get("id"))
		if not list_cells.has(id):
			continue
		var last := int(e.get("last", 0))
		var ref := int(e.get("ref", 0))
		var c: Dictionary = list_cells[id]
		var col := UI.tone(last, ref)
		(c["price"] as Label).text = UI.comma(last)
		(c["price"] as Label).add_theme_color_override("font_color", col)
		(c["pct"] as Label).text = UI.pct(last, ref)
		(c["pct"] as Label).add_theme_color_override("font_color", col)
		var before := int(list_last.get(id, last))
		if before != last:
			UI.flash(c["price"], last > before)
			UI.flash(c["pct"], last > before)
		list_last[id] = last


func _open(id: String) -> void:
	detail = true
	limit_price = 0
	msg_label.text = "호가를 누르면 그 가격이 입력돼요"
	_show()
	if id != g.focus:
		shown_id = ""
		g.set_focus(id)
	else:
		_refresh()


func _back() -> void:
	detail = false
	_show()
	g.set_focus("")
	_refresh()


# ---------------------------------------------------------------- 상세

func _build_detail() -> void:
	var d := Control.new()
	d.size = Vector2(1080, 1920)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(d)
	detail_root = d
	UI.panel(d, "ui_panel_cream", Vector2(40, 190), Vector2(1000, 1530))
	UI.button(d, "ui_btn_gray", "", Vector2(60, 206), Vector2(96, 96), 40, "ic_back").pressed.connect(_back, CONNECT_DEFERRED)
	name_label = _one_line(UI.label(d, "", Vector2(172, 206), Vector2(390, 96), 56, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT))
	price_label = _one_line(UI.label(d, "", Vector2(520, 202), Vector2(490, 76), 66, UI.NAVY, HORIZONTAL_ALIGNMENT_RIGHT))
	pct_label = _one_line(UI.label(d, "", Vector2(540, 274), Vector2(470, 44), 38, UI.NAVY, HORIZONTAL_ALIGNMENT_RIGHT))
	stat_label = _one_line(UI.label(d, "", Vector2(70, 320), Vector2(940, 44), 30, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT))

	# 차트: 분봉 종가를 이은 선. 선과 색은 데이터 표시다.
	UI.panel(d, "ui_panel_dark", CHART_POS, CHART_SIZE)
	ref_line = Line2D.new()
	ref_line.width = 2.0
	ref_line.default_color = Color(1, 1, 1, 0.28)
	d.add_child(ref_line)
	chart_line = Line2D.new()
	chart_line.width = 5.0
	chart_line.joint_mode = Line2D.LINE_JOINT_ROUND
	chart_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	chart_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	chart_line.antialiased = true
	d.add_child(chart_line)
	chart_note = UI.label(d, "차트를 모으는 중", CHART_POS, CHART_SIZE, 40, UI.CREAM)
	chart_hi = _one_line(UI.label(d, "", CHART_POS + Vector2(20, 6), Vector2(300, 36), 28, UI.CREAM, HORIZONTAL_ALIGNMENT_LEFT))
	chart_lo = _one_line(UI.label(d, "", CHART_POS + Vector2(20, CHART_SIZE.y - 42), Vector2(300, 36), 26, UI.CREAM, HORIZONTAL_ALIGNMENT_LEFT))

	# 호가창: 위 다섯 줄은 매도(비싼 것이 위), 아래 다섯 줄은 매수. 줄을 누르면 그 가격이 입력된다.
	UI.panel(d, "ui_panel_dark", BOOK_POS, Vector2(BOOK_W, ROW_H * LEVELS * 2 + 20))
	for i in LEVELS * 2:
		var is_ask := i < LEVELS
		var y := BOOK_POS.y + 10 + i * ROW_H
		var bar := UI.panel(d, "ui_bar_no" if is_ask else "ui_bar_yes", Vector2(BOOK_POS.x + 330, y + 4), Vector2(8, ROW_H - 8))
		bar.modulate = Color(1, 1, 1, 0.42)
		bar.visible = false
		var col := UI.BLUE if is_ask else UI.RED
		var pl := _one_line(UI.label(d, "", Vector2(BOOK_POS.x + 330, y), Vector2(300, ROW_H), 42, col))
		var ql: Label
		if is_ask:
			ql = _one_line(UI.label(d, "", Vector2(BOOK_POS.x + 20, y), Vector2(296, ROW_H), 38, UI.CREAM, HORIZONTAL_ALIGNMENT_RIGHT))
		else:
			ql = _one_line(UI.label(d, "", Vector2(BOOK_POS.x + 644, y), Vector2(296, ROW_H), 38, UI.CREAM, HORIZONTAL_ALIGNMENT_LEFT))
		var hit := TextureButton.new()
		hit.position = Vector2(BOOK_POS.x, y)
		hit.size = Vector2(BOOK_W, ROW_H)
		hit.ignore_texture_size = true
		d.add_child(hit)
		hit.pressed.connect(_pick_row.bind(i))
		book_rows.append({"price": pl, "qty": ql, "bar": bar, "value": 0})

	UI.label(d, "체결", Vector2(70, 1310), Vector2(90, 46), 32, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	for i in 4:
		trade_labels.append(_one_line(UI.label(d, "", Vector2(160 + i * 212, 1310), Vector2(206, 46), 32, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)))
	hold_label = _one_line(UI.label(d, "", Vector2(70, 1356), Vector2(940, 46), 32, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT))

	# 가격과 수량 조절
	UI.label(d, "가격", Vector2(60, 1404), Vector2(100, 92), 38, UI.NAVY)
	UI.button(d, "ui_btn_gray", "-", Vector2(160, 1404), Vector2(92, 92), 52).pressed.connect(func(): _set_price(limit_price - tick))
	limit_label = _one_line(UI.label(d, "", Vector2(252, 1404), Vector2(196, 92), 42, UI.NAVY))
	UI.button(d, "ui_btn_gray", "+", Vector2(448, 1404), Vector2(92, 92), 52).pressed.connect(func(): _set_price(limit_price + tick))
	UI.label(d, "수량", Vector2(548, 1404), Vector2(100, 92), 38, UI.NAVY)
	UI.button(d, "ui_btn_gray", "-", Vector2(648, 1404), Vector2(92, 92), 52).pressed.connect(func(): _set_qty(qty - 10 if qty > 10 else 1))
	qty_label = _one_line(UI.label(d, "10", Vector2(740, 1404), Vector2(186, 92), 42, UI.NAVY))
	UI.button(d, "ui_btn_gray", "+", Vector2(926, 1404), Vector2(92, 92), 52).pressed.connect(func(): _set_qty(qty + 10 if qty >= 10 else 10))

	msg_label = UI.label(d, "호가를 누르면 그 가격이 입력돼요", Vector2(70, 1500), Vector2(940, 62), 32, UI.NAVY)
	cancel_btn = UI.button(d, "ui_btn_gray", "주문 취소", Vector2(770, 1498), Vector2(250, 66), 30)
	cancel_btn.pressed.connect(_cancel)
	cancel_btn.visible = false

	var y2 := 1566.0
	var w := 226.0
	UI.button(d, "ui_btn_red", "매수", Vector2(60, y2), Vector2(w, 130), 50).pressed.connect(_order.bind("buy", "cash"))
	UI.button(d, "ui_btn_blue", "매도", Vector2(60 + (w + 18), y2), Vector2(w, 130), 50).pressed.connect(_order.bind("sell", "cash"))
	UI.button(d, "ui_btn_orange", "신용 2배", Vector2(60 + (w + 18) * 2, y2), Vector2(w, 130), 42).pressed.connect(_order.bind("buy", "margin"))
	UI.button(d, "ui_btn_gray", "공매도", Vector2(60 + (w + 18) * 3, y2), Vector2(w, 130), 46).pressed.connect(_order.bind("sell", "short"))


func _set_price(p: int) -> void:
	limit_price = maxi(tick, p)
	limit_label.text = UI.won(limit_price)


func _set_qty(q: int) -> void:
	qty = clampi(q, 1, 10000)
	qty_label.text = UI.comma(qty)


func _pick_row(i: int) -> void:
	var v := int(book_rows[i]["value"])
	if v > 0:
		_set_price(v)


func _refresh() -> void:
	if not detail:
		_refresh_list()
		return
	var f: Dictionary = g.focus_data()
	if f.is_empty() or str(f.get("id")) != g.focus:
		if shown_id != g.focus:
			name_label.text = "불러오는 중"
		return
	var id := str(f.get("id"))
	var last := int(f.get("last", 0))
	var ref := int(f.get("ref", 0))
	tick = maxi(1, int(f.get("tick", 10)))
	if id != shown_id:
		shown_id = id
		shown_last = last
		limit_price = 0
	if limit_price <= 0:
		_set_price(last)

	var col := UI.tone(last, ref)
	name_label.text = str(f.get("name", ""))
	price_label.text = UI.won(last)
	price_label.add_theme_color_override("font_color", col)
	pct_label.text = "%s   %s%s" % [UI.pct(last, ref), "+" if last > ref else "", UI.comma(last - ref)]
	pct_label.add_theme_color_override("font_color", col)
	if last != shown_last:
		UI.flash(price_label, last > shown_last)
		shown_last = last
	stat_label.text = "고가 %s   저가 %s   거래량 %s" % [UI.comma(int(f.get("high", last))), UI.comma(int(f.get("low", last))), UI.comma(int(f.get("volume", 0)))]
	if str(f.get("kind")) == "stock" and f.get("ceo") != null:
		stat_label.text += "   대표 " + str(f.get("ceo"))

	_draw_chart(f, last, ref)
	_fill_book(f)

	var tr: Variant = f.get("trades")
	for i in trade_labels.size():
		var l: Label = trade_labels[i]
		if tr is Array and i < tr.size():
			var t: Dictionary = tr[i]
			l.text = "%s  %s" % [UI.comma(int(t.get("price", 0))), UI.comma(int(t.get("qty", 0)))]
			l.add_theme_color_override("font_color", UI.RED if bool(t.get("up", false)) else UI.BLUE)
		else:
			l.text = ""

	var p: Dictionary = g.pos()
	var called := bool(p.get("called", false))
	if called:
		hold_label.text = "담보가 모자라요. 12시간 안에 채우지 않으면 자동으로 정리돼요"
	else:
		var bits := PackedStringArray(["보유 " + UI.comma(int(p.get("qty", 0))), "쓸 수 있는 돈 " + UI.won(maxi(0, int(g.me().get("free", 0))))])
		if int(p.get("loan", 0)) > 0:
			bits.append("빚 " + UI.won(int(p["loan"])))
		if int(p.get("short_qty", 0)) > 0:
			bits.append("공매도 " + UI.comma(int(p["short_qty"])))
		hold_label.text = "   ".join(bits)
	hold_label.add_theme_color_override("font_color", UI.RED if called else UI.NAVY)

	var n: int = g.orders().size()
	cancel_btn.visible = n > 0
	(cancel_btn.get_node("Text") as Label).text = "주문 %d건 취소" % n
	msg_label.size.x = 690 if n > 0 else 940


func _draw_chart(f: Dictionary, last: int, ref: int) -> void:
	var vals: Array = []
	var cs: Variant = f.get("candles")
	if cs is Array:
		for c in cs:
			if c is Array and c.size() >= 5:
				vals.append(float(c[4]))
	vals.append(float(last))
	var ok := vals.size() >= 2
	chart_note.visible = not ok
	chart_line.visible = ok
	ref_line.visible = false
	chart_hi.text = ""
	chart_lo.text = ""
	if not ok:
		return
	var lo: float = vals.min()
	var hi: float = vals.max()
	if hi - lo < tick * 4.0:
		var mid := (hi + lo) / 2.0
		lo = mid - tick * 2.0
		hi = mid + tick * 2.0
	var area := CHART_SIZE - CHART_PAD * 2.0
	var origin := CHART_POS + CHART_PAD
	var pts := PackedVector2Array()
	for i in vals.size():
		var x := origin.x + area.x * i / float(vals.size() - 1)
		var y := origin.y + area.y * (1.0 - (float(vals[i]) - lo) / (hi - lo))
		pts.append(Vector2(x, y))
	chart_line.points = pts
	chart_line.default_color = UI.tone(last, ref, UI.YELLOW)
	chart_hi.text = UI.comma(int(round(hi)))
	chart_lo.text = UI.comma(int(round(lo)))
	if ref > lo and ref < hi:
		var ry := origin.y + area.y * (1.0 - (ref - lo) / (hi - lo))
		ref_line.points = PackedVector2Array([Vector2(origin.x, ry), Vector2(origin.x + area.x, ry)])
		ref_line.visible = true


func _fill_book(f: Dictionary) -> void:
	var asks: Array = f.get("asks", []) if f.get("asks") is Array else []
	var bids: Array = f.get("bids", []) if f.get("bids") is Array else []
	var most := 1
	for e in asks + bids:
		most = maxi(most, int(e.get("qty", 0)))
	for i in LEVELS * 2:
		var is_ask := i < LEVELS
		# 매도는 싼 순으로 오므로 아래 줄부터 채운다.
		var k := (LEVELS - 1 - i) if is_ask else (i - LEVELS)
		var src: Array = asks if is_ask else bids
		var row: Dictionary = book_rows[i]
		var bar: Control = row["bar"]
		if k < src.size():
			var e: Dictionary = src[k]
			var q := int(e.get("qty", 0))
			row["value"] = int(e.get("price", 0))
			(row["price"] as Label).text = UI.comma(int(e.get("price", 0)))
			(row["qty"] as Label).text = UI.comma(q)
			var w := maxf(6.0, 310.0 * q / float(most))
			bar.visible = true
			bar.size.x = w / bar.scale.x
			bar.position.x = (BOOK_POS.x + 330 - w) if is_ask else (BOOK_POS.x + 630)
		else:
			row["value"] = 0
			(row["price"] as Label).text = ""
			(row["qty"] as Label).text = ""
			bar.visible = false


func _order(side: String, mode: String) -> void:
	if busy or shown_id == "":
		return
	busy = true
	msg_label.text = "주문 넣는 중"
	msg_label.add_theme_color_override("font_color", UI.NAVY)
	var res: Dictionary = await g.place_order(shown_id, side, limit_price, qty, mode)
	busy = false
	if not is_inside_tree():
		return
	var ok := bool(res.get("ok", false))
	var text := str(res.get("msg", ""))
	if text == "":
		var kind := {"buy_cash": "매수", "sell_cash": "매도", "buy_margin": "신용 매수", "sell_short": "공매도"}
		text = "%s %s" % [kind.get(side + "_" + mode, "주문"), "접수됐어요" if ok else "실패했어요"]
	msg_label.text = text
	msg_label.add_theme_color_override("font_color", UI.NAVY if ok else UI.RED)


func _cancel() -> void:
	if busy or shown_id == "":
		return
	busy = true
	var res: Dictionary = await g.cancel_orders(shown_id)
	busy = false
	if is_inside_tree():
		msg_label.text = str(res.get("msg", ""))
		msg_label.add_theme_color_override("font_color", UI.NAVY)
