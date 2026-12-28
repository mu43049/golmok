extends "res://ui/page.gd"
## 시작 설정: 1 능력치와 패시브 → 2 창업이냐 취직이냐 → 3 회사 이름과 업종. 취직은 시작한 뒤 회사를 고른다.

const USE := {"dev": "IT, 게임, 보안", "sales": "수주, 유통, 광고", "craft": "건설, 정비, 제조", "num": "금융, 회계", "talk": "협상, 광고, 중개", "body": "물류, 농수산"}
const TOTAL := 20

var step := 1
var stats := {"dev": 4, "sales": 4, "craft": 3, "num": 3, "talk": 3, "body": 3}
var passive := ""
var path := "founder"
var firm := ""
var ind := "it"


func _init() -> void:
	view_name = "setup"


func _power(i: Dictionary) -> float:
	return float(stats[i["s1"]]) + float(stats[i["s2"]]) * 0.5


func _fit(i: Dictionary) -> int:
	return mini(99, int(round(_power(i) / 8.2 * 100.0)))


func build(d: Dictionary) -> void:
	var inds: Array = d.get("inds", [])
	match step:
		1: _one()
		2: _two(inds)
		3: _three(inds)


func _one() -> void:
	var left := TOTAL
	for k in stats:
		left -= int(stats[k])
	K.title(root, "나는 어떤 사람인가", "1 / 3")
	K.section(root, "능력치", "남은 점수 %d" % left, K.GOLD if left > 0 else K.GREEN)
	var c := K.card(root, "jb_card", 6)
	for k in stats:
		var v := int(stats[k])
		var r := K.row(c, 14)
		K.icon(r, "ji_st_" + k, 72)
		var n := K.col(r, 0)
		n.custom_minimum_size = Vector2(230, 0)
		n.size_flags_horizontal = Control.SIZE_FILL
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		K.text(n, K.STATS[k], 36, K.WHITE, "b")
		K.text(n, USE[k], 26, K.DIM)
		K.gauge(r, v / 10.0)
		K.stepper(r, v, 0, 10 if left > 0 else v, 1, func(x): return "%d" % x, func(x):
			stats[k] = int(x)
			redraw())
	K.section(root, "패시브", "하나만, 나중에 못 바꿔요", K.ORANGE)
	var gr := K.grid(root, 2)
	for p in K.PASSIVES:
		var b := K.card_btn(gr, func():
			passive = p
			redraw(), "jb_card_gold" if passive == p else "jb_card", 2)
		var h := K.row(b, 12)
		K.icon(h, "ji_ps_" + p, 64)
		K.text(h, K.PASSIVES[p][0], 36, K.GOLD if passive == p else K.WHITE, "b")
		K.text(b, K.PASSIVES[p][1], 28, K.SOFT, "r", true)
	K.text(root, "능력치는 본업으로는 안 오르고 퇴근 후 활동으로만 올라요. 처음 고른 게 오래 가요.", 30, K.ORANGE, "r", true)
	var nx := K.btn(foot, "다음" if left == 0 and passive != "" else ("점수를 %d점 더 나눠 주세요" % left if left > 0 else "패시브를 골라 주세요"), func():
		step = 2
		scroll.scroll_vertical = 0
		redraw(), "gold", true, 42, 130)
	nx.disabled = left != 0 or passive == ""
	K.gap(foot, 24)


func _best(inds: Array) -> String:
	var a := inds.duplicate()
	a.sort_custom(func(x, y): return _power(x) > _power(y))
	var out := PackedStringArray()
	for i in mini(3, a.size()):
		out.append("%s %d%%" % [a[i]["name"], _fit(a[i])])
	return ", ".join(out)


