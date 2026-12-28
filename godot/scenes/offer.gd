extends "res://ui/page.gd"
## 연봉 협상: 상대 안과 내 수정안을 나란히 두고 − + 로 고친다. 상대가 유저면 실시간으로 오간다

const MONTH := 14400.0
const TITLES := ["사원", "대리", "과장", "팀장", "임원"]
const RED_INK := Color("c0392b")
const ROWS := [["wage", "월 기본급"], ["bonus", "성과급"], ["stock", "주식 보상"], ["title", "직급"], ["months", "계약 기간"], ["fee", "중도 퇴사 위약금"]]
const LIM := {"wage": [500000, 1000000000, 100000], "bonus": [0, 80, 5], "stock": [0, 200, 5], "title": [1, 5, 1], "months": [1, 24, 1], "fee": [0, 100000000, 100000]}

var arg := "":
	set(v):
		arg = v
		view_arg = v
var mine := {}
var seen := ""


func _init() -> void:
	view_name = "offer"


func _show(k: String, v: float) -> String:
	match k:
		"bonus": return "%d%%" % int(v)
		"stock": return "월 %d주" % int(v) if v > 0 else "없음"
		"title": return TITLES[clampi(int(v), 1, 5) - 1]
		"months": return "%d달" % int(v)
		"fee": return K.short(v) if v > 0 else "없음"
	return K.short(v)


## 상장사(NPC)와는 기본급, 성과급, 직급만 협상된다
func _rows(d: Dictionary) -> Array:
	return ROWS.filter(func(r): return not d["npc"] or r[0] in ["wage", "bonus", "title"])


func _diff(d: Dictionary, their: Dictionary) -> int:
	return _rows(d).filter(func(r): return int(mine[r[0]]) != int(their[r[0]])).size()


func build(d: Dictionary) -> void:
	var boss: bool = d.get("side") == "boss"
	var top := K.row(root)
	K.btn(top, "← 회사" if boss else "← 회사 고르기", go.bind("company" if boss else "jobs"), "dark", false, 31, 92)
	K.push(top)
	if d.get("gone", false):
		K.title(root, "없는 협상이에요")
		K.text(root, "이미 사라졌거나 내 협상이 아니에요.", 32, K.DIM)
		return
	var open: bool = d["status"] == "open"
	if open:
		var on: bool = d.get("online", false) == true
		K.text(top, "인사팀이 바로 답해요" if d["npc"] else ("둘 다 접속 중" if on else "상대는 자리를 비웠어요"), 30, K.GREEN if on else K.DIM, "b")
	K.title(root, "연봉 협상", "%d번째 안" % int(d["round"]), K.ORANGE, "ji_contract")
	var sub := K.row(root)
	K.portrait(sub, ("ch_npc_scout" if d["npc"] else "ch_boss_m_sit") if not boss else "ch_worker_sit", 110)
	K.cut(sub, "%s (%s) · 지원자 %s" % [d["company"], d["boss_name"] if d["npc"] else "대표 " + str(d["boss_name"]), d["emp_name"]], 30, K.DIM)
	if not open:
		_ended(d, boss)
		return
	K.timer(sub, int(d["left"]), 28, K.DIM, "%s 남음")
	var their: Dictionary = d["emp"] if boss else d["boss"]
	var key := "%d/%s" % [int(d["round"]), d["turn"]]
	if seen != key:
		seen = key
		mine = (d["boss"] if boss else d["emp"]).duplicate()
	var my_turn: bool = d["turn"] == d["side"]
	for o in d.get("others", []):
		var c := K.card_btn(root, go.bind("offer:%d" % int(o["id"])), "jb_card_gold", 0, Vector4(28, 14, 28, 18))
		var r := K.row(c)
		K.text(r, "경쟁 제안", 29, K.GOLD, "b")
		K.cut(r, "%s · 월 %s%s" % [o["name"], K.short(o["wage"]), " + 주식" if int(o["stock"]) > 0 else ""], 31)
		K.timer(r, int(o["left"]), 28, K.ORANGE, "%s 남음")
	_paper(d, their, my_turn)
	_income(d, boss)
	_talk(d, boss)
	_buttons(d, their, my_turn)


