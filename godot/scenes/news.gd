extends Control
## 소식 화면: 낭만경제일보(실제 기록)와 유저 대화.

const UI = preload("res://ui/ui.gd")
const Form = preload("res://ui/form.gd")

var g: Node
var box: VBoxContainer
var scroll: ScrollContainer
var msg: Label
var busy := false


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_office_night").modulate = Color(0.6, 0.6, 0.75)
	UI.panel(self, "ui_panel_cream", Vector2(40, 200), Vector2(1000, 1300))
	UI.label(self, "골목 소식", Vector2(80, 220), Vector2(920, 100), 64, UI.NAVY, HORIZONTAL_ALIGNMENT_LEFT)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(80, 330)
	scroll.size = Vector2(920, 1130)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 20)
	scroll.add_child(box)
	msg = UI.label(self, "", Vector2(60, 1500), Vector2(960, 60), 36, UI.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 10)
	UI.button(self, "ui_btn_orange", "말하기", Vector2(290, 1565), Vector2(500, 150), 64).pressed.connect(_say)
	g.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	UI.clear(box)
	for e in g.feed():
		var l := Label.new()
		var news: bool = e.get("kind") == "news"
		l.text = ("속보  " if news else str(e.get("who")) + "  ") + str(e.get("body"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.add_theme_font_size_override("font_size", 40)
		l.add_theme_color_override("font_color", Color("b4452f") if news else (Color("2f63b8") if bool(e.get("me", false)) else UI.NAVY))
		box.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree():
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


func _say() -> void:
	if busy:
		return
	busy = true
	var a: PackedStringArray = await Form.ask(self, "chat")
	if a.size() == 1:
		var d: Dictionary = await g.chat(a[0])
		msg.text = "" if bool(d.get("ok", false)) else str(d.get("msg", ""))
	busy = false
