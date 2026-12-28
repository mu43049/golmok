extends "res://ui/page.gd"
## 입사할 회사 고르기: 궁합과 예상 월급을 보고 지원하면 연봉 협상으로 간다

const MONTH := 14400.0

var mode := "fit"
var pick := ""
var shown := 8
var wage := 1800000.0   # 유저 회사에 지원할 때 내가 부르는 조건
var bonus := 20.0
var job: Dictionary = {}
var passive := ""
var founder := false


func _init() -> void:
	view_name = "jobs"


func _ready() -> void:
	super()
	founder = g.me().get("path") == "founder"
	_peek()


## 다니는 회사의 자세한 값과 패시브는 홈 화면 값에만 있다
func _peek() -> void:
	var d: Dictionary = await g.rpc_call("gm_sync", {"p_token": g.token, "p_focus": "-", "p_full": false, "p_view": "home", "p_arg": ""})
	var h: Variant = d.get("data")
	if h is Dictionary:
		job = h["job"] if h.get("job") is Dictionary else {}
		passive = str(h.get("passive", ""))
		redraw()


func _key(x: Dictionary) -> String:
	return "f%d" % int(x["firm"]) if x["user"] else str(x["cid"])


func _pay(x: Dictionary) -> Array:
	return [wage, bonus] if x["user"] else [float(x["wage"]), float(x["bonus"])]


func _mean(x: Dictionary) -> float:
	var p := _pay(x)
	return p[0] + p[1] / 100.0 * float(x["power"]) * float(x["unit"]) * MONTH * (0.6 + float(x["fit"]) * 0.006)


func build(d: Dictionary) -> void:
	K.title(root, "어디에 입사할까", "", K.SOFT, "ji_contract")
	if founder:
		K.text(root, "지금은 사장이라 지원할 수 없어요. 회사를 접으면 취직할 수 있어요.", 31, K.ORANGE, "r", true)
	if d.get("has_job", false):
		_now()
	var ofs: Array = d.get("offers", [])
	if not ofs.is_empty():
		K.section(root, "진행 중인 협상", "%d / 5" % ofs.size())
		for o in ofs:
			var c := K.card_btn(root, go.bind("offer:%d" % int(o["id"])), "jb_card_gold" if o["mine"] else "jb_card", 0, Vector4(28, 16, 28, 20))
			var r := K.row(c)
			K.cut(r, o["name"], 36, K.WHITE, "b")
			K.text(r, "월 " + K.short(o["wage"]), 32, K.SOFT, "b")
			K.text(r, "답하기" if o["mine"] else "기다리는 중", 32, K.GOLD if o["mine"] else K.DIM, "b")
	K.chips(root, [["fit", "궁합순"], ["wage", "급여순"], ["user", "유저 회사"], ["corp", "상장사"]], mode, func(m):
		mode = m
		pick = ""
		shown = 8
		redraw())
	var all: Array = d["list"] if d.get("list") is Array else []
	var list := all.filter(func(x): return x["user"] == (mode == "user") if mode in ["user", "corp"] else true)
	# 값이 같을 때 이름으로 줄 세워야 초마다 순서가 뒤바뀌지 않는다
	list.sort_custom(func(a, b):
		var x := _mean(a) if mode == "wage" else float(a["fit"])
		var y := _mean(b) if mode == "wage" else float(b["fit"])
		return str(a["name"]) < str(b["name"]) if x == y else x > y)
	if list.is_empty():
		K.text(root, "지금은 지원할 회사가 없어요.", 32, K.DIM)
	var sel := {}
	for x in list.slice(0, shown):
		var on := _key(x) == pick
		if on:
			sel = x
		_firm(x, on)
		if on:
			_chart(x)
	if list.size() > shown:
		K.btn(root, "더 보기 (%d곳 남음)" % (list.size() - shown), func():
			shown += 10
			redraw(), "dark", true, 33, 100)
	if not founder:
		K.gap(foot, 10)
		var b := K.btn(foot, "%s에 지원하고 연봉 협상" % sel["name"] if not sel.is_empty() else "회사를 골라 주세요", _apply.bind(sel), "gold", true, 40, 130)
		b.disabled = sel.is_empty()
		K.gap(foot, 24)


func _now() -> void:
	var c := K.card(root, "jb_card_blue", 10)
	var r := K.row(c, 16)
	var v := K.col(r, 2)
	K.text(v, "지금 다니는 회사", 28, K.DIM)
	if job.is_empty():
		K.text(v, "불러오는 중", 38, K.WHITE, "b")
		return
	K.cut(v, "%s %s" % [job["company"], job["title"]], 40, K.WHITE, "k")
	K.text(v, "월 %s + 성과급 %d%%%s" % [K.short(job["wage"]), int(job["bonus"]), " · 계약 %d달 남음" % int(job["ends_in"]) if job.get("ends_in") != null else ""], 29, K.SOFT)
	K.btn(r, "퇴사", _quit, "red", false, 34, 100).custom_minimum_size.x = 150


func _quit() -> void:
	var n := "쌓인 월급 %s을 정산받고 나와요." % K.short(job["accrued"])
	if job.get("ends_in") != null and int(job["ends_in"]) > 0:
		n += " 계약이 %d달 남아서 계약서에 적은 위약금을 내야 해요." % int(job["ends_in"])
	if await confirm("%s 퇴사" % job["company"], n, "사표 내기"):
		if (await act("quit")).get("ok", false):
			job = {}
			redraw()


