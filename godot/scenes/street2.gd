extends "res://ui/page.gd"
## 밑바닥 일: 폐지 수색 미니게임(scavenge.gd, 옛 그림체)을 불러 하고 돌아온다. 정산은 서버가 한다.

const UI = preload("res://ui/ui.gd")
const Scavenge = preload("res://scenes/scavenge.gd")
const NEED_H := 1810.0  # 수색 화면이 쓰는 세로 길이

var game: Control


func _extra_sig() -> String:
	return str(g.goods()) + str(g.me().get("cash", 0))


func build(_d: Dictionary) -> void:
	K.btn(root, "← 생활", go.bind("life"), "dark", false, 31, 92).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	K.title(root, "밑바닥 일", K.won(g.me().get("cash", 0)), K.GOLD, "ji_ac_street")
	var s := K.scene(root, "bg_street_night", "bg_street_night", 560)
	var p := TextureRect.new()
	p.texture = K.Art.tex("ch_player_walk_cart")
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.offset_left = -200
	p.offset_right = 200
	p.offset_top = -410
	p.offset_bottom = -10
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(p)
	K.section(root, "고물 시세", "초마다 바뀌어요")
	var gr := K.grid(root, 3)
	for e in g.goods():
		var c := K.card(gr, "jb_card", 0, Vector4(24, 16, 24, 20))
		K.text(c, "%s (%s)" % [e["name"], e.get("unit", "kg")], 29, K.DIM)
		K.text(c, K.won(e["price"]), 40, K.WHITE, "b")
		K.text(c, K.pct(e["price"], e["ref"]), 29, K.tone(float(e["price"]) - float(e["ref"])), "b")
	var h := K.card(root, "jb_card", 8)
	K.text(h, "하는 법", 36, K.WHITE, "b")
	K.text(h, "30초 동안 골목의 물건을 손수레로 끌어 담으세요. 다 담고 출발하면 그때 시세로 팔려요. 빈칸 없이 채울수록 많이 벌어요.", 31, K.SOFT, "r", true)
	K.btn(foot, "수색 시작", _start, "gold", true, 46, 134)
	K.gap(foot, 24)


func _start() -> void:
	if game != null:
		return
	game = Scavenge.new()
	game.theme = UI.font_theme()
	var k := minf(1.0, size.y / NEED_H)
	game.scale = Vector2(k, k)
	game.position = Vector2((size.x - 1080.0 * k) / 2.0, 0)
	game.size = Vector2(1080, size.y / k)
	(scroll.get_parent() as Control).visible = false
	game.finished.connect(func():
		game.queue_free()
		game = null
		(scroll.get_parent() as Control).visible = true
		redraw(), CONNECT_DEFERRED)
	add_child(game)
