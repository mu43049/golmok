extends "res://ui/page.gd"
## 생활: 자기계발(미니게임), 집(이사, 유저 건물에 세 들기), 내 일자리 요약, 밑바닥 일

const Mini = preload("res://scenes/minigame.gd")
const AC := {"code": "ji_ac_study", "study": "ji_ac_study", "license": "ji_ac_license", "gym": "ji_st_body", "speech": "ji_st_talk", "network": "ji_st_sales"}

var tab := "study"
var mini: Control
var job: Dictionary = {}
var firm: Dictionary = {}
var peeked := false


func _init() -> void:
	view_name = "life"


func _ready() -> void:
	super()
	var tm := Timer.new()
	tm.wait_time = 15.0
	tm.autostart = true
	tm.timeout.connect(_peek)
	add_child(tm)
	_peek()


## 일자리 값은 홈 화면 값에만 있어서 가끔 따로 받아 온다
func _peek() -> void:
	var d: Dictionary = await g.rpc_call("gm_sync", {"p_token": g.token, "p_focus": "-", "p_full": false, "p_view": "home", "p_arg": ""})
	var h: Variant = d.get("data")
	if not h is Dictionary:
		return
	job = h["job"] if h.get("job") is Dictionary else {}
	firm = h["firm"] if h.get("firm") is Dictionary else {}
	peeked = true
	redraw()


func _extra_sig() -> String:
	return str(g.me().get("free", 0))


func build(d: Dictionary) -> void:
	var left := maxi(0, int(d["acts_max"]) - int(d["acts"]))
	K.title(root, "생활", "남은 활동 %d / %d" % [left, int(d["acts_max"])], K.GOLD if left > 0 else K.RED, "ji_life")
	K.tabs(root, [["study", "자기계발"], ["home", "집"], ["job", "내 일자리"]], tab, func(t):
		tab = t
		scroll.scroll_vertical = 0
		redraw())
	match tab:
		"study": _study(d, left)
		"home": _homes(d)
		"job": _job()


func _study(d: Dictionary, left: int) -> void:
	menu([["중고장터", "flea", "ind_shop"], ["리셀", "resell", "ind_fashion"], ["배달 콜", "delivery", "ind_logistics"], ["알바", "alba", "ind_retail"]])
	K.text(root, "능력치는 자기계발로 올라요. 회사원은 몰래 딴짓해도 조금 올라요.", 30, K.SOFT, "r", true)
	if left == 0:
		var w := K.row(root)
		K.text(w, "오늘 활동을 다 썼어요.", 30, K.ORANGE, "b")
		K.push(w)
		K.timer(w, int(d["month_left"]), 30, K.ORANGE, "%s 뒤에 채워져요")
	for a in d.get("activities", []):
		var c := K.card(root, "jb_card", 0, Vector4(28, 18, 24, 22))
		var r := K.row(c, 16)
		K.icon(r, AC.get(a["id"], ""), 76)
		var v := K.col(r, 2)
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var h := K.row(v, 12)
		K.text(h, a["name"], 38, K.WHITE, "b")
		K.text(h, "%s %.1f" % [K.STATS[a["stat"]], float(d["stats"].get(a["stat"], 0))], 29, K.GREEN, "b")
		K.text(v, "%s · 만점이면 +%.2f" % [a["how"], float(a["gain"])], 28, K.DIM)
		K.text(r, K.short(a["cost"]), 32, K.WHITE, "b")
		var poor := float(g.me().get("free", 0)) < float(a["cost"])
		var b := K.btn(r, "돈 부족" if poor and left > 0 else "하기", _play.bind(a), "gold", false, 34, 100)
		b.custom_minimum_size.x = 150
		b.disabled = left == 0 or poor
	var cur: Dictionary = d["homes"][int(d["home"]) - 1]
	var hc := K.card_btn(root, func():
		tab = "home"
		scroll.scroll_vertical = 0
		redraw(), "jb_card", 6)
	var hr := K.row(hc)
	K.text(hr, "내 집 " + str(cur["name"]), 36, K.WHITE, "b")
	K.push(hr)
	K.text(hr, "이사하기 →", 31, K.GOLD, "b")
	K.text(hc, "월세 %s, 밀린 횟수 %d / 3. 집이 좋아지면 활동 횟수가 늘어요." % [K.short(cur["rent"]), int(d["miss"])], 29, K.DIM, "r", true)
	_street()


