extends RefCounted
## 화면을 코드로 조립할 때 쓰는 도우미. 모양은 전부 assets/art 의 PNG에서 온다.
## 사용: const UI = preload("res://ui/ui.gd")

const Art = preload("res://ui/art.gd")

## 그림별 9분할 여백(px). 모서리와 버튼 아래쪽 그림자 띠가 늘어나지 않게 한다.
const MARGINS := {
	"ui_btn_orange": 64, "ui_btn_red": 64, "ui_btn_blue": 64, "ui_btn_gray": 64,
	"ui_btn_orange_pressed": 64, "ui_btn_red_pressed": 64, "ui_btn_blue_pressed": 64, "ui_btn_gray_pressed": 64,
	"ui_pill_dark": 62, "ui_panel_dark": 84, "ui_panel_cream": 84, "ui_panel_paper": 84,
	"ui_tabbar": 8, "ui_tab_selected": 30, "ui_board_vote": 96, "ui_progress_bg": 30, "ui_progress_fill": 30,
	"ui_bar_yes": 1, "ui_bar_no": 1, "ui_bar_pending": 1, "ui_bar_mark": 1,
}

## 그림 가장자리의 투명 여백(px). 보이는 상자가 요청한 칸과 같아지도록 그만큼 바깥으로 넓혀 그린다.
const PADS := {
	"ui_btn_orange": Vector2(21, 8), "ui_btn_red": Vector2(21, 8), "ui_btn_blue": Vector2(21, 8), "ui_btn_gray": Vector2(21, 8),
	"ui_btn_orange_pressed": Vector2(21, 8), "ui_btn_red_pressed": Vector2(21, 8), "ui_btn_blue_pressed": Vector2(21, 8), "ui_btn_gray_pressed": Vector2(21, 8),
	"ui_pill_dark": Vector2(21, 7), "ui_panel_dark": Vector2(23, 23), "ui_panel_cream": Vector2(22, 22), "ui_panel_paper": Vector2(22, 22),
	"ui_board_vote": Vector2(43, 23), "ui_tab_selected": Vector2(12, 9), "ui_progress_bg": Vector2(21, 3), "ui_progress_fill": Vector2(21, 3),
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
	var pad: Vector2 = PADS.get(art_name, Vector2.ZERO)
	var k := minf(1.0, minf(size.x + pad.x * 2.0, size.y + pad.y * 2.0) / float(m * 2 + 4))
	pad *= k
	n.position = pos - pad
	n.scale = Vector2(k, k)
	n.size = (size + pad * 2.0) / k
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
	var face := panel(b, art_name, Vector2.ZERO, size, 40)
	if icon_name != "":
		var s := size.y * 0.6
		image(b, icon_name, Vector2(size.y * 0.25, (size.y - s) / 2.0), Vector2(s, s))
	var l := label(b, text, Vector2.ZERO, size, font_size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 10)
	l.name = "Text"
	# 누르는 동안 눌린 그림으로 바꾼다.
	if Art.has(art_name + "_pressed"):
		b.button_down.connect(func(): face.texture = Art.tex(art_name + "_pressed"))
		b.button_up.connect(func(): face.texture = Art.tex(art_name))
	else:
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


## 고물 시세 줄: 폐지, 고철, 구리선 세 칸의 글자를 만들어 돌려준다. goods_update로 값을 넣는다.
static func goods_strip(parent: Control, pos: Vector2, size: Vector2, font_size: int = 36) -> Array:
	var out: Array = []
	var w := size.x / 3.0
	for i in 3:
		var l := label(parent, "", pos + Vector2(w * i, 0), Vector2(w, size.y), font_size, CREAM)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		out.append(l)
	return out


## goods = [{id, name, unit, price, ref}]. 기준가보다 오르면 빨강, 내리면 파랑.
static func goods_update(labels: Array, goods: Array) -> void:
	var order := ["paper", "scrap", "copper"]
	for i in mini(labels.size(), order.size()):
		var l: Label = labels[i]
		for e in goods:
			if str(e.get("id")) != order[i]:
				continue
			var price := int(e.get("price", 0))
			var text := "%s %s" % [str(e.get("name", "")), won(price)]
			if l.text != "" and l.text != text and l.has_meta("price"):
				flash(l, price > int(l.get_meta("price")))
			l.set_meta("price", price)
			l.text = text
			l.add_theme_color_override("font_color", tone(price, int(e.get("ref", price)), CREAM))


## 기준가 대비 등락률 글자. 2000, 2084 -> "+4.20%"
static func pct(last: int, ref: int) -> String:
	if ref <= 0:
		return "0.00%"
	var v := (last - ref) * 100.0 / ref
	return ("+" if v > 0.0 else "") + "%.2f%%" % v


## 오르면 빨강, 내리면 파랑, 같으면 flat
static func tone(last: int, ref: int, flat: Color = NAVY) -> Color:
	return RED if last > ref else (BLUE if last < ref else flat)


## 값이 바뀐 글자를 잠깐 밝게 번쩍인다.
static func flash(node: CanvasItem, up: bool) -> void:
	node.modulate = Color(1.6, 1.25, 1.1) if up else Color(1.1, 1.3, 1.7)
	node.create_tween().tween_property(node, "modulate", Color.WHITE, 0.4)


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
