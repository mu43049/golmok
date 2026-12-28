extends Control
## 첫 화면. 처음 시작(이름 만들기)과 이어 하기.

signal entered

const UI = preload("res://ui/ui.gd")
const Form = preload("res://ui/form.gd")

var g: Node
var msg: Label
var busy := false


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_title")
	if UI.Art.has("logo_golmok"):
		UI.image(self, "logo_golmok", Vector2(90, 130), Vector2(900, 450))
		UI.image(self, "logo_sub", Vector2(240, 560), Vector2(600, 100))
	else:
		UI.panel(self, "ui_panel_dark", Vector2(190, 90), Vector2(700, 230))
		UI.label(self, "골목상장", Vector2(190, 100), Vector2(700, 140), 116, UI.YELLOW)
		UI.label(self, "폐지에서 주주총회까지", Vector2(190, 236), Vector2(700, 60), 42, UI.CREAM)
	msg = UI.label(self, "", Vector2(60, 1440), Vector2(960, 90), 42, UI.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 12)
	UI.button(self, "ui_btn_orange", "처음 시작", Vector2(70, 1550), Vector2(460, 165), 64).pressed.connect(_go.bind(true))
	UI.button(self, "ui_btn_blue", "이어 하기", Vector2(550, 1550), Vector2(460, 165), 64).pressed.connect(_go.bind(false))


func _go(is_new: bool) -> void:
	if busy:
		return
	busy = true
	var a: PackedStringArray = await Form.ask(self, "join" if is_new else "login")
	if a.size() == 2:
		msg.text = "골목으로 가는 중"
		var d: Dictionary = await g.enter(is_new, a[0], a[1])
		if bool(d.get("ok", false)):
			entered.emit()
			return
		msg.text = str(d.get("msg", ""))
	busy = false
