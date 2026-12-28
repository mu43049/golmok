extends "res://scenes/pw_page.gd"
## 합병·인수: 비상장 회사를 통째로 산다. 값을 흥정하고, 도장을 찍으면 직원·설비·금고가 합쳐진다

var arg := "":
	set(v):
		arg = v
		view_arg = v


func _init() -> void:
	view_name = "merge"


func build(d: Dictionary) -> void:
	if arg != "":
		if d.get("deal") is Dictionary:
			_deal(d)
		else:
			head("합병·인수", "ji_st_sales", "", "", "merge", "합병")
			empty("끝난 협상이에요")
		return
	var m: Variant = d.get("me")
	head("합병·인수", "ji_st_sales", "회사를 통째로 사면 직원과 설비, 금고가 한꺼번에 들어와요. 판 돈은 주주들이 지분대로 나눠 가져요.")
	if m is Dictionary:
		var c := K.card(root, "jb_card_blue", 12)
		var r := K.row(c)
		K.icon(r, "ind_" + str(m["ind"]), 92)
		var v := K.col(r, 0)
		K.cut(v, m["name"], 42, K.WHITE, "k")
		K.text(v, "%s · 직원 %d / %d명" % [m["ind_name"], int(m["staff"]), int(m["cap"])], 28, K.SOFT)
		var gr := K.grid(c, 3, 10)
		K.tile(gr, "금고", K.short(m["vault"]), K.GOLD, 32)
		K.tile(gr, "우리 회사 값", K.short(m["value"]), K.WHITE, 32)
		K.tile(gr, "설비", "%d단계" % int(m["equip"]))
	var deals: Array = d.get("deals", [])
	if not deals.is_empty():
		K.section(root, "진행 중인 협상", "%d건" % deals.size(), K.GOLD)
	for x in deals:
		var c := K.card_btn(root, go.bind("merge:%d" % int(x["id"])), "jb_card_gold" if yes(x, "mine") else "jb_card", 4)
		var r := K.row(c)
		K.icon(r, "ji_contract", 76)
		var v := K.col(r, 0)
		K.cut(v, "%s → %s" % [x["t"], x["b"]], 36, K.WHITE, "b")
		K.text(v, ("우리 회사를 사겠대요 · " if yes(x, "sell") else "우리가 사는 중 · ") + K.short(x["price"]), 29, K.SOFT)
		if yes(x, "mine"):
			K.text(r, "답하기", 36, K.GOLD, "b")
		else:
			K.timer(r, int(x["left"]), 32, K.DIM)
	var ts: Array = d.get("targets", [])
	K.section(root, "살 수 있는 유저 회사", "비상장만")
	if ts.is_empty():
		K.text(root, "지금은 비상장 유저 회사가 없어요. 아래 매물을 보세요.", 31, K.DIM, "r", true)
	for t in ts:
		var c := K.card(root, "jb_card", 12)
		var r := person(c, t["name"], "대표 %s · %s" % [t["owner"], "접속 중" if yes(t, "online") else "자리 비움"], false, K.GREEN if yes(t, "online") else K.DIM)
		K.icon(r, "ind_" + str(t["ind"]), 80)
		var gr := K.grid(c, 4, 10)
		K.tile(gr, "회사 값", K.short(t["value"]), K.GOLD, 29)
		K.tile(gr, "초당 이익", K.won(t["net"]), K.tone(float(t["net"])), 29)
		K.tile(gr, "직원", "%d명" % int(t["staff"]))
		K.tile(gr, "설비", "%d단계" % int(t["equip"]), K.WHITE, 30)
		if m is Dictionary:
			K.btn(c, "인수 제안", _propose.bind(t, "", str(m["name"]), float(m["vault"])), "red", true)
		for co in d.get("npc_cos", []):
			K.btn(c, "%s 이름으로 제안 (내 현금)" % co["name"], _propose.bind(t, str(co["cid"]), str(co["name"]), float(d["free"])), "blue", true, 32, 100)
	K.section(root, "매물로 나온 작은 회사", "먼저 사는 사람이 임자", K.ORANGE)
	var ss: Array = d.get("smalls", [])
	if ss.is_empty():
		K.text(root, "지금은 매물이 없어요. 몇 분 안에 새 매물이 나와요.", 31, K.DIM, "r", true)
	for s in ss:
		_small(s, m)


