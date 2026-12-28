extends Control
## 자기계발 미니게임 넷: 짝 맞추기, 빨리 더하기, 박자 맞추기, 순서 외우기. 생활 화면 위를 덮는다.
## 쓰는 법: kind/head/note를 넣고 add_child → scored(점수)가 오면 서버에 보내고 result(글)을 부른다 → closed에서 치운다.

signal scored(score: int)
signal closed

const K = preload("res://ui/kit.gd")
const HOW := {
	"짝 맞추기": "카드 자리를 잠깐 보여 줘요. 같은 낱말 여섯 쌍을 찾으세요. 빨리 끝낼수록 점수가 높아요.",
	"빨리 더하기": "맞는 답을 빨리 고르세요. 여덟 개를 맞히면 만점, 틀리면 2초가 깎여요.",
	"박자 맞추기": "빨간 점이 초록 칸에 들어올 때 누르세요. 여섯 번이고 점점 빨라져요.",
	"순서 외우기": "불이 켜지는 순서를 외워 그대로 누르세요. 세 판이고 점점 길어져요.",
}
const LIMIT := {"짝 맞추기": 20.0, "빨리 더하기": 18.0, "박자 맞추기": 20.0, "순서 외우기": 10.0}
const WORDS := {"code": ["함수", "변수", "서버", "버그", "배포", "주석"], "license": ["망치", "나사", "용접", "도면", "수평", "배선"]}
const PADS := {"speech": ["인사", "주장", "근거", "마무리"], "network": ["인사", "명함", "제안", "악수"]}

var kind := "짝 맞추기"
var id := "code"
var head := ""
var note := ""

var body: VBoxContainer
var clock: Label
var bar: Control
var running := false
var left := 0.0
var over := false
# 짝 맞추기
var cards: Array = []
var open_at: Array = []
var found := 0
var lock := false
# 빨리 더하기
var correct := 0
# 박자 맞추기
var track: Control
var zone: Control
var dot: Control
var t := 0.0
var speed := 0.5
var phase := 0.0
var zone_at := 0.5
var beats := 0
var points := 0.0
var say_l: Label
# 순서 외우기
var pads: Array = []
var seq: Array = []
var typed := 0
var level := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 40
	v.offset_right = -40
	v.offset_top = 40
	v.offset_bottom = -30
	v.add_theme_constant_override("separation", 20)
	add_child(v)
	clock = K.title(v, head, "", K.GOLD)
	clock.add_theme_font_size_override("font_size", 46)
	bar = K.col(v, 0)
	var holder := CenterContainer.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(holder)
	body = K.col(holder, 22)
	body.custom_minimum_size = Vector2(1000, 0)
	_intro()


func _intro() -> void:
	var c := K.card(body, "jb_popup", 20, Vector4(48, 44, 48, 48))
	K.text(c, kind, 58, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, HOW[kind], 36, K.WHITE, "r", true, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, note, 32, K.SOFT, "r", true, HORIZONTAL_ALIGNMENT_CENTER)
	K.gap(c, 8)
	var r := K.row(c, 16)
	K.btn(r, "그만두기", func(): closed.emit(), "dark", true, 38, 124).size_flags_stretch_ratio = 0.6
	K.btn(r, "시작", _start, "gold", true, 44, 124)


func _start() -> void:
	K.clear(body)
	left = LIMIT[kind]
	match kind:
		"빨리 더하기": _sum()
		"박자 맞추기": _beat()
		"순서 외우기": _order()
		_: _pairs()


func _process(dt: float) -> void:
	if over:
		return
	if running:
		left -= dt
		if left <= 0.0:
			_end()
			return
		if kind == "박자 맞추기":
			_move_dot(dt)
	if left > 0.0:
		var s := "%d초" % int(ceil(left))
		if clock.text != s:
			clock.text = s
			K.clear(bar)
			K.gauge(bar, left / float(LIMIT[kind]), "jb_bar_gold" if left > 5.0 else "jb_bar_red", 22)


