extends RefCounted
## 화면을 코드로 조립할 때 쓰는 도우미. 모양은 전부 assets/art 의 PNG에서 온다.
## 사용: const UI = preload("res://ui/ui.gd")

const Art = preload("res://ui/art.gd")

## 그림별 9분할 여백(px). 모서리와 버튼 아래쪽 그림자 띠가 늘어나지 않게 한다.
const MARGINS := {
	"ui_btn_orange": 57, "ui_btn_red": 57, "ui_btn_blue": 57, "ui_btn_gray": 57,
	"ui_pill_dark": 60, "ui_panel_dark": 54, "ui_panel_cream": 54, "ui_tile_cream": 54,
	"ui_tabbar": 12, "ui_tab_selected": 12, "ui_speech_bubble": 66, "ui_board_vote": 72, "ui_phone_frame": 96,
	"ui_bar_yes": 1, "ui_bar_no": 1, "ui_bar_pending": 1, "ui_bar_mark": 1,
}

const CREAM := Color("fff7e6")
const NAVY := Color("1b2140")
const RED := Color("ff5b4f")
const BLUE := Color("4f9bff")
const YELLOW := Color("ffd23e")


static func font_theme() -> Theme:
	const PATH := "res://assets/font/jua.ttf"
	var th := Theme.new()
	var f: Font = null
	if ResourceLoader.exists(PATH):
		f = load(PATH) as Font
	if f == null:
		var ff := FontFile.new()
		if ff.load_dynamic_font(PATH) == OK:
			f = ff
	th.default_font = f
	return th


static func game(from: Node) -> Node:
	return from.get_node_or_null("/root/Game")


static func comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func won(n: int) -> String:
	return comma(n) + "원"


## 꽉 채우는 배경 그림
static func background(parent: Control, art_name: String) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Art.tex(art_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fit_background(r, parent)
	r.add_to_group("full_bg")
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## 배경은 1080×1920 칸을 넘어 실제 화면 전체를 덮는다.
static func fit_background(r: Control, parent: Control) -> void:
	r.position = -parent.global_position
	r.size = parent.get_viewport_rect().size


## 비율을 지키는 그림(캐릭터, 아이콘, 소품)
static func image(parent: Control, art_name: String, pos: Vector2, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = Art.tex(art_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.position = pos
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## 9분할 패널(모서리는 그대로, 가운데만 늘어난다)
static func panel(parent: Control, art_name: String, pos: Vector2, size: Vector2, margin: int = 48) -> NinePatchRect:
	var n := NinePatchRect.new()
	var t := Art.tex(art_name)
	n.texture = t
	margin = int(MARGINS.get(art_name, margin))
	var m := mini(margin, int(mini(t.get_width(), t.get_height()) / 2.0) - 1)
	m = maxi(m, 0)
	n.patch_margin_left = m
	n.patch_margin_right = m
	n.patch_margin_top = m
	n.patch_margin_bottom = m
	# 칸이 모서리 두 개보다 작으면 그림 전체를 줄여 모서리가 겹치지 않게 한다.
	var k := minf(1.0, minf(size.x, size.y) / float(m * 2 + 4))
	n.position = pos
	n.scale = Vector2(k, k)
	n.size = size / k
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	return n


static func label(parent: Control, text: String, pos: Vector2, size: Vector2, font_size: int = 44,
		color: Color = CREAM, align: int = HORIZONTAL_ALIGNMENT_CENTER, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = false
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", NAVY)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 그림 버튼. 배경은 9분할 PNG, 글자는 위에 얹는다. 돌려주는 것은 TextureButton.
static func button(parent: Control, art_name: String, text: String, pos: Vector2, size: Vector2,
		font_size: int = 52, icon_name: String = "") -> TextureButton:
	var b := TextureButton.new()
	b.position = pos
	b.size = size
	b.ignore_texture_size = true
	parent.add_child(b)
	panel(b, art_name, Vector2.ZERO, size, 40)
	if icon_name != "":
		var s := size.y * 0.6
		image(b, icon_name, Vector2(size.y * 0.25, (size.y - s) / 2.0), Vector2(s, s))
	var l := label(b, text, Vector2.ZERO, size, font_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 10)
	l.name = "Text"
	b.button_down.connect(func(): b.modulate = Color(0.82, 0.82, 0.82))
	b.button_up.connect(func(): b.modulate = Color.WHITE)
	return b


## 알약 모양 정보 칸(아이콘 + 글자)
static func pill(parent: Control, icon_name: String, text: String, pos: Vector2, size: Vector2,
		font_size: int = 44) -> Label:
	panel(parent, "ui_pill_dark", pos, size, 40)
	var pad := 16.0
	var s := size.y - pad * 2.0
	if icon_name != "":
		image(parent, icon_name, pos + Vector2(pad, pad), Vector2(s, s))
		return label(parent, text, pos + Vector2(s + pad * 2.0, 0), Vector2(size.x - s - pad * 3.0, size.y),
				font_size, YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 8)
	return label(parent, text, pos, size, font_size, YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 8)


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
