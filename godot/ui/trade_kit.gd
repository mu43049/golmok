extends RefCounted
## 돈벌이와 놀이 화면들이 같이 쓰는 도우미(010_trade.sql의 화면들). kit.gd의 부품을 묶어 쓴다.

const K = preload("res://ui/kit.gd")
const Spark = preload("res://ui/spark.gd")


## 맨 위: 뒤로 단추, 그림과 제목, 오른쪽 작은 글자
static func head(page: Control, s: String, right: String, art: String, back: String, back_name: String, rcol: Color = K.GOLD) -> void:
	K.btn(page.root, "← " + back_name, page.go.bind(back), "dark", false, 31, 92).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	K.title(page.root, s, right, rcol, art)


## 물건 그림을 담은 네모 칸
static func thumb(parent: Node, art: String, size: float = 140) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(12, 12, 12, 12)))
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var ic := K.icon(p, art, size - 24)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p


## 백만원 아래는 원 단위까지, 그 위는 짧게
static func money(n: float) -> String:
	return K.won(n) if absf(n) < 1000000.0 else K.short(n)


## 작은 선 차트
static func spark(parent: Node, v: Variant, w: float, h: float) -> Control:
	var s := Spark.new()
	s.custom_minimum_size = Vector2(w, h)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)
	if v is Array and v.size() > 1:
		s.set_points(v, K.tone(float(v[-1]) - float(v[0])))
	return s


## 장면 그림 위에 사람이나 물건을 얹는다. x는 0~1, h는 그림 높이
static func stand(scene: Control, art: String, x: float, h: float, bottom: float = 0.0) -> TextureRect:
	var t := K.Art.tex(art)
	var w := h * t.get_width() / t.get_height()
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.anchor_left = x
	r.anchor_right = x
	r.anchor_top = 1.0
	r.anchor_bottom = 1.0
	r.offset_left = -w / 2.0
	r.offset_right = w / 2.0
	r.offset_top = -h - bottom
	r.offset_bottom = -bottom
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(r)
	return r


## 장면 아래쪽 어두운 띠. 가로 줄을 돌려준다
static func ribbon(scene: Control, h: float = 72) -> HBoxContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(28, 10, 28, 14)))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -h
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.add_child(bar)
	return K.row(bar)


## 빈 목록 안내
static func empty(parent: Node, s: String) -> void:
	K.text(K.card(parent, "jb_inset", 0, Vector4(30, 28, 30, 32)), s, 31, K.DIM, "r", true, HORIZONTAL_ALIGNMENT_CENTER)


## 넣은 숫자. 그만두면 -1
static func ask_num(page: Control, title: String, label: String, value: int, ok: String, note: String = "") -> int:
	var a: PackedStringArray = await page.ask(title, [{"label": label, "value": str(value), "type": "num"}], ok, note)
	return int(a[0]) if a.size() == 1 else -1


## 화면을 덮는 놀이를 띄우고 끝나면 치운다. 놀이는 closed 신호를 낸다
static func cover(page: Control, game: Control) -> void:
	var v := page.scroll.get_parent() as Control
	v.visible = false
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(game)
	game.connect("closed", func():
		game.queue_free()
		v.visible = true
		page.redraw(), CONNECT_DEFERRED)