func _end() -> void:
	if over:
		return
	over = true
	running = false
	var s := 0.0
	match kind:
		"빨리 더하기": s = correct * 12.5
		"박자 맞추기": s = points / 6.0 * 100.0
		"순서 외우기": s = points
		_: s = found * 10.0 + (40.0 * clampf(left / (float(LIMIT[kind]) * 0.45), 0.0, 1.0) if found == 6 else 0.0)
	var n := clampi(int(round(s)), 0, 100)
	K.clear(bar)
	clock.text = ""
	K.clear(body)
	var c := K.card(body, "jb_popup", 16, Vector4(48, 44, 48, 48))
	K.text(c, "끝났어요", 40, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, "%d점" % n, 110, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	say_l = K.text(c, "결과를 보내는 중", 38, K.WHITE, "b", true, HORIZONTAL_ALIGNMENT_CENTER)
	scored.emit(n)


## 서버 답을 받은 뒤 부른다
func result(msg: String, good: bool) -> void:
	say_l.text = msg
	say_l.add_theme_color_override("font_color", K.GREEN if good else K.RED)
	K.btn(say_l.get_parent(), "확인", func(): closed.emit(), "gold", true, 44, 124)


# ---------------------------------------------------------------- 짝 맞추기

func _pairs() -> void:
	var w: Array = (WORDS.get(id, WORDS["code"]) as Array).duplicate()
	w.append_array(w.duplicate())
	w.shuffle()
	var gr := K.grid(body, 3, 16)
	for i in 12:
		var b := K.btn(gr, w[i], _flip.bind(i), "gold", true, 46, 210)
		cards.append({"b": b, "w": w[i], "done": false})
	lock = true
	await get_tree().create_timer(2.2).timeout
	for i in 12:
		_face(i, false)
	lock = false
	running = true


func _face(i: int, up: bool) -> void:
	var b: Button = cards[i]["b"]
	b.text = cards[i]["w"] if up else "?"
	var art := "jb_btn_gold" if up else "jb_btn_dark"
	for s in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, K.box(art, Vector4(30, 6, 30, 14)))
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, Color("1a1400") if up else K.DIM)


func _flip(i: int) -> void:
	if not running or lock or cards[i]["done"] or open_at.has(i):
		return
	_face(i, true)
	open_at.append(i)
	if open_at.size() < 2:
		return
	var a: int = open_at[0]
	if cards[a]["w"] == cards[i]["w"]:
		for x in [a, i]:
			cards[x]["done"] = true
			(cards[x]["b"] as Button).modulate = Color(0.55, 0.9, 0.6)
		open_at.clear()
		found += 1
		if found == 6:
			_end()
		return
	lock = true
	await get_tree().create_timer(0.55).timeout
	if over:
		return
	_face(a, false)
	_face(i, false)
	open_at.clear()
	lock = false


# ---------------------------------------------------------------- 빨리 더하기

func _sum() -> void:
	running = true
	_next_sum()


