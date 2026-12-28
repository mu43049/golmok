extends Control
## 타이틀 화면. 켤 때마다 나온다. 로그인돼 있으면 눌러서 이어 하고, 아니면 새로 시작하거나 이름으로 들어간다.

signal toast(msg: String, good: bool)
signal start

const K = preload("res://ui/kit.gd")
const Form = preload("res://ui/form.gd")
## [그림, 키, 가운데 x(화면 가운데 기준), 바닥에서 띄운 높이, 나오는 순서]. 뒤에 선 사람부터 적는다
const CAST := [["ch_staff_num", 560, 400, 560, 4], ["ch_npc_banker", 620, -430, 560, 3], ["ch_npc_judge", 740, 215, 490, 2], ["ch_staff_craft", 620, -175, 510, 1], ["ch_staff_sales", 640, -345, 410, 2], ["ch_npc_scout", 660, 5, 400, 0]]
const SHINE := "shader_type canvas_item;
uniform float t = -0.5;
void fragment(){ vec4 c = texture(TEXTURE, UV); float d = abs(UV.x + UV.y * 0.25 - t); c.rgb += vec3(1.0, 0.92, 0.65) * smoothstep(0.09, 0.0, d) * 0.75; COLOR = c; }"

var g: Node
var msg: Label
var info: Label
var tape: Label
var acts: VBoxContainer
var stage: Control
var busy := false


func _ready() -> void:
	g = get_node("/root/Game")
	mouse_filter = Control.MOUSE_FILTER_PASS
	stage = Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	_money()
	for c in CAST:
		_person(c)
	var gr := Gradient.new()
	gr.set_color(0, Color(0.02, 0.03, 0.08, 0.0))
	gr.set_color(1, Color(0.02, 0.03, 0.08, 0.96))
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill_to = Vector2(0, 1)
	var sh := TextureRect.new()
	sh.texture = gt
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sh.offset_top = -640
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sh)
	_logo()
	acts = VBoxContainer.new()
	acts.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	acts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	acts.offset_left = 60
	acts.offset_right = -60
	acts.offset_top = -110
	acts.offset_bottom = -110
	acts.add_theme_constant_override("separation", 16)
	add_child(acts)
	tape = K.text(self, "", 30, K.SOFT, "b")
	tape.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tape.offset_top = -66
	tape.offset_bottom = -20
	_buttons()
	g.changed.connect(_live)
	_live()


func _process(delta: float) -> void:
	if tape.text != "":
		tape.position.x -= 90.0 * delta
		if tape.position.x < -tape.size.x:
			tape.position.x = size.x


# ---------------------------------------------------------------- 무대

