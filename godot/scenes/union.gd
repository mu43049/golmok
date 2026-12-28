extends "res://scenes/pw_page.gd"
## 노조: 동료를 설득해 과반을 모으고, 임금을 요구하고, 버틴다. 대표는 받아들이거나 깎거나 버틴다


func _init() -> void:
	view_name = "union"


func build(d: Dictionary) -> void:
	var role: Variant = d.get("role")
	head("노조", "ji_st_sales", "", "", "jobs" if role == "emp" else "company", "직장" if role == "emp" else "회사")
	if role == null:
		empty("다니는 회사가 있어야 해요", "입사하면 동료와 노조를 만들 수 있고, 회사를 세우면 우리 직원의 노조를 여기서 상대해요.")
		K.btn(root, "회사 고르기", go.bind("jobs"), "gold", true)
		_others(d)
		return
	var u: Variant = d.get("union")
	var dm: Variant = u.get("demand") if u is Dictionary else null
	_crowd(d, u)
	if dm is Dictionary:
		_fight(d, u, dm, role == "boss")
	if role == "emp":
		_member(d, u, dm)
	elif u == null:
		empty("아직 노조가 없어요", "직원 과반이 모이면 임금 인상을 요구해요. 능력보다 적게 받는 직원일수록 쉽게 가입해요.")
	elif dm == null:
		var c := K.card(root, "jb_card", 10)
		K.text(c, "지금은 조용해요" if yes(u, "formed") else "노조가 사람을 모으는 중이에요", 36, K.WHITE, "b")
		K.text(c, "요구가 오면 10분 안에 답해야 해요. 답하지 않으면 바로 파업이에요.", 30, K.SOFT, "r", true)
	if u is Dictionary and u.get("last") is Dictionary and dm == null:
		var l: Dictionary = u["last"]
		var c := K.card(root, "jb_inset", 4, Vector4(26, 16, 26, 20))
		K.text(c, "지난번: %d%% 요구, %s" % [int(l["pct"]), "%d%% 올랐어요" % int(l["got"]) if n(l, "got") > 0 else "빈손"], 31, K.GOLD, "b")
		K.text(c, str(l["note"]), 29, K.DIM, "r", true)
	_others(d)


func _crowd(d: Dictionary, u: Variant) -> void:
	var m := int(d["mem"])
	var t := maxi(1, int(d["tot"]))
	var on: bool = u is Dictionary and yes(u, "formed")
	var c := K.card(root, "jb_card_gold" if on else "jb_card", 12)
	var r := K.row(c)
	K.cut(r, "%s 노조" % d["company"], 42, K.WHITE, "k")
	K.badge(r, "결성" if on else "모으는 중", 30, Color("1a1400"), "jb_badge" if on else "jb_badge_dark")
	bar(c, [[float(m) / t, K.ORANGE]], 46, 0.5)
	var r2 := K.row(c)
	K.text(r2, "조합원 %d / %d명" % [m, t], 34, K.ORANGE, "b")
	K.push(r2)
	var need := t / 2 + 1 - m
	K.text(r2, "과반까지 %d명" % need if need > 0 else "과반을 넘었어요", 31, K.SOFT if need > 0 else K.GREEN, "b")
	var crew: Array = d.get("crew", [])
	var gr := K.grid(c, 5, 8)
	if crew.is_empty():  # NPC 상장사: 동료 얼굴을 가입한 수만큼 밝게
		for i in t:
			var p := K.portrait(gr, FACES[(i * 5) % FACES.size()], 92)
			p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p.modulate = Color.WHITE if i < m else Color(0.3, 0.32, 0.4)
	for e in crew.slice(0, 20):
		var x := K.card(gr, "jb_inset", 0, Vector4(4, 8, 4, 8))
		var p := K.portrait(x, face_of(str(e["name"])) if yes(e, "user") else K.face(e["stats"]), 96)
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		p.modulate = Color.WHITE if yes(e, "in") else Color(0.36, 0.38, 0.46)
		K.cut(x, e["name"], 27, K.ORANGE if yes(e, "in") else K.DIM, "b", HORIZONTAL_ALIGNMENT_CENTER)
	if u is Dictionary:
		K.kv(c, "위원장", str(u["leader"]) if u.get("leader") != null else "빈자리", K.WHITE, 30)
		K.kv(c, "파업 기금", K.short(u["fund"]), K.GOLD, 30)


