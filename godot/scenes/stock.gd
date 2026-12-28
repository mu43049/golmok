extends Control
## 증권 화면: 새벽상회 현재가, 호가창, 수량·가격 입력, 매수·매도·신용 2배·공매도.

const UI = preload("res://ui/ui.gd")

const COMPANY := "saebyeok"
const ROW_H := 74.0
const BOOK_POS := Vector2(70, 600)
const BOOK_SIZE := Vector2(940, 690)
const TICK := 10

var g: Node
var name_label: Label
var price_label: Label
var hold_label: Label
var book_rows: Control
var qty_label: Label
var limit_label: Label
var msg_label: Label
var qty := 10
var limit_price := 0


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_street_night")
	# 게임 속 스마트폰 틀과 크림색 화면
	UI.panel(self, "ui_phone_frame", Vector2(10, 180), Vector2(1060, 1560), 64)
	UI.panel(self, "ui_panel_cream", Vector2(40, 300), Vector2(1000, 1420), 48)

	name_label = UI.label(self, "새벽상회", Vector2(70, 320), Vector2(380, 110), 64, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	price_label = UI.label(self, "-", Vector2(440, 310), Vector2(560, 130), 96, UI.RED, HORIZONTAL_ALIGNMENT_RIGHT)
	hold_label = UI.label(self, "", Vector2(70, 440), Vector2(940, 60), 36, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)

	UI.label(self, "매도 잔량", Vector2(BOOK_POS.x, 520), Vector2(300, 60), 32, UI.NAVY)
	UI.label(self, "호가", Vector2(BOOK_POS.x + 320, 520), Vector2(300, 60), 32, UI.NAVY)
	UI.label(self, "매수 잔량", Vector2(BOOK_POS.x + 640, 520), Vector2(300, 60), 32, UI.NAVY)
	UI.panel(self, "ui_panel_dark", BOOK_POS - Vector2(10, 10), BOOK_SIZE + Vector2(20, 20), 48)
	book_rows = Control.new()
	book_rows.position = BOOK_POS
	book_rows.size = BOOK_SIZE
	add_child(book_rows)

	# 가격·수량 조절
	UI.label(self, "가격", Vector2(70, 1310), Vector2(120, 100), 40, UI.NAVY)
	_stepper(Vector2(190, 1310), func(): _set_price(limit_price - TICK), func(): _set_price(limit_price + TICK))
	limit_label = UI.label(self, "0원", Vector2(290, 1310), Vector2(180, 100), 44, UI.NAVY)
	UI.label(self, "수량", Vector2(580, 1310), Vector2(120, 100), 40, UI.NAVY)
	_stepper(Vector2(700, 1310), func(): _set_qty(qty - 10), func(): _set_qty(qty + 10))
	qty_label = UI.label(self, "10주", Vector2(800, 1310), Vector2(110, 100), 44, UI.NAVY)

	msg_label = UI.label(self, "호가를 누르면 그 가격이 입력됩니다", Vector2(70, 1420), Vector2(940, 110), 36, UI.NAVY)

	var y := 1545.0
	var w := 226.0
	UI.button(self, "ui_btn_red", "매수", Vector2(60, y), Vector2(w, 150), 52).pressed.connect(_order.bind("buy", "cash"))
	UI.button(self, "ui_btn_blue", "매도", Vector2(60 + (w + 18), y), Vector2(w, 150), 52).pressed.connect(_order.bind("sell", "cash"))
	UI.button(self, "ui_btn_orange", "신용 2배", Vector2(60 + (w + 18) * 2, y), Vector2(w, 150), 44).pressed.connect(_order.bind("buy", "margin"))
	UI.button(self, "ui_btn_gray", "공매도", Vector2(60 + (w + 18) * 3, y), Vector2(w, 150), 48).pressed.connect(_order.bind("sell", "short"))

	if g != null and g.has_signal("changed"):
		g.changed.connect(_refresh)
	_refresh()


## [-] [값] [+] 조절 버튼 한 쌍. 값 글자는 호출한 쪽에서 가운데에 놓는다.
func _stepper(pos: Vector2, on_minus: Callable, on_plus: Callable) -> void:
	UI.button(self, "ui_btn_gray", "-", pos, Vector2(96, 100), 56).pressed.connect(on_minus)
	UI.button(self, "ui_btn_gray", "+", pos + Vector2(280 if pos.x < 500 else 210, 0), Vector2(96, 100), 56).pressed.connect(on_plus)


func _set_price(p: int) -> void:
	limit_price = maxi(TICK, p)
	limit_label.text = UI.won(limit_price)


func _set_qty(q: int) -> void:
	qty = clampi(q, 10, 10000)
	qty_label.text = "%d주" % qty


func _refresh() -> void:
	if g == null:
		msg_label.text = "서버에 연결되지 않았습니다"
		return
	var c: Dictionary = g.company(COMPANY)
	var book: Dictionary = g.order_book(COMPANY)
	var last := int(book.get("last", c.get("last_price", 0)))
	name_label.text = str(c.get("name", "새벽상회"))
	price_label.text = UI.won(last)
	if limit_price <= 0:
		_set_price(last)

	var me: Dictionary = g.me()
	var mine := 0
	var sh = me.get("shares", {})
	if sh is Dictionary:
		mine = int(sh.get(COMPANY, 0))
	hold_label.text = "내 보유 %s주   평가 %s   현금 %s" % [UI.comma(mine), UI.won(mine * last), UI.won(int(me.get("cash", 0)))]

	UI.clear(book_rows)
	var asks: Array = book.get("asks", [])
	var bids: Array = book.get("bids", [])
	# 매도 호가는 싼 순으로 4개를 골라 비싼 것이 위로 오게 놓는다.
	var a := asks.duplicate()
	a.sort_custom(func(x, y2): return int(x.get("price", 0)) < int(y2.get("price", 0)))
	a = a.slice(0, 4)
	a.reverse()
	var b := bids.duplicate()
	b.sort_custom(func(x, y2): return int(x.get("price", 0)) > int(y2.get("price", 0)))
	b = b.slice(0, 4)
	var row := 0
	for i in 4 - a.size():
		row += 1
	for e in a:
		_book_row(row, int(e.get("price", 0)), int(e.get("qty", 0)), true)
		row += 1
	_last_row(4, last)
	row = 5
	for e in b:
		_book_row(row, int(e.get("price", 0)), int(e.get("qty", 0)), false)
		row += 1


func _book_row(row: int, price: int, amount: int, is_ask: bool) -> void:
	var y := row * ROW_H + 8
	var hit := TextureButton.new()
	hit.position = Vector2(0, y)
	hit.size = Vector2(BOOK_SIZE.x, ROW_H)
	hit.ignore_texture_size = true
	book_rows.add_child(hit)
	hit.pressed.connect(_set_price.bind(price))
	# 한국식 표기: 매도 잔량은 파랑(왼쪽), 매수 잔량은 빨강(오른쪽)
	var col := UI.BLUE if is_ask else UI.RED
	UI.label(hit, UI.comma(price), Vector2(320, 0), Vector2(300, ROW_H), 46, col)
	if is_ask:
		UI.label(hit, UI.comma(amount), Vector2(20, 0), Vector2(280, ROW_H), 42, col, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		UI.label(hit, UI.comma(amount), Vector2(640, 0), Vector2(280, ROW_H), 42, col, HORIZONTAL_ALIGNMENT_LEFT)


func _last_row(row: int, last: int) -> void:
	var y := row * ROW_H + 8
	UI.panel(book_rows, "ui_panel_cream", Vector2(10, y + 4), Vector2(BOOK_SIZE.x - 20, ROW_H - 8), 24)
	UI.label(book_rows, UI.comma(last), Vector2(320, y), Vector2(300, ROW_H), 48, UI.NAVY)
	UI.label(book_rows, "현재가", Vector2(20, y), Vector2(280, ROW_H), 34, UI.NAVY, HORIZONTAL_ALIGNMENT_RIGHT)


func _order(side: String, mode: String) -> void:
	if g == null:
		return
	var me: Dictionary = g.me()
	var res: Dictionary = g.place_order(me.get("id", ""), COMPANY, side, limit_price, qty, mode)
	var ok := bool(res.get("ok", false))
	var text := str(res.get("msg", ""))
	if text == "":
		var kind := {"buy_cash": "매수", "sell_cash": "매도", "buy_margin": "신용 매수", "sell_short": "공매도"}
		text = "%s %s" % [kind.get(side + "_" + mode, "주문"), "접수됨" if ok else "실패"]
	var fills: Array = res.get("fills", [])
	if ok and not fills.is_empty():
		text += " (체결 %d건)" % fills.size()
	msg_label.text = text
	msg_label.add_theme_color_override("font_color", UI.NAVY if ok else UI.RED)
	_refresh()
