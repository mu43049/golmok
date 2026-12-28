extends Control
## 가방(보유 주식)과 지갑(순자산, 실시간 재산 순위) 화면. mode 로 구분한다.

const UI = preload("res://ui/ui.gd")

var mode := "wallet"
var g: Node
var list: Control
var head: Label


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_street_night").modulate = Color(0.5, 0.5, 0.65)
	UI.panel(self, "ui_panel_cream", Vector2(40, 200), Vector2(1000, 1500), 48)
	head = UI.label(self, "", Vector2(80, 230), Vector2(920, 110), 64, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	list = Control.new()
	list.position = Vector2(80, 360)
	list.size = Vector2(920, 1300)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(list)
	if g != null and g.has_signal("changed"):
		g.changed.connect(_refresh)
	_refresh()


func _row(i: int, left: String, right: String, highlight: bool = false) -> void:
	var y := i * 104.0
	if highlight:
		UI.panel(list, "ui_pill_dark", Vector2(-16, y), Vector2(952, 96), 40)
	var col := UI.YELLOW if highlight else UI.NAVY
	UI.label(list, left, Vector2(16, y), Vector2(520, 96), 44, col, HORIZONTAL_ALIGNMENT_LEFT)
	UI.label(list, right, Vector2(520, y), Vector2(384, 96), 44, col, HORIZONTAL_ALIGNMENT_RIGHT)


func _refresh() -> void:
	UI.clear(list)
	if g == null:
		head.text = "서버 없음"
		return
	var me: Dictionary = g.me()
	if mode == "bag":
		head.text = "가방"
		var sh = me.get("shares", {})
		var i := 0
		if sh is Dictionary:
			for cid in sh:
				var c: Dictionary = g.company(cid)
				_row(i, str(c.get("name", cid)), "%s주" % UI.comma(int(sh[cid])))
				i += 1
		if i == 0:
			_row(0, "보유한 주식이 없습니다", "")
	else:
		head.text = "실시간 재산 순위"
		_row(0, "내 현금", UI.won(int(me.get("cash", 0))))
		_row(1, "내 순자산", UI.won(int(g.net_worth(me.get("id", "")))))
		var r: Array = g.ranking()
		for i in mini(r.size(), 10):
			var e: Dictionary = r[i]
			_row(i + 2, "%d위  %s" % [i + 1, str(e.get("name", ""))], UI.won(int(e.get("net_worth", 0))),
					e.get("id", "") == me.get("id", ""))