func _fight(d: Dictionary, u: Dictionary, x: Dictionary, boss: bool) -> void:
	var strike: bool = x["state"] == "strike"
	var c := K.card(root, "jb_card_red" if strike else "jb_card_blue", 12)
	var r := K.row(c)
	var v := K.col(r, 0)
	K.text(v, "파업 중" if strike else ("요구: 임금 +%d%%" % int(x["pct"])), 46, K.WHITE, "k")
	K.text(v, "임금 +%d%%를 걸고 버티는 중" % int(x["pct"]) if strike else ("회사가 답할 차례예요" if x["turn"] == "boss" else "회사 제안: +%d%%" % int(n(x, "offer"))), 32, K.GOLD, "b")
	K.timer(r, int(x["left"]), 62)
	if strike:
		K.gauge(c, 1.0 - float(x["left"]) / 600.0, "jb_bar_red", 30)
		var gr := K.grid(c, 3, 10)
		K.tile(gr, "버티는 사람", "%d / %d명" % [int(x["now"]), int(x["crew"])], K.ORANGE)
		K.tile(gr, "회사 매출", "x%.2f" % n(x, "mul") if x.get("mul") != null else "주가 하락 중", K.BLUE, 32)
		K.tile(gr, "쓴 기금", K.short(x["paid"]), K.WHITE, 30)
		K.text(c, "10분을 버티면 요구의 절반이 정해져요. 절반 아래로 줄면 무너져요.%s" % (" 대체 인력이 들어와 동료들이 두 배로 빨리 흔들려요." if yes(x, "scab") else ""), 30, K.SOFT, "r", true)
		if x.get("offer") != null and x["turn"] == "union":
			K.text(c, "회사 제안: +%d%%" % int(x["offer"]), 36, K.GREEN, "b")
	var id := int(u["id"])
	if boss:
		var b := K.row(c)
		K.btn(b, "+%d%% 받아들이기" % int(x["pct"] if strike or x["turn"] == "boss" else x["offer"]), func(): act("union", {"act": "boss_accept", "id": id}), "gold", true, 33)
		K.btn(b, "깎아 부르기", func():
			var a := await ask("인상률 제안", [{"label": "올려 줄 비율 (%d%% 아래)" % int(x["pct"]), "value": str(maxi(1, int(x["pct"]) / 2)), "type": "num"}], "제안하기", "노조가 받으면 바로 타결돼요.")
			if a.size() == 1:
				await act("union", {"act": "boss_offer", "id": id, "pct": num(a[0])}), "blue", true, 33)
		if strike and not yes(x, "scab"):
			K.btn(c, "대체 인력 투입 (%s)" % K.short(d["scab_cost"]), func():
				if await confirm("대체 인력을 들일까요?", "줄어든 매출이 반쯤 돌아오고 노조가 빨리 흔들려요. 대신 급여를 1.5배로 주고 평판이 떨어져요.", "투입"):
					await act("union", {"act": "boss_scab", "id": id}), "red", true, 34)
		elif not strike and x["turn"] == "boss":
			K.btn(c, "거절하기 (바로 파업)", func():
				if await confirm("요구를 거절할까요?", "곧바로 10분 파업이 시작되고 빠진 사람만큼 매출의 70%가 사라져요.", "거절"):
					await act("union", {"act": "boss_reject", "id": id}), "red", true, 34)
	elif yes(d, "joined"):
		var b := K.row(c)
		if x["turn"] == "union" and x.get("offer") != null:
			K.btn(b, "+%d%% 받기" % int(x["offer"]), func(): act("union", {"act": "accept"}), "gold", true)
		if not strike and x["turn"] == "union":
			K.btn(b, "파업 시작", func():
				if await confirm("파업할까요?", "10분 동안 월급이 끊기고 기금이 절반을 대신 줘요. 버티면 요구의 절반 넘게 얻어요.", "파업"):
					await act("union", {"act": "strike"}), "red", true)
		if yes(u, "lead"):
			K.btn(b, "접기", func():
				if await confirm("요구를 접을까요?", "아무것도 얻지 못하고 20분 뒤에 다시 요구할 수 있어요.", "접기"):
					await act("union", {"act": "end"}), "dark", true)


