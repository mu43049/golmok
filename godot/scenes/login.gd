extends Control
## 첫 화면. 새로 시작과 이어 하기.

signal toast(msg: String, good: bool)

const K = preload("res://ui/kit.gd")
const Form = preload("res://ui/form.gd")

var g: Node
var msg: Label
var busy := false


func _ready() -> void:
	g = get_node("/root/Game")
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 60
	v.offset_right = -60
	v.offset_top = 150
	v.offset_bottom = -150
	v.add_theme_constant_override("separation", 16)
	add_child(v)
	if K.has_art("logo_jibun"):
		var l := K.icon(v, "logo_jibun", 440)
		l.size_flags_horizontal = Control.SIZE_FILL
	else:
		var t := K.text(v, "지분전쟁", 190, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
		t.add_theme_constant_override("outline_size", 26)
		t.add_theme_color_override("font_outline_color", K.DARK)
	var s := K.text(v, "사장이냐 사원이냐. 결국 지분이다.", 40, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	s.add_theme_constant_override("outline_size", 14)
	s.add_theme_color_override("font_outline_color", K.DARK)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	msg = K.text(v, "", 36, K.GOLD, "b", true, HORIZONTAL_ALIGNMENT_CENTER)
	msg.add_theme_constant_override("outline_size", 14)
	msg.add_theme_color_override("font_outline_color", K.DARK)
	var r := K.row(v, 20)
	K.btn(r, "새로 시작", _go.bind(true), "gold", true, 46, 150)
	K.btn(r, "이어 하기", _go.bind(false), "blue", true, 46, 150)


func _go(is_new: bool) -> void:
	if busy:
		return
	busy = true
	var a: PackedStringArray = await Form.ask(self, "join" if is_new else "login")
	if a.size() == 2:
		msg.text = "들어가는 중"
		var d: Dictionary = await g.enter(is_new, a[0], a[1])
		if not is_inside_tree():
			return
		msg.text = "" if bool(d.get("ok", false)) else str(d.get("msg", ""))
	busy = false
