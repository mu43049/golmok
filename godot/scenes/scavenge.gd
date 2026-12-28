extends Control
## 골목 수색 미니게임(30초).
## 바닥의 물건을 끌어 4x4 손수레 격자에 싣는다. 겹치면 놓을 수 없다.
## 시간이 끝나거나 "출발"을 누르면 Game.scavenge_payout 으로 정산한다.

signal finished

const UI = preload("res://ui/ui.gd")
const Art = preload("res://ui/art.gd")

const TIME_LIMIT := 30.0
const CELL := 140.0
const GRID := 4
const GRID_POS := Vector2(260, 1010)
const FLOOR_POS := Vector2(40, 330)
const SLOT := Vector2(250, 300)

## 물건 종류. w,h 는 격자 칸 수, kg 은 무게.
const POOL := [
	{"kind": "paper", "art": "prop_box_paper", "name": "폐지", "w": 2, "h": 1, "kg": 4.0, "weight": 5},
	{"kind": "paper", "art": "prop_box_paper", "name": "폐지 더미", "w": 2, "h": 2, "kg": 9.0, "weight": 4},
	{"kind": "scrap", "art": "prop_scrap_metal", "name": "고철", "w": 1, "h": 1, "kg": 1.5, "weight": 4},
	{"kind": "scrap", "art": "prop_scrap_metal", "name": "고철 뭉치", "w": 2, "h": 1, "kg": 3.0, "weight": 3},
	{"kind": "copper", "art": "prop_copper_wire", "name": "구리선", "w": 1, "h": 1, "kg": 1.0, "weight": 2},
	{"kind": "fan", "art": "prop_broken_fan", "name": "고장 난 선풍기", "w": 2, "h": 2, "kg": 3.0, "weight": 2},
	{"kind": "card", "art": "prop_mystery_card", "name": "감정 전 카드", "w": 1, "h": 1, "kg": 0.1, "weight": 1},
]

var g: Node
var time_left := TIME_LIMIT
var running := true
var cells: Array = []          # GRID x GRID, 놓인 물건(Control) 또는 null
var items: Array = []
var dragging: Control = null
var drag_offset := Vector2.ZERO
var timer_label: Label
var load_label: Label
var result_layer: Control


func _ready() -> void:
	g = UI.game(self)
	randomize()
	for y in GRID:
		var row: Array = []
		for x in GRID:
			row.append(null)
		cells.append(row)

	UI.background(self, "bg_street_night").modulate = Color(0.55, 0.55, 0.7)
	UI.panel(self, "ui_panel_dark", Vector2(30, 40), Vector2(1020, 250), 48)
	timer_label = UI.label(self, "30", Vector2(60, 50), Vector2(260, 130), 110, UI.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 12)
	UI.label(self, "골목 수색", Vector2(330, 56), Vector2(690, 70), 56, UI.CREAM, HORIZONTAL_ALIGNMENT_LEFT)
	var p: Dictionary = g.prices() if g != null else {}
	UI.label(self, "폐지 %s  고철 %s  구리선 %s" % [
		UI.won(int(p.get("paper", 0))), UI.won(int(p.get("scrap", 0))), UI.won(int(p.get("copper", 0)))],
		Vector2(330, 126), Vector2(700, 60), 34, UI.CREAM, HORIZONTAL_ALIGNMENT_LEFT)
	load_label = UI.label(self, "", Vector2(60, 200), Vector2(960, 70), 36, UI.CREAM)

	# 손수레 격자(그림 한 장). 칸 경계는 그림에 그려져 있다.
	UI.panel(self, "ui_panel_cream", GRID_POS - Vector2(24, 24), Vector2(CELL * GRID + 48, CELL * GRID + 48), 48)
	var grid_art := UI.image(self, "prop_cart_grid", GRID_POS, Vector2(CELL * GRID, CELL * GRID))
	grid_art.stretch_mode = TextureRect.STRETCH_SCALE

	_spawn_items()

	var go := UI.button(self, "ui_btn_orange", "출발", Vector2(290, 1650), Vector2(500, 140), 64)
	go.pressed.connect(_finish)
	_update_load()