func _logo() -> void:
	var tx: Texture2D = K.Art.tex("logo_jibun")
	var w := 1000.0
	var h := w * tx.get_height() / tx.get_width()
	var glow := _pic("fx_win", Vector2(1150, 1150))
	glow.position = Vector2(-575, 300 - 575)
	glow.modulate = Color(1, 1, 1, 0)
	var l := _pic("logo_jibun", Vector2(w, h))
	l.position = Vector2(-w / 2.0, 300 - h / 2.0)
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = SHINE
	l.material = sm
	l.scale = Vector2(3.2, 3.2)
	l.modulate.a = 0.0
	var s := K.text(self, "사장이냐 사원이냐. 결국 지분이다.", 42, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	s.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	s.offset_top = 330 + h / 2.0
	s.offset_bottom = s.offset_top + 60
	s.add_theme_constant_override("outline_size", 16)
	s.add_theme_color_override("font_outline_color", K.DARK)
	s.modulate.a = 0.0
	# 로고가 날아와 꽝 박히고, 화면이 흔들리고, 금빛이 터진다
	var tw := create_tween()
	tw.tween_interval(0.75)
	tw.tween_property(l, "modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(l, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tw.tween_callback(_shake)
	tw.tween_property(glow, "modulate:a", 1.0, 0.06)
	tw.tween_property(glow, "modulate:a", 0.28, 0.9)
	tw.parallel().tween_property(s, "modulate:a", 1.0, 0.5)
	var spin := glow.create_tween().set_loops()
	spin.tween_property(glow, "rotation", TAU, 60.0).from(0.0)
	var gl := l.create_tween().set_loops()
	gl.tween_interval(1.6)
	gl.tween_method(func(v: float): sm.set_shader_parameter("t", v), -0.3, 1.6, 1.1)
	gl.tween_interval(2.2)


func _shake() -> void:
	var tw := create_tween()
	for i in 7:
		var p := 26.0 * (1.0 - i / 7.0)
		tw.tween_property(stage, "position", Vector2(randf_range(-p, p), randf_range(-p, p)), 0.04)
	tw.tween_property(stage, "position", Vector2.ZERO, 0.04)


## 화면 위 가운데를 기준점으로 삼는 그림
func _pic(n: String, sz: Vector2) -> TextureRect:
	var a := Control.new()
	a.set_anchors_preset(Control.PRESET_CENTER_TOP)
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(a)
	var r := _tex(n, sz)
	a.add_child(r)
	return r


func _tex(n: String, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = K.Art.tex(n)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.size = sz
	r.pivot_offset = sz / 2.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _person(c: Array) -> void:
	var a := Control.new()
	a.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(a)
	# 짧은 화면에서는 로고를 가리지 않게 사람을 줄인다
	var k := clampf((get_viewport_rect().size.y - 1050.0) / 900.0, 0.68, 1.04)
	a.scale = Vector2(k, k)
	var up := -510.0 if g.token != "" else -340.0  # 단추 위에 발이 오게
	a.offset_top = up
	a.offset_bottom = up
	var tx: Texture2D = K.Art.tex(c[0])
	var sz := Vector2(float(c[1]) * tx.get_width() / tx.get_height(), c[1])
	var r := _tex(c[0], sz)
	r.pivot_offset = Vector2(sz.x / 2.0, sz.y)
	var home := Vector2(float(c[2]) - sz.x / 2.0, 400.0 - float(c[3]) - sz.y)
	r.position = home + Vector2(signf(float(c[2]) + 0.1) * 700.0, 60)
	r.modulate.a = 0.0
	a.add_child(r)
	var tw := r.create_tween()
	tw.tween_interval(1.15 + int(c[4]) * 0.14)
	tw.tween_property(r, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(r, "position", home, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		var b := r.create_tween().set_loops()  # 숨 쉬듯 아주 조금 움직인다
		var d := 1.3 + int(c[4]) * 0.17
		b.tween_property(r, "scale", Vector2(0.994, 1.014), d).set_trans(Tween.TRANS_SINE)
		b.tween_property(r, "scale", Vector2.ONE, d).set_trans(Tween.TRANS_SINE))


## 돈다발이 뒤에서 천천히 떨어진다
func _money() -> void:
	for i in 4:
		var s := 420.0 + i * 90.0
		var r := _tex("fx_money", Vector2(s, s))
		r.modulate.a = 0.55
		r.position = Vector2(-9999, 0)
		stage.add_child(r)
		var fall := func(f: Callable):
			r.position = Vector2(randf_range(-100, maxf(200.0, size.x - s + 100.0)), -s)
			r.rotation = randf_range(-0.8, 0.8)
			var tw := r.create_tween()
			var t := randf_range(9.0, 14.0)
			tw.tween_property(r, "position:y", size.y, t)
			tw.parallel().tween_property(r, "rotation", r.rotation + randf_range(-1.5, 1.5), t)
			tw.tween_callback(f.bind(f))
		get_tree().create_timer(1.0 + i * 2.6).timeout.connect(func():
			if is_instance_valid(r) and r.is_inside_tree():
				fall.call(fall))


# ---------------------------------------------------------------- 들어가기

func _buttons() -> void:
	K.clear(acts)
	info = _line(34, K.GREEN)
	msg = _line(36, K.GOLD)
	if g.token != "":
		var b := K.btn(acts, "게임 시작", _enter, "gold", true, 56, 168)
		b.pivot_offset = Vector2(480, 84)
		var tw := b.create_tween().set_loops()
		tw.tween_property(b, "scale", Vector2(1.03, 1.03), 0.7).set_trans(Tween.TRANS_SINE)
		tw.tween_property(b, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_SINE)
		K.btn(acts, "다른 이름으로 들어가기", func(): g.logout(), "dark", true, 32, 92)
	else:
		var r := K.row(acts, 20)
		K.btn(r, "새로 시작", _go.bind(true), "gold", true, 48, 160)
		K.btn(r, "이어 하기", _go.bind(false), "blue", true, 48, 160)


func _line(sz: int, col: Color) -> Label:
	var l := K.text(acts, "", sz, col, "b", true, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_constant_override("outline_size", 14)
	l.add_theme_color_override("font_outline_color", K.DARK)
	return l


## 로그인돼 있으면 타이틀에서도 지금 시세와 접속자가 흐른다
func _live() -> void:
	if g.token == "" or not g.ready_state:
		return
	info.text = "%s 님 · 지금 접속 %d명" % [g.me().get("name", ""), int(g.ranking().get("online", 1))]
	var out := PackedStringArray()
	for m in g.market().slice(0, 14):
		out.append("%s %s (%s)" % [m["name"], K.comma(m["last"]), K.pct(m["last"], m["ref"])])
	tape.text = "     ".join(out)


func _enter() -> void:
	if busy:
		return
	busy = true
	msg.text = "" if g.ready_state else "들어가는 중"
	for i in 100:
		if g.ready_state or not is_inside_tree():
			break
		await get_tree().create_timer(0.1).timeout
	if not is_inside_tree():
		return
	busy = false
	if g.ready_state:
		start.emit()
	else:
		msg.text = "서버가 대답하지 않아요. 다시 눌러 주세요."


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
		if bool(d.get("ok", false)):
			start.emit()
			return
		msg.text = str(d.get("msg", ""))
	busy = false