func _firm(x: Dictionary, on: bool) -> void:
	var c := K.card_btn(root, func():
		pick = "" if on else _key(x)
		redraw(), "jb_card_gold" if on else "jb_card", 0, Vector4(28, 18, 28, 22))
	var r := K.row(c, 18)
	K.icon(r, "ind_" + str(K.IND.get(str(x["ind_name"]), "")), 92)
	var v := K.col(r, 2)
	var h := K.row(v, 12)
	K.text(h, x["name"], 38, K.WHITE, "b")
	K.text(h, "유저 회사" if x["user"] else "상장사", 28, K.GREEN if x["user"] else K.BLUE, "b")
	var sub := str(x["ind_name"])
	if x["user"]:
		sub += " · 직원 %d / %d · 대표 %s%s" % [int(x["staff"]), int(x["cap"]), x["boss"], " 접속 중" if x.get("online", false) else ""]
	K.cut(v, sub, 28, K.DIM)
	if x["user"]:
		K.cut(v, str(x["hiring"]) if x.get("hiring") != null else "급여는 협상으로 정해요", 30, K.WHITE)
	else:
		var b := K.row(v, 12)
		K.text(b, "기본 %s + 성과급 %d%%" % [K.short(x["wage"]), int(x["bonus"])], 30, K.WHITE)
		K.text(b, "주가 " + K.pct(x["last"], x["ref"]), 27, K.tone(float(x["last"]) - float(x["ref"])))
	var f := int(x["fit"])
	var q := K.col(r, 0)
	q.size_flags_horizontal = Control.SIZE_SHRINK_END
	K.text(q, "궁합", 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(q, "%d%%" % f, 50, K.GREEN if f >= 80 else (K.GOLD if f >= 50 else K.DIM), "k", false, HORIZONTAL_ALIGNMENT_RIGHT)


## 이번 달 운의 확률(서버 gm.new_luck과 같은 식)로 예상 월급의 분포를 그린다
func _chart(x: Dictionary) -> void:
	var c := K.card(root, "jb_card", 12)
	if x["user"]:
		var w := K.row(c)
		K.text(w, "부를 월 기본급", 31, K.SOFT)
		K.push(w)
		K.stepper(w, wage, 500000, 10000000, 100000, K.short, func(n):
			wage = n
			redraw())
		var b := K.row(c)
		K.text(b, "부를 성과급", 31, K.SOFT)
		K.push(b)
		K.stepper(b, bonus, 0, 80, 5, func(n): return "%d%%" % int(n), func(n):
			bonus = n
			redraw())
	var h := K.row(c)
	K.cut(h, "%s에 가면 받는 돈" % x["name"], 36, K.WHITE, "b")
	K.text(h, "운은 달마다 뽑혀요", 28, K.DIM)
	var pay := _pay(x)
	var per: float = pay[1] / 100.0 * float(x["power"]) * float(x["unit"]) * MONTH
	var mid := 0.6 + float(x["fit"]) * 0.006
	var worker := passive == "worker"
	var sd := 0.18 if worker else 0.33
	var lo := maxf(0.75 if worker else 0.35, mid * (1.0 - 2.4 * sd))
	var hi := minf(2.3, mid * (1.0 + 2.4 * sd))
	var bins := []
	bins.resize(8)
	bins.fill(0.0)
	var z := -3.4
	while z <= 3.4:
		var l := clampf(mid * (1.0 + z * sd), lo, hi)
		bins[clampi(int((l - lo) / (hi - lo) * 8.0), 0, 7)] += exp(-z * z / 2.0)
		z += 0.02
	var top: float = bins.max()
	var box := K.row(c, 10)
	box.custom_minimum_size = Vector2(0, 190)
	for i in 8:
		var l0 := lo + (hi - lo) * (i + 0.5) / 8.0
		var bar := ColorRect.new()
		bar.color = K.RED if l0 > mid * (1.0 + 1.3 * sd) else (K.GOLD if l0 >= mid * (1.0 - sd) else Color("5b6b8c"))
		bar.custom_minimum_size = Vector2(0, maxf(8.0, 186.0 * bins[i] / top))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_END
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(bar)
	var r := K.row(c)
	K.text(r, K.short(pay[0] + per * lo), 29, K.DIM)
	K.push(r)
	K.text(r, "보통 %s ~ %s" % [K.short(pay[0] + per * mid * (1.0 - sd)), K.short(pay[0] + per * mid * (1.0 + sd))], 30, K.GOLD, "b")
	K.push(r)
	K.text(r, "대박 " + K.short(pay[0] + per * hi), 29, K.RED)
	K.text(c, "궁합이 높을수록 그래프가 오른쪽으로 가요." + ("" if x["user"] else " 상장사는 회사 주가가 좋으면 성과급도 늘어요."), 29, K.SOFT, "r", true)


func _apply(x: Dictionary) -> void:
	var p := {"cid": x.get("cid")}
	if x["user"]:
		p = {"firm": int(x["firm"]), "terms": {"wage": wage, "bonus": bonus, "stock": 0, "title": 1, "months": 3, "fee": 500000}}
	var r := await act("offer", p)
	if r.get("ok", false) and r.get("offer") != null:
		go("offer:%d" % int(r["offer"]))