func _next_sum() -> void:
	K.clear(body)
	var a := randi_range(12, 49) + correct * 4
	var b := randi_range(11, 49) + correct * 3
	var sum := a + b
	var opts := [sum]
	for d in [10, -10, 1, -1, 2, -2, 9, 11]:
		opts.append(sum + d)
	var picks := opts.slice(1)
	picks.shuffle()
	picks = picks.slice(0, 3)
	picks.append(sum)
	picks.shuffle()
	K.text(body, "맞힌 수 %d / 8" % correct, 36, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	var c := K.card(body, "jb_inset", 0, Vector4(20, 40, 20, 44))
	K.text(c, "%d + %d" % [a, b], 120, K.WHITE, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	var gr := K.grid(body, 2, 18)
	for n in picks:
		K.btn(gr, str(n), _pick_sum.bind(n == sum), "blue", true, 64, 190)


func _pick_sum(good: bool) -> void:
	if not running:
		return
	if good:
		correct += 1
	else:
		left -= 2.0
	if correct >= 8:
		_end()
	else:
		_next_sum()


# ---------------------------------------------------------------- 박자 맞추기

func _beat() -> void:
	say_l = K.text(body, "초록 칸에서 누르세요", 46, K.WHITE, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.gap(body, 20)
	track = K.gauge(body, 0.0, "jb_bar_gold", 84)
	zone = _piece("jb_bar_green")
	dot = _piece("jb_bar_red")
	K.gap(body, 30)
	var b := K.btn(body, "지금!", func(): pass, "gold", true, 76, 260)
	b.button_down.connect(_hit)
	_new_zone()
	running = true


func _piece(art: String) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = K.Art.tex(art)
	for s in 4:
		n.set_patch_margin(s, 23)
	n.scale = Vector2(84 / 48.0, 84 / 48.0)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(n)
	return n


func _new_zone() -> void:
	var old := zone_at
	while absf(zone_at - old) < 0.2:
		zone_at = randf_range(0.15, 0.85)
	speed = 0.5 + beats * 0.1


func _move_dot(dt: float) -> void:
	phase += dt * speed
	t = pingpong(phase, 1.0)
	var w := track.size.x
	zone.position = Vector2(w * (zone_at - 0.11), 0)
	zone.size = Vector2(w * 0.22 / zone.scale.x, 48)
	dot.position = Vector2((w - 84) * t, 0)
	dot.size = Vector2(48, 48)


func _hit() -> void:
	if not running:
		return
	var w := track.size.x
	var off := absf(((w - 84) * t + 42) / w - zone_at) / 0.11
	var p := 1.0 if off <= 0.45 else (0.7 if off <= 1.0 else (0.3 if off <= 1.7 else 0.0))
	points += p
	beats += 1
	say_l.text = "%d / 6  %s" % [beats, "딱 맞았어요" if p == 1.0 else ("좋아요" if p == 0.7 else ("아슬아슬" if p > 0.0 else "빗나갔어요"))]
	say_l.add_theme_color_override("font_color", K.GREEN if p >= 0.7 else (K.ORANGE if p > 0.0 else K.RED))
	if beats >= 6:
		_end()
	else:
		_new_zone()


# ---------------------------------------------------------------- 순서 외우기

func _order() -> void:
	say_l = K.text(body, "", 46, K.WHITE, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.gap(body, 10)
	var gr := K.grid(body, 2, 20)
	var names: Array = PADS.get(id, PADS["speech"])
	for i in 4:
		pads.append(K.btn(gr, names[i], _tap.bind(i), ["gold", "red", "blue", "dark"][i], true, 56, 280))
	_show_seq()


func _show_seq() -> void:
	running = false
	typed = 0
	left = LIMIT[kind]
	seq.clear()
	for i in level + 3:
		seq.append(randi() % 4)
	say_l.text = "%d번째 판, 잘 보세요" % (level + 1)
	for p in pads:
		(p as Button).modulate = Color(0.4, 0.4, 0.45)
	await get_tree().create_timer(0.7).timeout
	for i in seq:
		pads[i].modulate = Color(1.25, 1.25, 1.25)
		await get_tree().create_timer(0.42).timeout
		pads[i].modulate = Color(0.4, 0.4, 0.45)
		await get_tree().create_timer(0.16).timeout
	for p in pads:
		(p as Button).modulate = Color.WHITE
	say_l.text = "순서대로 누르세요  0 / %d" % seq.size()
	running = true


func _tap(i: int) -> void:
	if not running:
		return
	var worth: float = [30.0, 30.0, 40.0][level]
	if seq[typed] != i:
		points += worth * typed / seq.size()
		_end()
		return
	typed += 1
	say_l.text = "순서대로 누르세요  %d / %d" % [typed, seq.size()]
	if typed < seq.size():
		return
	points += worth
	level += 1
	if level >= 3:
		_end()
	else:
		_show_seq()
