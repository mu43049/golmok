extends Control
## 배달 달리기: 세 줄 길에서 위아래로 피한다. 지름길은 짧지만 장애물이 많다. 끝나면 arrived(부딪힌 횟수, 길)을 보낸다.

signal arrived(hits: int, route: String)
signal closed

const K = preload("res://ui/kit.gd")
const LANES := [0.60, 0.71, 0.83]
const JUNK := [["ch_cat", 150], ["prop_vending", 210], ["prop_van_cold", 250], ["prop_scrap_metal", 150], ["ch_citizen_a", 210], ["prop_streetlamp", 260], ["prop_parcel_normal", 140]]

var info: Dictionary = {}
var hp := 2
var speed := 1.0
var rain := false
var route := ""
var total := 15.0
var t := 0.0
var lane := 1
var hits := 0
var safe := 0.0
var next_at := 0.6
var running := false
var rng := RandomNumberGenerator.new()
var field: Control
var tiles: Array = []
var rider: TextureRect
var things: Array = []
var bar_box: VBoxContainer
var state_l: Label
var time_l: Label
var pop: VBoxContainer
var began := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	rng.seed = int(info["seed"])
	began = Time.get_ticks_msec() - int(float(info["gone"]) * 1000.0)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 30
	v.offset_right = -30
	v.offset_top = 24
	v.offset_bottom = -20
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	var h := K.row(v)
	K.cut(h, "%s → %s" % [info["shop"], info["dest"]], 36, K.WHITE, "b")
	time_l = K.text(h, "", 40, K.GOLD, "k")
	bar_box = K.col(v, 0)
	K.gauge(bar_box, 0.0)
	field = Control.new()
	field.clip_contents = true
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.mouse_filter = Control.MOUSE_FILTER_STOP
	field.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_move(-1 if e.position.y < field.size.y * LANES[lane] - 60.0 else 1))
	v.add_child(field)
	state_l = K.text(v, "", 34, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	var r := K.row(v, 16)
	for o in [["위로", -1], ["아래로", 1]]:
		var b := K.btn(r, o[0], func(): pass, "gold", true, 52, 180)
		b.button_down.connect(_move.bind(o[1]))
	await get_tree().process_frame
	_tiles()
	_choose()


func _tiles() -> void:
	var tx := K.Art.tex("bg_street_rain" if rain else "bg_street_day")
	var w := field.size.y * tx.get_width() / tx.get_height()
	for i in int(ceil(field.size.x / w)) + 2:
		var r := TextureRect.new()
		r.texture = tx
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		r.size = Vector2(w + 1, field.size.y)
		r.position = Vector2(i * w, 0)
		r.flip_h = i % 2 == 1  # 뒤집어 이으면 이음매가 맞는다
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		field.add_child(r)
		tiles.append(r)
	rider = _sprite("ch_player_sort", 230)
	rider.position = Vector2(130, _foot(1) - 230)


func _foot(l: int) -> float:
	return field.size.y * LANES[l]


func _sprite(art: String, h: float) -> TextureRect:
	var tx := K.Art.tex(art)
	var r := TextureRect.new()
	r.texture = tx
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.size = Vector2(h * tx.get_width() / tx.get_height(), h)
	r.pivot_offset = r.size / 2.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(r)
	return r


func _panel() -> VBoxContainer:
	if pop != null:
		pop.get_parent().get_parent().queue_free()
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	pop = K.card(cc, "jb_popup", 16, Vector4(44, 40, 44, 44))
	(pop.get_parent() as Control).custom_minimum_size.x = 920
	return pop


func _choose() -> void:
	var c := _panel()
	K.text(c, "어느 길로 갈까요?", 50, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, "장애물을 피해 끝까지 달리세요. %d번까지는 부딪혀도 버텨요. 제한 시간은 콜을 잡은 때부터 흘러요." % hp, 32, K.SOFT, "r", true, HORIZONTAL_ALIGNMENT_CENTER)
	var base := float(info["time"])
	K.btn(c, "큰길로 (%.0f초, 한산함)" % base, _go.bind("main", base), "blue", true, 40, 130)
	K.btn(c, "지름길로 (%.0f초, 복잡함, +8%%)" % (base * 0.75), _go.bind("alley", base * 0.75), "gold", true, 40, 130)


func _go(r: String, sec: float) -> void:
	route = r
	total = sec
	pop.get_parent().get_parent().queue_free()
	pop = null
	running = true
	_hp()


func _hp() -> void:
	state_l.text = "부딪힘 %d / %d" % [hits, hp]
	state_l.add_theme_color_override("font_color", K.RED if hits > 0 else K.GREEN)


func _move(d: int) -> void:
	if running:
		lane = clampi(lane + d, 0, 2)


func _process(dt: float) -> void:
	var gone := (Time.get_ticks_msec() - began) / 1000.0
	var left := float(info["secs"]) - gone
	time_l.text = K.clock(int(ceil(left))) if left > 0 else "늦었어요"
	if left < 6.0:
		time_l.add_theme_color_override("font_color", K.RED)
	if not running:
		return
	t += dt
	safe = maxf(0.0, safe - dt)
	var v := (620.0 + speed * 260.0) * (1.12 if route == "alley" else 1.0)
	K.clear(bar_box)
	K.gauge(bar_box, t / total, "jb_bar_green")
	var w: float = (tiles[0] as Control).size.x - 1
	for r in tiles:
		r.position.x -= v * 0.55 * dt
	for r in tiles:
		if r.position.x < -w:
			r.position.x += w * tiles.size()
			if tiles.size() % 2 == 1:
				r.flip_h = not r.flip_h
	var y := _foot(lane) - rider.size.y
	rider.position.y = move_toward(rider.position.y, y, dt * 1500.0)
	rider.rotation = sin(t * 16.0) * 0.05
	rider.modulate.a = 0.45 if safe > 0.0 and int(safe * 12.0) % 2 == 0 else 1.0
	next_at -= dt
	if next_at <= 0.0 and t < total - 1.2:
		var hard := route == "alley"
		next_at = rng.randf_range(0.42, 0.7) if hard else rng.randf_range(0.62, 1.05)
		var ls := [0, 1, 2]
		for i in range(2, 0, -1):  # 콜마다 같은 길이 나오게 서버가 준 씨앗으로 섞는다
			var j := rng.randi_range(0, i)
			var q: int = ls[i]
			ls[i] = ls[j]
			ls[j] = q
		for i in (2 if rng.randf() < (0.35 if hard else 0.15) else 1):
			var k: Array = JUNK[rng.randi_range(0, JUNK.size() - 1)]
			var s := _sprite(k[0], k[1])
			s.position = Vector2(field.size.x + 40, _foot(ls[i]) - s.size.y)
			s.set_meta("lane", ls[i])
			things.append(s)
	for s in things.duplicate():
		s.position.x -= v * dt
		var near: bool = s.position.x < rider.position.x + rider.size.x * 0.68 and s.position.x + s.size.x > rider.position.x + rider.size.x * 0.32
		if near and safe <= 0.0 and absf(rider.position.y - y) < 60.0 and int(s.get_meta("lane")) == lane:
			_bump(s)
		if s.position.x < -s.size.x - 20:
			things.erase(s)
			s.queue_free()
	_depth()
	if running and t >= total:
		_finish()


## 아래 줄에 있는 것이 앞에 보이게
func _depth() -> void:
	rider.z_index = 1 + lane * 2
	for s in things:
		s.z_index = int(s.get_meta("lane")) * 2 + (0 if int(s.get_meta("lane")) != lane else 1)


func _bump(s: Control) -> void:
	hits += 1
	safe = 1.0
	_hp()
	var fx := _sprite("fx_lose", 220)
	fx.position = s.position
	fx.z_index = 20
	var tw := fx.create_tween()
	tw.tween_property(fx, "modulate:a", 0.0, 0.5)
	tw.tween_callback(fx.queue_free)
	if hits > hp:
		_finish()


func _finish() -> void:
	running = false
	rider.texture = K.Art.tex("ch_player_sad" if hits > hp else "ch_player_happy")
	rider.rotation = 0
	rider.modulate.a = 1.0
	arrived.emit(hits, route)


func result(r: Dictionary) -> void:
	var c := _panel()
	var ok := bool(r.get("ok", false))
	K.text(c, "배달 완료" if ok else "배달을 마치지 못했어요", 44, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	if ok:
		var h := K.row(c, 6)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in 5:
			K.icon(h, "ji_star", 96).modulate = Color.WHITE if i < int(r["stars"]) else Color(0.25, 0.27, 0.35)
		K.text(c, "+" + K.won(r["pay"]), 84, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, str(r.get("msg", "")), 33, K.WHITE if ok else K.RED, "r", true, HORIZONTAL_ALIGNMENT_CENTER)
	K.btn(c, "확인", func(): closed.emit(), "gold", true, 44, 124)