func _spawn_items() -> void:
	var count := randi_range(7, 8)
	var total_weight := 0
	for d in POOL:
		total_weight += int(d["weight"])
	for i in count:
		var roll := randi_range(1, total_weight)
		var def: Dictionary = POOL[0]
		for d in POOL:
			roll -= int(d["weight"])
			if roll <= 0:
				def = d
				break
		var sz := Vector2(float(def["w"]) * CELL, float(def["h"]) * CELL)
		var slot := Vector2(i % 4, int(i / 4.0))
		var home := FLOOR_POS + Vector2(slot.x * SLOT.x, slot.y * SLOT.y) + Vector2(randf_range(0, 20), randf_range(0, 20))
		var it := Control.new()
		it.position = home
		it.size = sz
		it.mouse_filter = Control.MOUSE_FILTER_STOP
		it.set_meta("def", def)
		it.set_meta("home", home)
		it.set_meta("cell", Vector2i(-1, -1))
		add_child(it)
		UI.panel(it, "ui_tile_cream", Vector2(3, 3), sz - Vector2(6, 6))
		if Art.has(def["art"]):
			UI.image(it, def["art"], Vector2(14, 8), sz - Vector2(28, 52))
			UI.label(it, def["name"], Vector2(6, sz.y - 50), Vector2(sz.x - 12, 40), 28, UI.NAVY)
		else:
			# 소품 그림이 오기 전에는 이름만 보여 준다.
			UI.label(it, def["name"], Vector2(8, 8), sz - Vector2(16, 22), 34, UI.NAVY)
		it.gui_input.connect(_on_item_input.bind(it))
		items.append(it)


func _process(delta: float) -> void:
	if not running:
		return
	time_left -= delta
	timer_label.text = str(maxi(0, int(ceil(time_left))))
	if time_left <= 0.0:
		_finish()


func _on_item_input(event: InputEvent, it: Control) -> void:
	if not running:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		dragging = it
		drag_offset = it.position - get_local_mouse_position()
		_free_cells(it)
		move_child(it, get_child_count() - 1)


func _input(event: InputEvent) -> void:
	if dragging == null:
		return
	if event is InputEventMouseMotion:
		dragging.position = get_local_mouse_position() + drag_offset
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_drop(dragging)
		dragging = null


func _free_cells(it: Control) -> void:
	for y in GRID:
		for x in GRID:
			if cells[y][x] == it:
				cells[y][x] = null
	it.set_meta("cell", Vector2i(-1, -1))
	_update_load()


func _drop(it: Control) -> void:
	var def: Dictionary = it.get_meta("def")
	var rel := it.position - GRID_POS
	var cx := int(round(rel.x / CELL))
	var cy := int(round(rel.y / CELL))
	var w := int(def["w"])
	var h := int(def["h"])
	var near := absf(rel.x - cx * CELL) < CELL * 0.6 and absf(rel.y - cy * CELL) < CELL * 0.6
	var fits := near and cx >= 0 and cy >= 0 and cx + w <= GRID and cy + h <= GRID
	if fits:
		for y in range(cy, cy + h):
			for x in range(cx, cx + w):
				if cells[y][x] != null:
					fits = false
	if fits:
		for y in range(cy, cy + h):
			for x in range(cx, cx + w):
				cells[y][x] = it
		it.position = GRID_POS + Vector2(cx * CELL, cy * CELL)
		it.set_meta("cell", Vector2i(cx, cy))
	else:
		# 겹치거나 격자 밖이면 제자리로 돌아간다.
		it.position = it.get_meta("home")
	_update_load()


func _loaded() -> Array:
	var out: Array = []
	for it in items:
		var c: Vector2i = it.get_meta("cell")
		if c.x >= 0:
			out.append(it)
	return out


func _update_load() -> void:
	if load_label == null:
		return
	var used := 0
	var kg := 0.0
	for it in _loaded():
		var def: Dictionary = it.get_meta("def")
		used += int(def["w"]) * int(def["h"])
		kg += float(def["kg"])
	load_label.text = "손수레 %d / %d칸  /  %.1fkg" % [used, GRID * GRID, kg]


func _finish() -> void:
	if not running:
		return
	running = false
	if dragging != null:
		_drop(dragging)
		dragging = null
	var payload: Array[Dictionary] = []
	var lines := PackedStringArray()
	for it in _loaded():
		var def: Dictionary = it.get_meta("def")
		payload.append({"kind": def["kind"], "kg": float(def["kg"])})
		lines.append("%s %.1fkg" % [def["name"], float(def["kg"])])
	var pay := 0
	if g != null:
		pay = int(g.scavenge_payout(payload))
	_show_result(pay, lines)


func _show_result(pay: int, lines: PackedStringArray) -> void:
	result_layer = Control.new()
	result_layer.size = Vector2(1080, 1920)
	result_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(result_layer)
	UI.panel(result_layer, "ui_panel_cream", Vector2(110, 520), Vector2(860, 860), 48)
	UI.label(result_layer, "수색 끝", Vector2(110, 560), Vector2(860, 100), 72, UI.NAVY)
	var body := "실은 물건이 없습니다" if lines.is_empty() else "\n".join(lines)
	UI.label(result_layer, body, Vector2(170, 680), Vector2(740, 360), 38, UI.NAVY)
	UI.label(result_layer, "+" + UI.won(pay), Vector2(110, 1050), Vector2(860, 130), 100, UI.RED)
	var ok := UI.button(result_layer, "ui_btn_orange", "확인", Vector2(310, 1210), Vector2(460, 130), 60)
	ok.pressed.connect(func(): finished.emit())
