extends "res://ui/page.gd"
## 내 책상(회사원): 할 일을 미니게임으로 처리해 보너스와 승진 점수를 받고, 동료와 이달의 사원을 다투고, 몰래 딴짓한다

const Mini = preload("res://scenes/minigame.gd")
const SLACK := [["stock", "주식 창 보기", "숫자", "ji_invest"], ["game", "몰래 게임", "개발", "ind_game"], ["nap", "화장실 낮잠", "체력", "ji_ps_night"], ["chat", "메신저 수다", "말빨", "ji_messenger"]]

var mini: Control
var _ending := false


func _init() -> void:
	view_name = "work"


func build(d: Dictionary) -> void:
	if d.get("none", false):
		_none(d)
		return
	var sl: Dictionary = d["slack"]
	var hiding: bool = sl.get("k") != null
	K.title(root, "내 책상", "%s %s" % [d["company"], d["title"]], K.SOFT, "ji_staff")
	_desk(d, sl, hiding)
	_rank_up(d)
	if hiding:
		_hide(sl)
	else:
		_tasks(d)
		_slack(sl)
	_board(d)
	menu([["노조", "union", "ji_scout"], ["스톡옵션", "option", "ji_contract"], ["알바", "alba", "ind_retail"], ["배달 콜", "delivery", "ind_logistics"]])
	var r := K.row(root)
	K.btn(r, "회사 보기, 이직", go.bind("jobs"), "dark", true, 34, 104)
	if d.get("cid") != null:
		K.btn(r, "우리 회사 주가", go.bind("stock:" + str(d["cid"])), "dark", true, 34, 104)


func _none(d: Dictionary) -> void:
	K.title(root, "내 책상", "", K.SOFT, "ji_staff")
	var s := K.scene(root, "home_1", "", 440)
	_sit(s, "ch_worker_tired")
	var c := K.card(root, "jb_card_gold", 12)
	if d.get("path") == "founder":
		K.text(c, "나는 사장이에요", 42, K.GOLD, "k")
		K.text(c, "내 책상은 회사에 다니는 사람만 있어요.", 31, K.SOFT, "r", true)
		K.btn(c, "내 회사로", go.bind("company"), "gold", true)
		return
	K.text(c, "아직 책상이 없어요", 42, K.GOLD, "k")
	K.text(c, "회사에 들어가면 월급이 초마다 들어오고, 일을 잘하면 보너스와 승진이 따라와요.", 31, K.SOFT, "r", true)
	var r := K.row(c)
	K.btn(r, "회사 고르기", go.bind("jobs"), "gold", true)
	K.btn(r, "창업하기", go.bind("company:found"), "dark", true)


func _sit(s: Control, who: String) -> void:
	var p := TextureRect.new()
	p.texture = K.Art.tex(who)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.offset_left = -180
	p.offset_right = 180
	p.offset_top = -370
	p.offset_bottom = -20
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(p)


func _desk(d: Dictionary, sl: Dictionary, hiding: bool) -> void:
	var s := K.scene(root, "seat_%d" % int(d["title_n"]), "", 440)
	_sit(s, "ch_worker_tired" if hiding else ("ch_worker_happy" if (d["tasks"] as Array).is_empty() else "ch_worker_sit"))
	var b := PanelContainer.new()
	b.add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(28, 10, 28, 14)))
	b.set_anchors_preset(Control.PRESET_TOP_LEFT)
	b.offset_left = 16
	b.offset_top = 16
	s.add_child(b)
	var v := K.col(b, 0)
	K.text(v, "월급 초당 +%.0f원" % float(d["rate"]), 34, K.GOLD, "b")
	K.ticker(v, float(g.me().get("cash", 0)), float(d["rate"]), 30, K.WHITE, "통장 %s")
	if hiding and int(sl["left"]) > 0:
		var w := K.timer(s, int(sl["left"]), 90, K.RED)
		w.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		w.offset_left = -260
		w.offset_top = 20
		w.add_theme_constant_override("outline_size", 20)
		w.add_theme_color_override("font_outline_color", K.DARK)


