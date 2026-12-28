extends Control
## 알바 놀이 둘: 상하차(무게와 종류로 나누기), 편의점(거스름돈 맞추기). 문제는 서버가 주고 채점도 서버가 한다.

signal solved(ans: Array)
signal closed

const K = preload("res://ui/kit.gd")
const T = preload("res://ui/trade_kit.gd")
const BINS := [["일반", "prop_bin_blue"], ["냉장", "prop_bin_green"], ["취급주의", "prop_bin_red"], ["무거운 것", "prop_bin_yellow"]]
const BOX := {"norm": ["prop_parcel_normal", "일반 상자"], "cold": ["prop_parcel_cold", "냉장 상자"], "frag": ["prop_parcel_fragile", "깨지는 상자"]}
const CASH := [10000, 5000, 1000, 500, 100]

var kind := "load"
var q: Array = []
var ans: Array = []
var left := 32.0
var limit := 32.0
var running := false
var given := 0
var combo := 0
var body: VBoxContainer
var bar: VBoxContainer
var clock: Label
var box: Control
var stage: Control
var sum_l: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	limit = 32.0 if kind == "load" else 70.0
	left = limit
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 40
	v.offset_right = -40
	v.offset_top = 30
	v.offset_bottom = -24
	v.add_theme_constant_override("separation", 16)
	add_child(v)
	clock = K.title(v, "상하차" if kind == "load" else "편의점 계산대", "", K.GOLD, "ind_logistics" if kind == "load" else "ind_retail")
	bar = K.col(v, 0)
	body = K.col(v, 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	running = true
	_next()


func _process(dt: float) -> void:
	if not running:
		return
	left -= dt
	var s := "%d초" % int(ceil(maxf(left, 0.0)))
	if clock.text != s:
		clock.text = s
		K.clear(bar)
		K.gauge(bar, left / limit, "jb_bar_gold" if left > 8.0 else "jb_bar_red", 24)
	if left <= 0.0:
		_end()


func _next() -> void:
	if ans.size() >= q.size():
		_end()
		return
	K.clear(body)
	if kind == "load":
		_load(q[ans.size()])
	else:
		_store(q[ans.size()])


func _end() -> void:
	if not running:
		return
	running = false
	K.clear(body)
	K.text(body, "일당을 계산하는 중이에요", 40, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	solved.emit(ans)


func result(r: Dictionary) -> void:
	K.clear(body)
	K.clear(bar)
	clock.text = ""
	_space()
	var ok := bool(r.get("ok", false))
	var c := K.card(body, "jb_popup", 16, Vector4(44, 40, 44, 44))
	var art := ("ch_doyun_happy" if ok and float(r.get("pay", 0)) > 0 else "ch_doyun_sad") if kind == "load" else ("ch_seoa_happy" if ok and float(r.get("pay", 0)) > 0 else "ch_seoa_worried")
	K.icon(c, art, 340).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if ok:
		K.text(c, "+" + K.won(r["pay"]), 90, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, str(r.get("msg", "")), 34, K.WHITE if ok else K.RED, "b", true, HORIZONTAL_ALIGNMENT_CENTER)
	K.btn(c, "확인", func(): closed.emit(), "gold", true, 44, 124)
	_space()


# ---------------------------------------------------------------- 상하차

func _load(x: Dictionary) -> void:
	var b: Array = BOX[x["t"]]
	K.text(body, "%d / %d번째 상자%s" % [ans.size() + 1, q.size(), " · 연속 %d" % combo if combo > 2 else ""], 34, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	stage = K.scene(body, "bg_logistics", "", 600)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	T.stand(stage, "ch_doyun_point", 0.14, 330, 40)
	box = T.stand(stage, b[0], 0.55, 380, 90)
	var tag := K.badge(stage, "%s  %dkg" % [b[1], int(x["kg"])], 46)
	tag.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tag.offset_bottom = -16
	tag.offset_top = -86
	var belt := func():  # 상자를 그림 속 컨베이어 위에 올린다. 그림은 칸에 맞춰 잘리므로 배율을 따라간다
		var y := stage.size.y / 2.0 + 0.215 * 1920.0 * maxf(stage.size.x / 1080.0, stage.size.y / 1920.0)
		box.offset_top = y - stage.size.y - 380.0
		box.offset_bottom = y - stage.size.y
	stage.resized.connect(belt)
	belt.call()
	box.offset_left += 500
	box.offset_right += 500
	var tw := box.create_tween().set_parallel()
	tw.tween_property(box, "offset_left", box.offset_left - 500, 0.16)
	tw.tween_property(box, "offset_right", box.offset_right - 500, 0.16)
	K.text(body, "20kg부터는 무조건 무거운 것. 그 아래는 종류대로 나눠요.", 31, K.GOLD, "b", true, HORIZONTAL_ALIGNMENT_CENTER)
	var gr := K.grid(body, 4, 12)
	for i in 4:
		var c := K.card(gr, "jb_card", 4, Vector4(8, 14, 8, 18))
		var p := c.get_parent() as Control
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_bin(i, x))
		K.icon(c, BINS[i][1], 170).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.text(c, BINS[i][0], 34, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)


func _bin(i: int, x: Dictionary) -> void:
	if not running:
		return
	var want := 3 if int(x["kg"]) >= 20 else int({"norm": 0, "cold": 1, "frag": 2}[x["t"]])
	combo = combo + 1 if want == i else 0
	if want != i:
		left -= 1.0
	_mark(want == i)
	ans.append(i)
	_next.call_deferred()


## 맞으면 반짝, 틀리면 깨짐
func _mark(good: bool) -> void:
	var r := TextureRect.new()
	r.texture = K.Art.tex("fx_sparkle" if good else "fx_lose")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.size = Vector2(300, 300)
	r.position = Vector2(size.x / 2.0 - 150, size.y * 0.32)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 5
	add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, 0.35)
	tw.tween_callback(r.queue_free)


# ---------------------------------------------------------------- 편의점

func _store(x: Dictionary) -> void:
	given = 0
	_space()
	K.text(body, "손님 %d / %d" % [ans.size() + 1, q.size()], 34, K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	var h := K.row(body, 20)
	K.icon(h, ["ch_citizen_a", "ch_citizen_b"][ans.size() % 2], 300)
	var p := K.card(h, "jb_paper", 6, Vector4(30, 24, 30, 28))
	for it in x["items"]:
		var r := K.row(p)
		K.cut(r, "%s x%d" % [it["n"], int(it["c"])], 34, K.INK, "b")
		K.text(r, "%s원" % K.comma(float(it["p"]) * float(it["c"])), 34, K.INK, "b")
	K.gap(p, 6)
	var r2 := K.row(p)
	K.text(r2, "받은 돈", 38, Color("a02020"), "k")
	K.push(r2)
	K.text(r2, K.won(x["cash"]), 42, Color("a02020"), "k")
	var c := K.card(body, "jb_inset", 0, Vector4(20, 16, 20, 20))
	K.text(c, "거스름돈", 30, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	sum_l = K.text(c, "0원", 84, K.GOLD, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	var gr := K.grid(body, 3, 14)
	for m in CASH:
		K.btn(gr, K.comma(m), func():
			given += m
			sum_l.text = K.won(given), "blue" if m >= 1000 else "dark", true, 46, 150)
	K.btn(gr, "지우기", func():
		given = 0
		sum_l.text = "0원", "red", true, 40, 150)
	K.btn(body, "거슬러 주기", _pay.bind(x), "gold", true, 50, 160)
	_space()


func _space() -> void:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(c)


func _pay(x: Dictionary) -> void:
	if not running:
		return
	var tot := 0
	for it in x["items"]:
		tot += int(it["p"]) * int(it["c"])
	_mark(given == int(x["cash"]) - tot)
	ans.append(given)
	_next()
