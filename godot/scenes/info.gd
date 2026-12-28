extends Control
## 지갑 화면: 종목별 보유와 빚, 순자산, 실시간 재산 순위.

const UI = preload("res://ui/ui.gd")

var g: Node
var list: Control


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_subway_exit").modulate = Color(0.55, 0.55, 0.7)
	UI.panel(self, "ui_panel_cream", Vector2(40, 200), Vector2(1000, 1510))
	list = Control.new()
	list.position = Vector2(80, 220)
	list.size = Vector2(920, 1450)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(list)
	g.changed.connect(_refresh)
	_refresh()


func _row(y: float, left: String, right: String, highlight: bool = false, col: Color = UI.NAVY) -> void:
	if highlight:
		UI.panel(list, "ui_pill_dark", Vector2(-16, y), Vector2(952, 88))
		col = UI.YELLOW
	UI.label(list, left, Vector2(16, y), Vector2(520, 88), 42, col, HORIZONTAL_ALIGNMENT_LEFT)
	UI.label(list, right, Vector2(480, y), Vector2(424, 88), 42, col, HORIZONTAL_ALIGNMENT_RIGHT)


func _refresh() -> void:
	UI.clear(list)
	var me: Dictionary = g.me()
	UI.label(list, str(me.get("name")) + "의 지갑", Vector2(0, 0), Vector2(640, 100), 60, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	UI.button(list, "ui_btn_gray", "나가기", Vector2(700, 6), Vector2(220, 92), 38).pressed.connect(func(): g.logout(), CONNECT_DEFERRED)
	var y := 104.0
	_row(y, "현금", UI.won(int(me.get("cash", 0))))
	y += 80
	# 종목별 보유. 빚과 공매도는 그 종목 바로 아래에 붙인다. 줄이 많으면 큰 것부터 여섯 줄.
	var hs: Array = g.holdings().duplicate()
	hs.sort_custom(func(a, b): return int(a.get("qty", 0)) * int(a.get("last", 0)) > int(b.get("qty", 0)) * int(b.get("last", 0)))
	var lines := 0
	for h in hs:
		var q := int(h.get("qty", 0))
		var last := int(h.get("last", 0))
		var loan := int(h.get("loan", 0))
		var sq := int(h.get("short_qty", 0))
		if q <= 0 and loan <= 0 and sq <= 0:
			continue
		if lines >= 6:
			break
		var nm := str(h.get("name", ""))
		if q > 0:
			_row(y, "%s %s" % [nm, UI.comma(q)], UI.won(q * last))
			y += 80
			lines += 1
		if loan > 0:
			_row(y, nm + " 신용 빚", "-" + UI.won(loan), false, UI.RED)
			y += 80
			lines += 1
		if sq > 0:
			_row(y, "%s 갚을 주식 %s" % [nm, UI.comma(sq)], "-" + UI.won(sq * last), false, UI.RED)
			y += 80
			lines += 1
	if lines == 0:
		_row(y, "가진 주식과 코인이 없어요", "")
		y += 80
	_row(y, "내 순자산", UI.won(int(me.get("net_worth", 0))), true)
	y += 104
	var r: Dictionary = g.ranking()
	UI.label(list, "실시간 재산 순위", Vector2(0, y), Vector2(560, 90), 54, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	UI.label(list, "%d명 중 %d명 접속" % [int(r.get("count", 0)), int(r.get("online", 0))], Vector2(520, y), Vector2(400, 90), 36, Color("2e8b57"), HORIZONTAL_ALIGNMENT_RIGHT)
	y += 96
	var rows: Array = r.get("list", [])
	var room := int((1450.0 - y) / 90.0)
	var seen := false
	for i in mini(rows.size(), room):
		var e: Dictionary = rows[i]
		var mine := bool(e.get("me", false))
		# 마지막 줄에는 순위 밖에 있는 나를 보여 준다.
		if i == room - 1 and not seen and not mine and int(r.get("mine", 0)) > int(e.get("rank", 0)):
			_row(y, "%d위  %s" % [int(r["mine"]), str(me["name"])], UI.won(int(me["net_worth"])), true)
			break
		seen = seen or mine
		_row(y, "%d위  %s" % [int(e["rank"]), str(e["name"])], UI.won(int(e["net_worth"])), mine, Color("2e8b57") if bool(e.get("online", false)) else UI.NAVY)
		y += 90