func _two(inds: Array) -> void:
	K.title(root, "어떻게 살 것인가", "2 / 3")
	K.text(root, "둘 다 원룸에서 시작해요. 나중에 사표를 내고 창업하거나 회사를 접고 취직할 수 있어요.", 30, K.DIM, "r", true)
	for o in [["founder", "창업한다", "정부 창업지원금을 받은 1인 스타트업 사장", [["시작 자금", "1,000만원"], ["직원", "0명"], ["사무실", "공유 책상"]], "회사 매출이 초마다 들어와요. 직원을 뽑고, 일감을 따내고, 키워서 상장해요. 관리를 못 하면 금고가 말라요.", "ch_boss_m_sit"],
			["employee", "월급쟁이로 산다", "회사를 골라 입사하는 신입 사원", [["시작 자금", "첫 월급부터"], ["받는 돈", "성과만큼"], ["위험", "낮음"]], "능력치가 회사 업종에 맞을수록 성과가 잘 나와요. 매달 운도 섞여서, 잘 맞게 고른 사람이 많이 받아 가요.", "ch_worker_sit"]]:
		var on: bool = path == o[0]
		var c := K.card_btn(root, func():
			path = o[0]
			redraw(), "jb_card_gold" if on else "jb_card", 12)
		var h := K.row(c)
		var v := K.col(h, 4)
		K.text(v, o[1], 48, K.GOLD if on else K.WHITE, "k")
		K.text(v, o[2], 31, K.WHITE, "r", true)
		K.icon(h, o[5] if K.has_art(o[5]) else ("ch_hangyeol_idle" if o[0] == "founder" else "ch_seoa_work"), 200)
		var gr := K.grid(c, 3)
		for t in o[3]:
			K.tile(gr, t[0], t[1])
		K.text(c, o[4], 30, K.SOFT, "r", true)
	K.kv(root, "내 능력치에 맞는 업종", "", K.WHITE)
	K.text(root, _best(inds), 34, K.GREEN, "b", true)
	var c2 := K.card(root, "jb_card", 6)
	K.text(c2, "둘 다 할 수 있는 것", 34, K.WHITE, "b")
	K.text(c2, "주식, 코인, 선물, 부동산, 경매. 퇴근 후 자기계발. 다른 유저와 계약하고 주총에서 싸우기.", 30, K.SOFT, "r", true)
	var r := K.row(foot, 16)
	var back := K.btn(r, "이전", func():
		step = 1
		redraw(), "dark", true, 38, 130)
	back.size_flags_stretch_ratio = 0.5
	K.btn(r, "창업으로 시작" if path == "founder" else "취직으로 시작", func():
		if path == "founder":
			step = 3
			scroll.scroll_vertical = 0
			redraw()
		else:
			_done(), "gold", true, 42, 130)
	K.gap(foot, 24)


func _three(inds: Array) -> void:
	K.title(root, "내 회사 차리기", "3 / 3")
	var c := K.card_btn(root, _name, "jb_inset", 2)
	K.text(c, "회사 이름", 28, K.DIM)
	K.text(c, firm if firm != "" else "눌러서 정하기", 42, K.WHITE if firm != "" else K.GOLD, "b")
	K.section(root, "업종 %d개" % inds.size(), "숫자는 내 능력치와의 궁합")
	var gr := K.grid(root, 4, 10)
	var cur := {}
	for i in inds:
		if i["id"] == ind:
			cur = i
		var on: bool = i["id"] == ind
		var f := _fit(i)
		var b := K.card_btn(gr, func():
			ind = i["id"]
			redraw(), "jb_card_gold" if on else "jb_card", 0, Vector4(8, 12, 8, 14))
		var ic := K.icon(b, "ind_" + str(i["id"]), 84)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var l := K.cut(b, i["name"], 28, K.WHITE, "b", HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size = Vector2(0, 40)
		K.text(b, "%d%%" % f, 28, K.GREEN if f >= 80 else (K.GOLD if f >= 50 else K.DIM), "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	if not cur.is_empty():
		var x := K.card(root, "jb_card", 10)
		var h := K.row(x)
		K.text(h, cur["name"], 42, K.WHITE, "k")
		K.push(h)
		K.text(h, "수요 " + K.pct(cur["demand"], cur["ref"]), 32, K.tone(float(cur["demand"]) - float(cur["ref"])), "b")
		K.text(x, cur["note"], 31, K.SOFT, "r", true)
		var t := K.grid(x, 3)
		K.tile(t, "핵심 능력", "%s, %s" % [K.STATS[cur["s1"]], K.STATS[cur["s2"]]], K.WHITE, 32)
		K.tile(t, "버는 모양", cur["style"], K.WHITE, 32)
		K.tile(t, "차리는 돈", K.short(cur["setup"]), K.WHITE, 32)
		K.line(x)
		var rv := _power(cur) * float(cur["unit"]) * float(cur["demand"])
		K.kv(x, "혼자 시작하면 매출", "초당 약 %s" % K.won(rv), K.GOLD, 36)
		K.kv(x, "차리고 남는 돈", K.short(10000000 - int(cur["setup"])), K.WHITE)
		K.text(x, "같은 업종 유저 회사 %d곳" % int(cur["rivals"]), 28, K.DIM)
	var r := K.row(foot, 16)
	var back := K.btn(r, "이전", func():
		step = 2
		redraw(), "dark", true, 38, 130)
	back.size_flags_stretch_ratio = 0.5
	K.btn(r, "사업자 등록" if firm != "" else "회사 이름 정하기", func():
		if firm == "":
			_name()
		else:
			_done(), "gold", true, 42, 130)
	K.gap(foot, 24)


func _name() -> void:
	var a := await ask("회사 이름", [{"label": "한글, 영문, 숫자 2~12자", "value": firm, "max": 12}])
	if a.size() == 1:
		firm = a[0]
		redraw()


func _done() -> void:
	await act("setup", {"stats": stats, "passive": passive, "path": path, "firm": firm, "ind": ind})