func _rank_up(d: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold", 10)
	var r := K.row(c)
	if d.get("need") == null:
		K.text(r, "임원이에요. 더 오를 곳은 사장뿐이에요", 34, K.GOLD, "b")
		return
	K.text(r, "%s까지" % d["next_title"], 36, K.GOLD, "k")
	K.push(r)
	K.text(r, "승진 점수 %d / %d" % [int(d["pts"]), int(d["need"])], 32, K.WHITE, "b")
	K.gauge(c, float(d["pts"]) / float(d["need"]), "jb_bar_gold", 30)
	var full: bool = int(d["pts"]) >= int(d["need"])
	K.text(c, "점수가 다 찼어요. 사장이 승인하면 바로 승진해요." if full else "점수가 차면 승진하고 기본급이 12% 올라요.", 28, K.GREEN if full else K.SOFT, "r", true)


func _tasks(d: Dictionary) -> void:
	var ts: Array = d["tasks"]
	K.section(root, "할 일", "%d / 5" % ts.size(), K.ORANGE)
	for t in ts:
		var big: bool = t["big"]
		var c := K.card(root, "jb_card_red" if big else "jb_card", 0, Vector4(28, 18, 24, 22))
		var r := K.row(c, 16)
		K.icon(r, "ji_st_" + str(t["s"]), 88)
		var v := K.col(r, 2)
		if big:
			var h := K.row(v, 10)
			K.badge(h, "급한 일", 26)
			K.timer(h, int(t["left"]), 30, K.RED)
		K.text(v, t["t"], 37, K.WHITE, "b", true)
		K.text(v, "%s · 만점이면 +%s" % [t["how"], K.short(float(d["unit_pay"]) * (2.5 if big else 1.0))], 28, K.DIM)
		K.btn(r, "하기", _play.bind(t, d), "gold", false, 36, 108).custom_minimum_size.x = 150
	if ts.is_empty():
		K.text(root, "책상이 깨끗해요. 새 일이 오기 전에 딴짓을 해 볼까요?", 31, K.DIM, "r", true)
	if d.get("next_in") != null:
		K.timer(root, int(d["next_in"]), 29, K.DIM, "다음 일은 %s 뒤에 와요")


func _play(t: Dictionary, d: Dictionary) -> void:
	if mini != null:
		return
	if not (await act("work", {"act": "start", "id": int(t["id"])}, true)).get("ok", false):
		return
	mini = Mini.new()
	mini.kind = t["how"]
	mini.id = t["g"]
	mini.head = t["t"]
	mini.note = "점수만큼 보너스와 승진 점수를 받아요."
	mini.scored.connect(func(s: int):
		var r: Dictionary = await act("work", {"act": "done", "id": int(t["id"]), "score": s}, true)
		K.sfx("coin" if r.get("ok", false) else "bad")
		if mini != null:
			mini.result(str(r.get("msg", "")), bool(r.get("ok", false))))
	mini.closed.connect(func():
		mini.queue_free()
		mini = null
		(scroll.get_parent() as Control).visible = true
		redraw(), CONNECT_DEFERRED)
	(scroll.get_parent() as Control).visible = false
	add_child(mini)


# ---------------------------------------------------------------- 딴짓

func _slack(sl: Dictionary) -> void:
	K.section(root, "몰래 딴짓", "들킬 확률 %d%%" % int(sl["risk"]), K.RED if int(sl["risk"]) > 30 else K.ORANGE)
	if int(sl["cool"]) > 0:
		K.timer(root, int(sl["cool"]), 31, K.DIM, "눈치가 보여요. %s 뒤에 다시 할 수 있어요")
		return
	K.text(root, "20초를 버티면 능력치가 올라요. 들키면 벌금 %s에 승진 점수 10점을 잃어요. 자주 할수록 위험해요." % K.short(sl["fine"]), 28, K.DIM, "r", true)
	var gr := K.grid(root, 4, 10)
	for s in SLACK:
		var c := K.card_btn(gr, func():
			K.sfx("alert")
			act("work", {"act": "slack", "k": s[0]}), "jb_card", 2, Vector4(8, 14, 8, 16))
		K.icon(c, s[3], 80).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.cut(c, s[1], 27, K.WHITE, "b", HORIZONTAL_ALIGNMENT_CENTER)
		K.text(c, s[2] + " ↑", 27, K.GREEN, "b", false, HORIZONTAL_ALIGNMENT_CENTER)


func _hide(sl: Dictionary) -> void:
	var c := K.card(root, "jb_card_red", 14)
	if sl["k"] == "caught":
		K.text(c, "들켰어요!", 56, K.RED, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.btn(c, "자리로 돌아가기", func(): act("work", {"act": "slack_end"}, true), "dark", true, 38, 120)
		return
	for s in SLACK:
		if s[0] == sl["k"]:
			var r := K.row(c)
			K.icon(r, s[3], 110)
			var v := K.col(r, 2)
			K.text(v, "%s 중" % s[1], 46, K.WHITE, "k")
			K.text(v, "사장이나 동료가 보면 잡혀요. 끝나면 꼭 자리로 돌아가세요.", 29, K.SOFT, "r", true)
	var left := int(sl["left"])
	K.gauge(c, 1.0 - left / 20.0, "jb_bar_red", 34)
	var b := K.btn(c, "자리로 돌아가기" if left <= 0 else "숨죽이는 중", func():
		if _ending:
			return
		_ending = true
		var r: Dictionary = await act("work", {"act": "slack_end"})
		K.sfx("win" if r.get("ok", false) else "bad")
		_ending = false, "gold", true, 44, 130)
	b.disabled = left > 0


# ---------------------------------------------------------------- 이달의 사원

func _board(d: Dictionary) -> void:
	K.section(root, "이달의 사원", "1등 상금 %s" % K.short(d["prize"]), K.GOLD)
	var c := K.card(root, "jb_card", 14)
	var list: Array = d.get("board", [])
	var top := 1.0
	for p in list:
		top = maxf(top, float(p["pts"]))
	var i := 0
	for p in list:
		i += 1
		var r := K.row(c, 14)
		if i == 1:
			K.icon(r, "ji_rank", 56)
		else:
			K.text(r, str(i), 36, K.DIM, "k", false, HORIZONTAL_ALIGNMENT_CENTER).custom_minimum_size.x = 56
		var v := K.col(r, 4)
		var h := K.row(v, 10)
		K.text(h, str(p["name"]) + (" (나)" if p["me"] else ""), 33, K.GOLD if p["me"] else K.WHITE, "b")
		if p["user"] and not p["me"]:
			K.text(h, "유저 접속 중" if p.get("online") == true else "유저", 26, K.GREEN, "b")
		K.push(h)
		K.text(h, "%d점" % int(p["pts"]), 33, K.WHITE, "b")
		K.gauge(v, float(p["pts"]) / top, "jb_bar_gold" if p["me"] else ("jb_bar_blue" if p["user"] else "jb_bar_green"), 20)
		if p.get("slack", false) == true:
			K.btn(r, "일러바치기", func():
				K.sfx("alert")
				act("work", {"act": "catch", "id": int(p["id"])}), "red", false, 31, 96)
	K.timer(c, int(d["month_left"]), 28, K.ORANGE, "%s 뒤에 1등을 뽑아요")