func _propose(t: Dictionary, cid: String, by: String, have: float) -> void:
	var a := await ask("%s 인수 제안" % t["name"], [{"label": "부를 값(원), 지금 회사 값 %s" % K.short(t["value"]), "value": str(int(t["value"])), "type": "num"}, {"label": "대표를 임원으로 쓸 월급 (0이면 제안 안 함)", "value": "2000000", "type": "num"}, {"label": "한마디", "value": "", "max": 60}], "제안하기", "%s에서 쓸 수 있는 돈은 %s이에요. 상대가 수락하면 바로 합쳐져요." % [by, K.short(have)])
	if a.size() != 3:
		return
	var p := {"act": "propose", "firm": int(t["id"]), "price": num(a[0]), "wage": num(a[1]), "msg": a[2]}
	if cid != "":
		p["cid"] = cid
	var x := await act("merge", p)
	if yes(x, "ok"):
		go("merge:%d" % int(x["id"]))


func _small(s: Dictionary, m: Variant) -> void:
	var c := K.card(root, "jb_card", 12)
	var r := K.row(c)
	K.icon(r, "ind_" + str(s["ind"]), 92)
	var v := K.col(r, 0)
	K.cut(v, s["name"], 40, K.WHITE, "k")
	K.text(v, "%s · 설비 %d단계 · 금고 %s" % [s["ind_name"], int(s["equip"]), K.short(s["vault"])], 28, K.DIM)
	K.timer(r, int(s["left"]), 38, K.ORANGE)
	var gr := K.grid(c, 2, 10)
	for e in s.get("staff", []):
		var x := K.row(K.card(gr, "jb_inset", 0, Vector4(12, 8, 12, 10)), 8)
		K.portrait(x, K.face(e["stats"]), 84)
		var y := K.col(x, 0)
		K.cut(y, "%s %.1f" % [e["name"], float(e["power"])], 30, K.WHITE, "b")
		K.cut(y, "%s · 월 %s" % [e["trait"], K.short(e["wage"])], 26, K.DIM)
	K.text(c, "이름 옆 숫자는 우리 업종에서의 능력이에요.", 26, K.DIM)
	var q := person(c, "사장님", str(s["say"]), false, K.SOFT, 84)
	K.text(q, K.short(s["ask"]), 42, K.GOLD, "k")
	if not (m is Dictionary):
		return
	var left := 4 - int(s["tries"])
	var b := K.row(c)
	K.btn(b, "%s에 사기" % K.short(s["ask"]), func():
		if await confirm("%s을(를) 살까요?" % s["name"], "우리 금고에서 %s이 나가요. 자리가 모자라면 못 오는 직원이 생겨요." % K.short(s["ask"]), "사기"):
			await act("merge", {"act": "small", "id": int(s["id"]), "price": int(s["ask"])}), "gold", true, 33)
	var h := K.btn(b, "깎아 보기 (%d번)" % maxi(0, left), func():
		var a := await ask("%s 흥정" % s["name"], [{"label": "부를 값(원)", "value": str(int(float(s["ask"]) * 0.8 / 10000.0) * 10000), "type": "num"}], "부르기", "받아 주면 바로 사요. 우리 금고 %s." % K.short(m["vault"]))
		if a.size() == 1:
			await act("merge", {"act": "small", "id": int(s["id"]), "price": num(a[0])}), "blue", true, 33)
	h.disabled = left <= 0


