extends RefCounted
## 지분전쟁 화면 부품. 컨테이너 기반이라 위에서 아래로 쌓기만 하면 된다. 가로는 1080 기준.
## 모양은 전부 assets/art 의 jb_*.png, ji_*.png 에서 온다. 그림이 아직 없으면 비슷한 옛 그림이나 빈칸으로 대신한다.
## 사용: const K = preload("res://ui/kit.gd")

const Art = preload("res://ui/art.gd")

const WHITE := Color("f2f4f8")
const SOFT := Color("c9d1e0")
const DIM := Color("9aa4b8")
const GOLD := Color("f5c542")
const RED := Color("ff6b76")
const BLUE := Color("7fb2ff")
const GREEN := Color("3ddc84")
const ORANGE := Color("ffb020")
const PURPLE := Color("c792ea")
const INK := Color("1d1a14")
const DARK := Color("0e1420")

## 그림별 9분할 여백(왼, 위, 오른, 아래). 그림은 0.5배(카드), 0.62배(버튼)로 줄여 두었다.
const M := {
	"jb_card": 46, "jb_card_gold": 46, "jb_card_red": 46, "jb_card_blue": 46, "jb_card_green": 46, "jb_paper": 40, "jb_popup": 48, "jb_inset": 30,
	"jb_btn_gold": 56, "jb_btn_red": 56, "jb_btn_blue": 56, "jb_btn_dark": 56, "jb_btn_off": 56, "jb_btn_gold_pressed": 56, "jb_btn_red_pressed": 56, "jb_btn_blue_pressed": 56, "jb_btn_dark_pressed": 56,
	"jb_tab_on": 48, "jb_tab_off": 48, "jb_chip_on": 37, "jb_chip_off": 37, "jb_badge": 24, "jb_badge_dark": 25, "jb_toast": 56,
	"jb_bar_bg": 23, "jb_bar_gold": 23, "jb_bar_red": 23, "jb_bar_blue": 23, "jb_bar_green": 23, "jb_navbar_on": 40,
}
const STATS := {"dev": "개발", "sales": "영업", "craft": "손기술", "num": "숫자", "talk": "말빨", "body": "체력"}
const PASSIVES := {"sense": ["촉", "소문이 진짜일 확률이 보인다"], "network": ["인맥왕", "구인 공고에 지원자가 더 온다"], "saver": ["짠돌이", "월세와 임대료가 15% 싸다"],
	"night": ["야행성", "퇴근 후 활동을 한 번 더 한다"], "heart": ["강심장", "강제 청산 선이 조금 더 멀다"], "worker": ["일벌레", "성과가 덜 흔들린다"]}

## 업종 이름 -> 그림
const IND := {"건설": "build", "편의점·유통": "retail", "SI": "si", "부품 제조": "parts", "부동산 중개": "realtor", "보안": "security", "IT 서비스": "it", "패션": "fashion", "광고·마케팅": "ad", "인테리어": "interior", "쇼핑몰": "shop", "엔터": "enter", "금융·대부": "finance", "여행·숙박": "travel", "에너지": "energy", "자동차 정비": "garage", "미디어": "media", "카페·요식": "cafe", "물류·배송": "logistics", "게임": "game", "바이오": "bio", "교육·학원": "edu", "농수산": "farm", "식품 제조": "food"}

static var _fonts := {}
static var _boxes := {}
static var _down := Vector2.ZERO  # 누른 자리. 밀어서 넘길 때 버튼이 눌리지 않게 한다


# ---------------------------------------------------------------- 글꼴과 숫자

static func font(kind: String = "r") -> Font:
	if not _fonts.has(kind):
		var f := FontFile.new()
		f.load_dynamic_font("res://assets/font/nsk_%s.otf" % kind)
		if kind != "b":
			f.fallbacks = [font("b")]
		_fonts[kind] = f
	return _fonts[kind]


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("r")
	t.default_font_size = 34
	return t