func _member(d: Dictionary, u: Variant, dm: Variant) -> void:
	if not yes(d, "joined"):
		K.btn(root, "노조 들어가기" if u is Dictionary else "노조 만들기", func(): act("union", {"act": "join"}), "gold", true, 40)
		K.text(root, "과반이 모이면 임금을 올려 달라고 요구할 수 있어요. 혼자여도 NPC 동료를 설득하면 돼요.", 30, K.SOFT, "r", true)
		return
	var c := K.card(root, "jb_card", 12)
	var tw := int(u["talk_wait"])
	var ch := minf(0.9, 0.35 + float(d["talk"]) * 0.04 + (0.1 if yes(u, "formed") else 0.0))
	K.kv(c, "동료 설득 성공률 (말빨 %.1f)" % float(d["talk"]), "약 %d%%" % int(ch * 100), K.GREEN)
	if tw > 0:
		K.timer(c, tw, 34, K.ORANGE, "%s 뒤에 또 설득할 수 있어요")
	else:
		K.btn(c, "동료 설득하기", func(): act("union", {"act": "talk"}), "gold", true)
	var r := K.row(c)
	K.btn(r, "기금 내기", func():
		var a := await ask("파업 기금", [{"label": "낼 돈(원)", "value": "300000", "type": "num"}], "내기", "파업하면 급여의 절반을 기금에서 줘요. 기금이 있으면 동료들이 훨씬 오래 버텨요. 지금까지 낸 돈 %s." % K.short(u["paid"]))
		if a.size() == 1:
			await act("union", {"act": "fund", "amount": num(a[0])}), "blue", true, 33, 100)
	K.btn(r, "탈퇴", func():
		if await confirm("노조에서 나갈까요?", "낸 기금은 남아요.", "탈퇴"):
			await act("union", {"act": "leave"}), "dark", true, 33, 100)
	if dm != null:
		return
	var c2 := K.card(root, "jb_card_gold", 12)
	K.text(c2, "임금 인상 요구", 38, K.WHITE, "b")
	K.kv(c2, "지금 내 월급", K.short(d["wage"]))
	if not yes(u, "formed"):
		K.text(c2, "과반을 모으면 요구할 수 있어요.", 31, K.ORANGE, "b")
	elif int(u["wait"]) > 0:
		K.timer(c2, int(u["wait"]), 34, K.ORANGE, "다음 요구까지 %s")
	else:
		var b := K.row(c2)
		for p in [5, 10, 15, 20] if int(d["max"]) <= 20 else [10, 20, 30, 50]:
			K.btn(b, "+%d%%" % p, func():
				if await confirm("임금 %d%% 인상을 요구할까요?" % p, "월 %s이 %s이 돼요. 많이 부를수록 거절하기 쉬워요." % [K.short(d["wage"]), K.short(float(d["wage"]) * (100 + p) / 100.0)], "요구하기"):
					await act("union", {"act": "demand", "pct": p}), "red" if p >= 20 else "gold", true, 38)


func _others(d: Dictionary) -> void:
	var ls: Array = d.get("live", [])
	if ls.is_empty():
		return
	K.section(root, "다른 회사 소식", "파업하면 주가가 내려요")
	for x in ls:
		var r := K.row(K.card_btn(root, go.bind("stock:" + str(x["cid"]) if x.get("cid") != null else "union")))
		K.icon(r, "ji_alert", 64)
		K.cut(r, "%s %s +%d%%" % [x["name"], "파업" if x["state"] == "strike" else "임금 요구", int(x["pct"])], 34, K.WHITE, "b")
		K.timer(r, int(x["left"]), 34)