func _side(parent: Node, t: Dictionary, tag: String, col: Color) -> void:
	var c := K.card(parent, "jb_inset", 4, Vector4(16, 16, 16, 18))
	K.icon(c, "ind_" + str(t["ind"]), 110).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	K.cut(c, t["name"], 36, K.WHITE, "k", HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, tag, 27, col, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, str(t["ind_name"]), 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(c, "NPC 상장사" if yes(t, "npc") else "직원 %d명 · 설비 %d단계" % [int(t["staff"]), int(t["equip"])], 27, K.SOFT, "r", false, HORIZONTAL_ALIGNMENT_CENTER)


func _deal(d: Dictionary) -> void:
	var x: Dictionary = d["deal"]
	var t: Dictionary = d["t"]
	var sell := str(x["side"]) == "sell"
	var id := int(x["id"])
	head("인수 협상", "ji_contract", "", "", "merge", "합병")
	var r := K.row(root)
	_side(r, d["b"], "사는 쪽", K.RED)
	K.text(r, "+", 70, K.GOLD, "k")
	_side(r, t, "팔리는 쪽", K.BLUE)
	var c := K.card(root, "jb_card_gold", 12)
	var h := K.row(c)
	var v := K.col(h, 0)
	K.text(v, "지금 나온 값 (%d번째)" % int(x["round"]), 28, K.DIM)
	K.text(v, K.short(x["price"]), 62, K.GOLD, "k")
	if x["state"] == "open":
		K.timer(h, int(x["left"]), 34, K.ORANGE)
	var ratio := float(x["price"]) / maxf(1.0, float(t["value"]))
	K.gauge(c, ratio / 2.0, "jb_bar_green" if ratio >= 1.0 else "jb_bar_red", 28)
	K.kv(c, "계산한 회사 값", "%s (%.0f%%)" % [K.short(t["value"]), ratio * 100.0], K.WHITE, 31)
	K.kv(c, "합쳐지는 금고와 보증금", K.short(t["vault"]), K.WHITE, 31)
	if sell:
		K.kv(c, "내 몫 (지분 %.1f%%)" % n(x, "my_pct"), K.short(float(x["price"]) * n(x, "my_pct") / 100.0), K.GREEN, 31)
	else:
		K.kv(c, "낼 수 있는 돈", K.short(n(x, "have")), K.WHITE, 31)
	K.kv(c, "대표에게 줄 월급", K.short(x["wage"]) if float(x["wage"]) > 0 else "제안 없음", K.WHITE, 31)
	var ch := K.card(root, "jb_card", 10)
	for m in x.get("msgs", []):
		var mr := K.row(ch, 12)
		K.text(mr, m["who"], 30, K.GOLD, "b").size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		K.text(mr, m["body"], 31, K.WHITE, "r", true)
	if x["state"] != "open":
		K.text(root, {"done": "도장을 찍었어요. 두 회사가 하나가 됐어요.", "no": "협상이 깨졌어요."}.get(x["state"], "끝난 협상이에요."), 36, K.GREEN if x["state"] == "done" else K.DIM, "b", true)
		return
	if not yes(x, "mine"):
		K.text(root, "%s의 답을 기다리고 있어요." % (x["boss"] if sell else t["owner"]), 33, K.ORANGE, "b", true)
	else:
		if sell:
			if float(x["wage"]) > 0:
				K.btn(root, "팔고 임원으로 남기 (월 %s)" % K.short(x["wage"]), _accept.bind(id, t, true), "gold", true)
			K.btn(root, "돈만 받고 떠나기", _accept.bind(id, t, false), "blue", true)
		else:
			K.btn(root, "이 값에 사기", _accept.bind(id, t, false), "gold", true)
		K.btn(root, "다른 값 부르기", func():
			var a := await ask("값 흥정", [{"label": "부를 값(원)", "value": str(int(x["price"])), "type": "num"}, {"label": "대표 월급(원)", "value": str(int(x["wage"])), "type": "num"}, {"label": "한마디", "value": "", "max": 60}], "부르기")
			if a.size() == 3:
				await act("merge", {"act": "counter", "id": id, "price": num(a[0]), "wage": num(a[1]), "msg": a[2]}), "red", true)
	var b := K.row(root)
	K.btn(b, "말 걸기", func():
		var a := await ask("말 걸기", [{"label": "할 말", "value": "", "max": 60}], "보내기")
		if a.size() == 1:
			await act("merge", {"act": "say", "id": id, "msg": a[0]}), "dark", true, 33, 100)
	K.btn(b, "협상 끝내기", func():
		if await confirm("협상을 끝낼까요?", "5분 뒤에 다시 제안할 수 있어요.", "끝내기"):
			await act("merge", {"act": "reject", "id": id}), "dark", true, 33, 100)


func _accept(id: int, t: Dictionary, stay: bool) -> void:
	if await confirm("도장을 찍을까요?", "%s의 직원, 설비, 금고가 모두 넘어가고 되돌릴 수 없어요." % t["name"], "도장 찍기"):
		await act("merge", {"act": "accept", "id": id, "stay": stay})