static func comma(n: float) -> String:
	var s := "%.0f" % absf(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func won(n: float) -> String:
	return comma(n) + "원"


## 억, 만 단위로 짧게: 12842300 -> 1,284만원
static func short(n: float) -> String:
	var a := absf(n)
	var sg := "-" if n < 0 else ""
	if a >= 100000000.0:
		var m := floorf(fmod(a, 100000000.0) / 10000.0)
		return sg + comma(floorf(a / 100000000.0)) + "억" + (" %s만" % comma(m) if m > 0 else "") + "원"
	if a >= 10000.0:
		return sg + comma(floorf(a / 10000.0)) + "만원"
	return sg + comma(floorf(a)) + "원"


static func pct(last: float, ref: float) -> String:
	if ref <= 0.0:
		return "0.00%"
	var v := (last - ref) * 100.0 / ref
	return ("+" if v > 0.0 else "") + "%.2f%%" % v


## 오르면 빨강, 내리면 파랑
static func tone(v: float, flat: Color = SOFT) -> Color:
	return RED if v > 0.0 else (BLUE if v < 0.0 else flat)


## 초 -> "2:30", "1시간 20분"
static func clock(s: int) -> String:
	s = maxi(0, s)
	if s >= 3600:
		return "%d시간 %d분" % [s / 3600, (s % 3600) / 60]
	return "%d:%02d" % [s / 60, s % 60]


static func ago(s: int) -> String:
	if s < 10:
		return "방금"
	if s < 60:
		return "%d초 전" % s
	if s < 3600:
		return "%d분 전" % (s / 60)
	return "%d시간 전" % (s / 3600) if s < 86400 else "%d일 전" % (s / 86400)


# ---------------------------------------------------------------- 상자

static func has_art(n: String) -> bool:
	return Art.has(n)


static func box(art: String, pad: Vector4 = Vector4(28, 24, 28, 26)) -> StyleBox:
	var key := art + str(pad)
	if _boxes.has(key):
		return _boxes[key]
	var s := StyleBoxTexture.new()
	s.texture = Art.tex(art)
	s.set_texture_margin_all(41 if art.ends_with("_s") else M.get(art, 20))
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	_boxes[key] = s
	return s


## 카드. 돌려주는 것은 안쪽 세로 칸(여기에 내용을 쌓는다). 카드 자체는 get_parent().
static func card(parent: Node, art: String = "jb_card", sep: int = 12, pad: Vector4 = Vector4(30, 24, 30, 28)) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(art, pad))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(p)
	return col(p, sep)


## 카드 전체가 버튼인 카드. 안쪽 세로 칸을 돌려준다.
static func card_btn(parent: Node, cb: Callable, art: String = "jb_card", sep: int = 8, pad: Vector4 = Vector4(30, 20, 30, 24)) -> VBoxContainer:
	var c := card(parent, art, sep, pad)
	var p := c.get_parent() as PanelContainer
	p.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_down = e.global_position
				p.modulate = Color(0.8, 0.8, 0.85)
			else:
				p.modulate = Color.WHITE
				if e.global_position.distance_to(_down) < 26.0:
					sfx("tap")
					cb.call())
	return c


static func col(parent: Node, sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


static func row(parent: Node, sep: int = 14) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	return h


static func grid(parent: Node, cols: int, sep: int = 12) -> GridContainer:
	var gr := GridContainer.new()
	gr.columns = cols
	gr.add_theme_constant_override("h_separation", sep)
	gr.add_theme_constant_override("v_separation", sep)
	gr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gr)
	return gr


static func gap(parent: Node, h: int = 12) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## 가로 줄에서 뒤에 오는 것을 오른쪽 끝으로 민다
static func push(parent: Node) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


static func line(parent: Node) -> void:
	var r := TextureRect.new()
	r.texture = Art.tex("jb_divider")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(0, 8)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


# ---------------------------------------------------------------- 글자