func _street() -> void:
	var c := K.card(root, "jb_card_red", 0, Vector4(30, 20, 26, 24))
	var r := K.row(c, 16)
	K.icon(r, "ji_ac_street", 76)
	var v := K.col(r, 2)
	K.text(v, "밑바닥 일 (재기용)", 37, K.WHITE, "b")
	K.text(v, "골목에서 폐지와 고철을 주워 팔아요. 파산해도 바로 할 수 있어요.", 28, K.SOFT, "r", true)
	K.btn(r, "보기", go.bind("street"), "dark", false, 34, 100).custom_minimum_size.x = 150


# ---------------------------------------------------------------- 미니게임

func _play(a: Dictionary) -> void:
	if mini != null:
		return
	mini = Mini.new()
	mini.kind = a["how"]
	mini.id = a["id"]
	mini.head = a["name"]
	mini.note = "%s 능력이 올라요. 비용 %s은 게임이 끝날 때 내요." % [K.STATS[a["stat"]], K.short(a["cost"])]
	mini.scored.connect(func(s: int):
		var r: Dictionary = await act("act", {"id": a["id"], "score": s}, true)
		if mini != null:
			mini.result(str(r.get("msg", "")), bool(r.get("ok", false))))
	mini.closed.connect(func():
		mini.queue_free()
		mini = null
		(scroll.get_parent() as Control).visible = true
		redraw(), CONNECT_DEFERRED)
	(scroll.get_parent() as Control).visible = false
	add_child(mini)


# ---------------------------------------------------------------- 집