func _paper(d: Dictionary, their: Dictionary, my_turn: bool) -> void:
	var c := K.card(root, "jb_paper", 6, Vector4(34, 26, 26, 30))
	var n := _diff(d, their)
	var h := K.row(c, 10)
	_cell(h, "항목", 28, Color("7a7264"), "r", 270, HORIZONTAL_ALIGNMENT_LEFT)
	_cell(h, "상대 안", 28, Color("7a7264"), "r", 230, HORIZONTAL_ALIGNMENT_LEFT)
	var m := K.text(h, "내 수정안", 28, Color("7a7264"), "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.line(c)
	for row in _rows(d):
		var k: String = row[0]
		var v := float(mine[k])
		var same := int(v) == int(their[k])
		var r := K.row(c, 10)
		r.custom_minimum_size = Vector2(0, 96)
		_cell(r, row[1], 31, K.INK, "b", 270, HORIZONTAL_ALIGNMENT_LEFT)
		_cell(r, _show(k, their[k]), 32, Color("6b6456"), "r", 230, HORIZONTAL_ALIGNMENT_LEFT)
		var hi: float = 2.0 if k == "title" and d["npc"] else float(LIM[k][1])
		if my_turn:
			_step(r, "-", k, maxf(LIM[k][0], v - _by(k, v, -1)), v <= LIM[k][0])
		var l := K.text(r, _show(k, v), 33, K.INK if same else RED_INK, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if my_turn:
			_step(r, "+", k, minf(hi, v + _by(k, v, 1)), v >= hi)
	K.line(c)
	var f := K.row(c)
	K.text(f, "다른 항목 %d개는 빨간 글씨예요" % n if n > 0 else ("모든 항목이 맞았어요" if my_turn else "내가 낸 조건 그대로예요"), 28, RED_INK if n > 0 else Color("2c7a4b"), "b")
	if d["npc"]:
		K.text(c, "상장사는 정규직이라 주식, 계약 기간, 위약금이 없어요.", 27, Color("7a7264"), "r", true)
	if my_turn:
		var r := K.row(c, 12)
		K.btn(r, "월급 직접 적기", _type_wage, "dark", true, 31, 92)
		var b := K.btn(r, "상대 안에 맞추기", func():
			mine = their.duplicate()
			redraw(), "dark", true, 31, 92)
		b.disabled = n == 0


## 큰돈은 큰 걸음으로
func _by(k: String, v: float, dir: int) -> float:
	if k != "wage" and k != "fee":
		return LIM[k][2]
	var s := 100000.0
	while v + (dir if dir < 0 else 0) >= s * 100.0:
		s *= 10.0
	return s


func _cell(p: Node, s: String, size_: int, col: Color, kind: String, w: float, al: int) -> void:
	var l := K.text(p, s, size_, col, kind, false, al)
	l.custom_minimum_size = Vector2(w, 0)


func _step(p: Node, s: String, k: String, to: float, off: bool) -> void:
	var b := K.btn(p, s, func():
		mine[k] = to
		redraw(), "dark", false, 40, 92)
	b.custom_minimum_size.x = 92
	b.disabled = off


func _type_wage() -> void:
	var a := await ask("월 기본급", [{"label": "금액(원), 50만원부터", "value": str(int(mine["wage"])), "type": "num", "max": 10}])
	if a.size() == 1 and a[0].is_valid_int():
		mine["wage"] = clampf(roundf(float(a[0]) / 10000.0) * 10000.0, 500000, 1000000000)
		redraw()


func _income(d: Dictionary, boss: bool) -> void:
	var make := float(d["power"]) * float(d["unit"]) * MONTH
	var mid := 0.6 + float(d["fit"]) * 0.006
	var lo := maxf(0.35, mid * 0.67)
	var hi := minf(2.3, mid * 1.33)
	var bn := float(mine["bonus"]) / 100.0
	var pay := "%s ~ %s" % [K.short(float(mine["wage"]) + bn * make * lo), K.short(float(mine["wage"]) + bn * make * hi)]
	var gr := K.grid(root, 2)
	var a := K.card(gr, "jb_card", 2, Vector4(26, 16, 20, 20))
	K.text(a, "이대로면 한 달에 줄 돈" if boss else "이대로면 내 예상 월수입", 27, K.DIM)
	K.cut(a, pay, 31, K.WHITE, "b")
	var b := K.card(gr, "jb_card", 2, Vector4(26, 16, 20, 20))
	if boss:
		K.text(b, "한 달에 벌어 줄 돈 (궁합 %d%%)" % int(d["fit"]), 27, K.DIM)
		K.cut(b, "%s ~ %s" % [K.short(make * lo), K.short(make * hi)], 31, K.GREEN, "b")
	else:
		K.text(b, "회사 궁합", 27, K.DIM)
		K.text(b, "%d%%" % int(d["fit"]), 31, K.GREEN if int(d["fit"]) >= 80 else K.GOLD, "b")


func _talk(d: Dictionary, boss: bool) -> void:
	var me := str(d["boss_name"] if boss else d["emp_name"])
	for m in d.get("msgs", []):
		var own := str(m["who"]) == me
		var r := K.row(root, 0)
		if own:
			K.push(r)
		var c := K.card(r, "jb_card_blue" if own else "jb_inset", 0, Vector4(26, 12, 26, 16))
		(c.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(c.get_parent() as Control).size_flags_stretch_ratio = 4.0
		if not own:
			K.text(c, m["who"], 27, K.GOLD, "b")
		K.text(c, m["body"], 32, K.WHITE, "r", true)
		if not own:
			K.push(r)
	K.btn(root, "말하기", func():
		var a := await ask("할 말", [{"label": "60자까지", "value": "", "max": 60}], "보내기")
		if a.size() == 1 and a[0].strip_edges() != "":
			await act("offer_act", {"id": int(d["id"]), "act": "say", "msg": a[0]}), "dark", true, 34, 96)


func _buttons(d: Dictionary, their: Dictionary, my_turn: bool) -> void:
	K.gap(foot, 10)
	var id := int(d["id"])
	var n := _diff(d, their)
	if not my_turn:
		K.text(foot, "상대 답을 기다리는 중이에요. 내 안은 월 %s이에요." % K.short(mine["wage"]), 32, K.ORANGE, "b", true, HORIZONTAL_ALIGNMENT_CENTER)
	var r := K.row(foot, 14)
	K.btn(r, "거절", func():
		if await confirm("협상 거절", "이 협상을 끝내요. 다시 하려면 처음부터 해야 해요.", "거절하기"):
			await act("offer_act", {"id": id, "act": "reject"}), "dark", true, 36, 126).size_flags_stretch_ratio = 0.6
	if my_turn:
		var s := K.btn(r, "수정안 보내기", func(): act("offer_act", {"id": id, "act": "counter", "terms": mine}), "gold", true, 36, 126)
		s.disabled = n == 0
		var a := K.btn(r, "서명" if n == 0 else "서명 (%d개 남음)" % n, _sign.bind(d, their), "red", true, 36, 126)
		a.disabled = n > 0
	K.gap(foot, 24)


func _sign(d: Dictionary, their: Dictionary) -> void:
	var s := "월 %s, 성과급 %d%%" % [K.short(their["wage"]), int(their["bonus"])]
	if not d["npc"]:
		s += ", 주식 %s, %s, %d달 계약, 위약금 %s" % [_show("stock", their["stock"]), _show("title", their["title"]), int(their["months"]), _show("fee", their["fee"])]
	if d["side"] == "emp":
		s += ". 다니던 회사가 있으면 그만두고 옮겨요. 남은 계약의 위약금이 나갈 수 있어요."
	if await confirm("계약서에 서명", s, "서명"):
		if (await act("offer_act", {"id": int(d["id"]), "act": "accept"})).get("ok", false):
			go("company" if d["side"] == "boss" else "home")


func _ended(d: Dictionary, boss: bool) -> void:
	var done: bool = d["status"] == "done"
	var s := K.scene(root, "office_5" if done else "seat_1", "", 420)
	var m := K.icon(s, "fx_stamp_sign" if done else "ch_worker_tired", 340)
	m.set_anchors_preset(Control.PRESET_CENTER)
	m.offset_left = -170
	m.offset_right = 170
	m.offset_top = -170
	m.offset_bottom = 170
	var c := K.card(root, "jb_card_green" if done else "jb_card", 12)
	K.text(c, {"done": "계약했어요", "no": "협상이 깨졌어요"}.get(d["status"], "끝난 협상이에요"), 44, K.GREEN if done else K.WHITE, "k")
	K.text(c, "마지막 조건: 월 %s, 성과급 %d%%" % [K.short(d["boss"]["wage"]), int(d["boss"]["bonus"])], 31, K.SOFT, "r", true)
	K.btn(c, "내 회사로" if boss else ("홈으로" if done else "다른 회사 보기"), go.bind("company" if boss else ("home" if done else "jobs")), "gold", true)