## kind: "r" 보통, "b" 굵게, "k" 아주 굵게. wrap을 켜면 줄이 바뀌고 남는 폭을 다 쓴다.
static func text(parent: Node, s: String, size: int = 34, color: Color = WHITE, kind: String = "r", wrap: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = s
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


## 줄바꿈 없이 남는 폭만 쓰고 넘치면 … 으로 자른다
static func cut(parent: Node, s: String, size: int = 34, color: Color = WHITE, kind: String = "r", align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := text(parent, s, size, color, kind, false, align)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	return l


## 왼쪽 이름, 오른쪽 값 한 줄
static func kv(parent: Node, k: String, v: String, vcol: Color = WHITE, size: int = 32) -> Label:
	var h := row(parent)
	text(h, k, size, DIM)
	push(h)
	return text(h, v, size, vcol, "b")


## 능력치 묶음에서 가장 높은 것에 맞는 직원 그림
static func face(stats: Dictionary) -> String:
	var best := "dev"
	for k in stats:
		if float(stats[k]) > float(stats.get(best, 0)):
			best = k
	return "ch_staff_" + str({"dev": "dev", "sales": "sales", "talk": "sales", "num": "num"}.get(best, "craft"))


## 얼굴 쪽만 보이는 작은 사람 그림
static func portrait(parent: Node, n: String, size: float = 116) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.clip_contents = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	var t := Art.tex(n)
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var k := size * 1.75 / t.get_height()
	r.size = Vector2(t.get_width(), t.get_height()) * k
	r.position = Vector2((size - r.size.x) / 2.0, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(r)
	return c


## 화면 제목 줄: 왼쪽 (그림과) 제목, 오른쪽 작은 글자
static func title(parent: Node, s: String, right: String = "", rcol: Color = SOFT, art: String = "") -> Label:
	var h := row(parent)
	if art != "":
		icon(h, art, 84)
	text(h, s, 54, WHITE, "k")
	push(h)
	return text(h, right, 32, rcol, "b")


static func section(parent: Node, s: String, right: String = "", rcol: Color = DIM) -> void:
	gap(parent, 4)
	var h := row(parent)
	text(h, s, 38, WHITE, "b")
	push(h)
	if right != "":
		text(h, right, 29, rcol, "b")


## 남은 시간. 화면(page)이 1초마다 줄여 준다. fmt의 %s 자리에 시간이 들어간다.
static func timer(parent: Node, secs: int, size: int = 34, color: Color = RED, fmt: String = "%s") -> Label:
	var l := text(parent, fmt % clock(secs), size, color, "b")
	l.set_meta("until", Time.get_ticks_msec() + secs * 1000)
	l.set_meta("fmt", fmt)
	l.add_to_group("jb_timer")
	return l


## 초마다 rate만큼 저절로 올라가는 돈 글자(다음 서버 값이 올 때까지 이어 준다)
static func ticker(parent: Node, value: float, rate: float, size: int = 34, color: Color = WHITE, fmt: String = "%s") -> Label:
	var l := text(parent, fmt % won(value), size, color, "b")
	l.set_meta("v0", value)
	l.set_meta("rate", rate)
	l.set_meta("t0", Time.get_ticks_msec())
	l.set_meta("fmt", fmt)
	l.add_to_group("jb_ticker")
	return l


# ---------------------------------------------------------------- 그림

static func icon(parent: Node, n: String, size: float = 64) -> TextureRect:
	var r := TextureRect.new()
	if Art.has(n):
		r.texture = Art.tex(n)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size) if Art.has(n) else Vector2.ZERO
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


## 폭을 꽉 채우는 장면 그림(방, 사무실). fallback은 새 그림이 오기 전에 쓸 옛 그림.
## 돌려주는 Control 위에 anchors로 딱지나 글자를 얹는다.
static func scene(parent: Node, n: String, fallback: String, height: float = 470) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.clip_contents = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	var r := TextureRect.new()
	r.texture = Art.tex(n if Art.has(n) else fallback)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(r)
	return c


## 게이지. ratio 0~1
static func gauge(parent: Node, ratio: float, art: String = "jb_bar_gold", h: float = 26) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	for i in 2:
		var n := NinePatchRect.new()
		n.texture = Art.tex("jb_bar_bg" if i == 0 else art)
		for s in 4:
			n.set_patch_margin(s, 23)
		var k := h / 48.0
		n.scale = Vector2(k, k)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(n)
		var part := 1.0 if i == 0 else clampf(ratio, 0.0, 1.0)
		n.visible = part > 0.0
		var fit := func(): n.size = Vector2(maxf(c.size.x * part, h) / k, 48)
		c.resized.connect(fit)
		fit.call()
	return c


## 작은 어두운 칸: 위에 이름, 아래에 값
static func tile(parent: Node, k: String, v: String, vcol: Color = WHITE, vsize: int = 34) -> Label:
	var c := card(parent, "jb_inset", 0, Vector4(10, 12, 10, 12))
	text(c, k, 27, DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	return text(c, v, vsize, vcol, "b", false, HORIZONTAL_ALIGNMENT_CENTER)


## 이름표 딱지
static func badge(parent: Node, s: String, size: int = 28, color: Color = Color("1a1400"), art: String = "jb_badge") -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box("jb_badge" if art == "jb_badge" else "jb_badge_dark", Vector4(20, 4, 20, 8)))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	text(p, s, size, color if art == "jb_badge" else WHITE, "b")
	return p


# ---------------------------------------------------------------- 누르는 것

## kind: gold red blue dark. 폭은 expand면 남는 만큼, 아니면 글자에 맞춘다.
static func btn(parent: Node, s: String, cb: Callable, kind: String = "gold", expand: bool = false, size: int = 36, h: float = 116) -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size = Vector2(0, h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	var pad := Vector4(30, 6, 30, 14)
	var sm := "_s" if h < 112.0 else ""
	_face(b, "jb_btn_" + kind + sm, "jb_btn_" + kind + "_pressed" + sm, "jb_btn_off" + sm, pad)
	b.add_theme_font_override("font", font("b"))
	b.add_theme_font_size_override("font_size", size)
	var c := Color("1a1400") if kind == "gold" else WHITE
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, c)
	b.add_theme_color_override("font_disabled_color", DIM)
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
	else:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wire(b, cb)
	parent.add_child(b)
	return b


static func _face(b: Button, normal: String, pressed: String, off: String, pad: Vector4) -> void:
	b.add_theme_stylebox_override("normal", box(normal, pad))
	b.add_theme_stylebox_override("hover", box(normal, pad))
	b.add_theme_stylebox_override("pressed", box(pressed, pad))
	b.add_theme_stylebox_override("hover_pressed", box(pressed, pad))
	b.add_theme_stylebox_override("disabled", box(off, pad))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 효과음(index.html의 gmSfx): tap coin win bad alert stamp slam
static func sfx(n: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.gmSfx&&gmSfx('%s')" % n, true)


static func _wire(b: Button, cb: Callable) -> void:
	b.button_down.connect(func(): _down = b.get_global_mouse_position())
	b.pressed.connect(func():
		if b.get_global_mouse_position().distance_to(_down) < 40.0:
			sfx("tap")
			cb.call(), CONNECT_DEFERRED)


## 탭 줄. items = [[id, 글자], ...]
static func tabs(parent: Node, items: Array, cur: String, cb: Callable, h: float = 104) -> void:
	var r := row(parent, 10)
	for it in items:
		var on: bool = str(it[0]) == cur
		var b := btn(r, str(it[1]), cb.bind(str(it[0])), "dark", true, 33, h)
		var art := "jb_tab_on" if on else "jb_tab_off"
		_face(b, art, art, art, Vector4(8, 4, 8, 12))
		for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, Color("1a1400") if on else SOFT)


## 옆으로 미는 작은 알약 줄
static func chips(parent: Node, items: Array, cur: String, cb: Callable) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.custom_minimum_size = Vector2(0, 80)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	var r := row(s, 10)
	r.size_flags_horizontal = Control.SIZE_FILL
	for it in items:
		var on: bool = str(it[0]) == cur
		var b := btn(r, str(it[1]), cb.bind(str(it[0])), "dark", false, 30, 76)
		var art := "jb_chip_on" if on else "jb_chip_off"
		var bx := box(art, Vector4(30, 2, 30, 8)).duplicate() as StyleBoxTexture
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, bx)
		for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, DARK if on else SOFT)
	return s


## − 값 + 한 줄. cb(새 값)을 부른다.
static func stepper(parent: Node, v: float, lo: float, hi: float, step: float, show: Callable, cb: Callable, size: int = 34) -> void:
	var r := row(parent, 8)
	r.size_flags_horizontal = Control.SIZE_SHRINK_END
	var m := btn(r, "-", func(): cb.call(maxf(lo, v - step)), "dark", false, 40, 92)
	m.custom_minimum_size.x = 92
	m.disabled = v <= lo
	var l := text(r, str(show.call(v)), size, WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	l.custom_minimum_size = Vector2(190, 0)
	var p := btn(r, "+", func(): cb.call(minf(hi, v + step)), "dark", false, 40, 92)
	p.custom_minimum_size.x = 92
	p.disabled = v >= hi


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