func _homes(d: Dictionary) -> void:
	var n := int(d["home"])
	var cur: Dictionary = d["homes"][n - 1]
	K.scene(root, "home_%d" % n, "", 440)
	var c := K.card(root, "jb_card_gold", 10)
	var h := K.row(c)
	K.text(h, "지금 " + str(cur["name"]), 42, K.GOLD, "k")
	K.push(h)
	K.timer(h, int(d["month_left"]), 30, K.ORANGE, "월세까지 %s")
	K.kv(c, "월세 (짠돌이라 15% 싸요)" if d.get("passive") == "saver" else "월세", K.short(cur["rent"]))
	K.kv(c, "맡긴 보증금", K.short(d["deposit"]))
	K.kv(c, "집주인", str(d["landlord"]) if d.get("landlord") != null else "없음")
	K.kv(c, "밀린 횟수", "%d / 3" % int(d["miss"]), K.RED if int(d["miss"]) > 0 else K.WHITE)
	K.text(c, "세 번 밀리면 쫓겨나 원룸으로 돌아가요.", 28, K.DIM, "r", true)
	K.section(root, "이사하기", "지금 보증금을 빼고 계산해요")
	for x in d["homes"]:
		var here := int(x["n"]) == n
		var need := float(x["dep"]) - float(d["deposit"])
		var b := K.card(root, "jb_card_gold" if here else "jb_card", 8, Vector4(28, 18, 24, 22))
		var r := K.row(b)
		var t := K.scene(r, "home_%d" % int(x["n"]), "", 110)
		t.custom_minimum_size.x = 190
		t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var v := K.col(r, 4)
		K.text(v, x["name"], 38, K.GOLD if here else K.WHITE, "b")
		K.text(v, "월세 %s · 보증금 %s" % [K.short(x["rent"]), K.short(x["dep"])], 29, K.SOFT, "r", true)
		K.text(r, "활동 %d번" % int(x["acts"]), 32, K.GREEN, "b")
		var mb := K.btn(r, "사는 중" if here else "이사", _move.bind(x, need), "gold", false, 34, 100)
		mb.custom_minimum_size.x = 160
		mb.disabled = here
	var rooms: Array = d.get("rooms", [])
	K.section(root, "유저 건물에 세 들기", "%d곳" % rooms.size())
	if rooms.is_empty():
		K.text(root, "지금 빈 방이 있는 유저 건물이 없어요.", 30, K.DIM)
	else:
		K.text(root, "월세가 건물 주인에게 가요. 내 집 단계의 월세에 비율을 곱해서 내요.", 29, K.DIM, "r", true)
	for x in rooms:
		var rb := K.card(root, "jb_card", 0, Vector4(28, 18, 24, 22))
		var r := K.row(rb)
		var v := K.col(r, 2)
		K.text(v, x["name"], 35, K.WHITE, "b", true)
		K.text(v, "주인 %s · 빈 방 %d개" % [x["owner"], int(x["free"])], 29, K.DIM)
		var pv := K.col(r, 0)
		pv.size_flags_horizontal = Control.SIZE_SHRINK_END
		var pay := float(cur["rent"]) * float(x["pct"]) / 100.0 * (0.85 if d.get("passive") == "saver" else 1.0)
		K.text(pv, "월 " + K.short(pay), 32, K.tone(float(x["pct"]) - 100.0, K.WHITE), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(pv, "기준의 %d%%" % int(x["pct"]), 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.btn(r, "들어가기", func(): act("estate", {"act": "rent_in", "id": int(x["id"])}), "blue", false, 33, 100)


func _move(x: Dictionary, need: float) -> void:
	var t := "보증금 %s을 더 내요." % K.short(need) if need > 0 else ("보증금 %s을 돌려받아요." % K.short(-need) if need < 0 else "보증금은 그대로예요.")
	if await confirm("%s 이사" % x["name"], "%s 월세는 %s, 활동은 하루 %d번이에요." % [t, K.short(x["rent"]), int(x["acts"])], "이사하기"):
		await act("move", {"n": int(x["n"])})


# ---------------------------------------------------------------- 일자리

func _job() -> void:
	if not peeked:
		K.text(root, "불러오는 중", 32, K.DIM)
	elif not job.is_empty():
		var c := K.card(root, "jb_card", 12)
		var h := K.row(c)
		K.cut(h, job["company"], 44, K.WHITE, "k")
		K.badge(h, "유저 회사" if job["user_firm"] else "상장사", 28)
		K.text(c, "%s, 초마다 통장으로" % job["title"], 30, K.DIM)
		K.text(c, "초당 +%.0f원" % float(job["rate"]), 54, K.GOLD, "k")
		var gr := K.grid(c, 3, 10)
		var lk := float(job["luck"])
		K.tile(gr, "이번 달 번 돈", K.short(job["accrued"]))
		K.tile(gr, "회사 궁합", "%d%%" % int(job["fit"]), K.GREEN if int(job["fit"]) >= 80 else K.GOLD)
		K.tile(gr, "이번 달 운", "x%.2f" % lk, K.tone(lk - 1.0))
		K.tile(gr, "월 기본급", K.short(job["wage"]))
		K.tile(gr, "성과급", "%d%%" % int(job["bonus"]))
		K.tile(gr, "계약", "%d달 남음" % int(job["ends_in"]) if job.get("ends_in") != null else "정규직")
		K.btn(c, "내 책상으로", go.bind("work"), "gold", true)
	elif not firm.is_empty():
		var c := K.card(root, "jb_card", 12)
		K.text(c, "%s 대표" % firm["name"], 44, K.WHITE, "k")
		K.text(c, "내 회사가 곧 내 일자리예요. 취직하려면 회사를 접어야 해요.", 31, K.SOFT, "r", true)
		K.btn(c, "내 회사로", go.bind("company"), "gold", true)
	else:
		var c := K.card(root, "jb_card_gold", 12)
		K.text(c, "구직 중이에요", 42, K.GOLD, "k")
		K.text(c, "능력치에 맞는 회사를 고르거나 직접 회사를 차리세요.", 31, K.SOFT, "r", true)
		var r := K.row(c)
		K.btn(r, "회사 고르기", go.bind("jobs"), "gold", true)
		K.btn(r, "창업하기", go.bind("company:found"), "dark", true)
	_street()
