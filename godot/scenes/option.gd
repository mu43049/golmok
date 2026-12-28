extends "res://scenes/pw_page.gd"
## 스톡옵션과 공약: 직원에게 회사의 미래를 나눠 주고, 주총에서 건 약속을 지킨다

const OATH := [["div", "배당", "금고의 몇 % (5~50)", "10", "ji_cash"], ["wage", "임금 인상", "몇 % (3~50)", "5", "ji_staff"], ["burn", "자사주 소각", "전체의 몇 % (1~5)", "2", "ind_finance"], ["equip", "설비", "몇 단계 (1~5)", "2", "ji_equip"], ["hold", "안 팔기", "", "1", "ji_lock"], ["gift", "사재 나누기", "얼마(원)", "1000000", "ji_star"]]


func _init() -> void:
	view_name = "option"


func build(d: Dictionary) -> void:
	head("스톡옵션·공약", "ji_contract", "")
	for v in d.get("votes", []):
		_vote(v)
	var os: Array = d.get("oaths", [])
	if not os.is_empty():
		K.section(root, "지켜야 할 약속", "안 지키면 신문에 나요", K.ORANGE)
		for o in os:
			_oath(o, d)
	var mine: Array = d.get("mine", [])
	K.section(root, "내 스톡옵션", "%d건" % mine.size())
	if mine.is_empty():
		K.text(root, "아직 없어요. 다니는 회사의 대표가 주면 석 달 뒤 정해진 값에 주식을 살 수 있어요.", 31, K.DIM, "r", true)
	for o in mine:
		_mine(o, float(d["free"]))
	var f: Variant = d.get("firm")
	if f is Dictionary:
		_grant(f, d)


func _vote(v: Dictionary) -> void:
	var c := K.card(root, "jb_card_red", 12)
	var r := K.row(c)
	K.icon(r, "ji_vote", 96)
	var x := K.col(r, 0)
	K.text(x, "%s로 표결 중" % v["side"], 28, K.ORANGE, "b")
	K.cut(x, v["name"], 42, K.WHITE, "k")
	K.timer(r, int(v["left"]), 54)
	K.text(c, "약속을 걸면 주주들에게 알림이 가요. 이기면 한 달(4시간) 안에 지켜야 하고, 어기면 신용 -60, 평판 -0.15예요.", 30, K.SOFT, "r", true)
	for s in v["oaths"]:
		K.text(c, "· " + str(s), 32, K.GOLD, "b", true)
	var gr := K.grid(c, 3, 10)
	for o in OATH:
		if not yes(v, "user") and not (o[0] in ["hold", "gift"]):
			continue
		var b := K.card_btn(gr, _make.bind(o, str(v["cid"])), "jb_inset", 2, Vector4(8, 14, 8, 16))
		K.icon(b, o[4], 76).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.text(b, o[1], 31, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.btn(c, "표결 보기", go.bind("meeting:" + str(v["cid"])), "dark", true, 33, 100)


func _make(o: Array, cid: String) -> void:
	var val := "1"
	if o[0] == "hold":
		if not await confirm("내 주식을 안 팔겠다고 약속할까요?", "이기면 한 달 동안 한 주라도 팔면 바로 공약 파기예요.", "약속하기"):
			return
	else:
		var a := await ask("%s 공약" % o[1], [{"label": o[2], "value": o[3], "type": "num"}], "약속하기", "이기면 한 달 안에 지켜야 해요.")
		if a.size() != 1:
			return
		val = a[0]
	await act("option", {"act": "oath", "cid": cid, "kind": o[0], "val": num(val)})


func _oath(o: Dictionary, d: Dictionary) -> void:
	var st := str(o["state"])
	var c := K.card(root, "jb_card_gold" if st == "due" and yes(o, "mine") else ("jb_card_green" if st == "kept" else ("jb_card_red" if st == "broken" else "jb_card")), 10)
	var r := K.row(c)
	for x in OATH:
		if x[0] == o["kind"]:
			K.icon(r, x[4], 76)
	var v := K.col(r, 0)
	K.cut(v, "%s %s 대표" % [o["company"], o["ceo"]], 28, K.DIM)
	K.text(v, o["text"], 34, K.WHITE, "b", true)
	if st == "due":
		K.timer(r, int(o["left"]), 34, K.RED)
		K.gauge(c, float(o["done"]), "jb_bar_green" if float(o["done"]) >= 1.0 else "jb_bar_gold", 26)
		if yes(o, "mine"):
			var k := str(o["kind"])
			var val := float(o["val"])
			if k == "wage":
				K.btn(c, "임금 %d%% 올리기" % int(val), func(): act("option", {"act": "raise", "pct": int(val)}), "gold", true, 34, 104)
			elif k == "gift":
				K.btn(c, "%s 나누기" % K.short(val * (1.0 - float(o["done"]))), func():
					if await confirm("사재를 나눌까요?", "내 현금 %s이 다른 주주에게 지분대로 가요." % K.short(val * (1.0 - float(o["done"]))), "나누기"):
						await act("option", {"act": "gift", "cid": o["cid"], "amount": int(ceilf(val * (1.0 - float(o["done"]))))}), "gold", true, 34, 104)
			elif k == "div" and d.get("firm") is Dictionary:
				var amt := ceilf(float(d["firm"]["vault"]) * val * (1.0 - float(o["done"])) / 100.0) + 1.0
				K.btn(c, "배당 %s 주기" % K.short(amt), func():
					if await confirm("배당할까요?", "금고에서 %s이 주주에게 지분대로 나가요." % K.short(amt), "배당"):
						await act("firm", {"act": "dividend", "amount": int(amt)}), "gold", true, 34, 104)
			elif k == "burn":
				K.btn(c, "자사주 사서 없애기", go.bind("capital"), "gold", true, 34, 104)
			elif k == "equip":
				K.btn(c, "설비 한 단계 올리기", func(): act("firm", {"act": "equip"}), "gold", true, 34, 104)
			else:
				K.text(c, "주식을 팔지 말고 버티면 돼요.", 29, K.SOFT)
	else:
		K.badge(r, "지켰어요" if st == "kept" else "어겼어요", 30, Color("1a1400"), "jb_badge" if st == "kept" else "jb_badge_dark")


func _mine(o: Dictionary, free: float) -> void:
	var gain := (float(o["price"]) - float(o["strike"])) * float(o["qty"])
	var cost := float(o["strike"]) * float(o["qty"])
	var ready_ := int(o["wait"]) <= 0
	var c := K.card(root, "jb_card_gold" if ready_ else "jb_card", 12)
	var r := K.row(c)
	K.icon(r, "ji_star", 84)
	var v := K.col(r, 0)
	K.cut(v, o["company"], 38, K.WHITE, "k")
	K.text(v, "주당 %s에 %s주" % [K.won(o["strike"]), K.comma(o["qty"])], 31, K.SOFT)
	var v2 := K.col(r, 0)
	v2.size_flags_horizontal = Control.SIZE_SHRINK_END
	K.text(v2, "지금 쓰면", 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(v2, "%s%s" % ["+" if gain > 0 else "", K.short(gain)], 40, K.tone(gain), "k")
	K.kv(c, "지금 한 주 값", K.won(o["price"]), K.WHITE, 30)
	if ready_:
		var b := K.btn(c, "%s 내고 %s주 사기" % [K.short(cost), K.comma(o["qty"])], func():
			if await confirm("스톡옵션을 쓸까요?", "%s을 내고 %s주를 받아요. 지금 값이면 %s%s이에요." % [K.short(cost), K.comma(o["qty"]), "+" if gain > 0 else "", K.short(gain)], "사기"):
				await act("option", {"act": "use", "id": int(o["id"])}), "gold", true)
		b.disabled = free < cost
		K.timer(c, int(o["ends"]), 28, K.ORANGE, "%s 안에 써야 해요")
	else:
		K.gauge(c, 1.0 - float(o["secs"]) / 43200.0, "jb_bar_blue", 24)
		K.timer(c, int(o["secs"]), 31, K.BLUE, "%s 뒤부터 쓸 수 있어요. 그 전에 퇴사하면 사라져요")


func _grant(f: Dictionary, d: Dictionary) -> void:
	K.section(root, "직원에게 스톡옵션 주기", "%s · 한 주 %s" % [f["name"], K.won(f["price"])])
	var c := K.card(root, "jb_card_blue", 12)
	K.text(c, "석 달 뒤 정해진 값에 주식을 살 권리예요. 회사가 크면 직원도 벌고, 그 전에 떠나면 사라져요.", 30, K.SOFT, "r", true)
	var lim := float(f["total"]) * 0.15
	K.kv(c, "나눠 준 주식", "%s / %s주" % [K.comma(f["used"]), K.comma(floorf(lim))], K.GOLD, 30)
	K.gauge(c, float(f["used"]) / maxf(1.0, lim), "jb_bar_gold", 22)
	var ps: Array = f.get("people", [])
	if ps.is_empty():
		K.text(c, "유저 직원이 있어야 줄 수 있어요. 메신저에서 스카우트해 보세요.", 31, K.ORANGE, "b", true)
		K.btn(c, "사람 찾기", go.bind("messenger:people"), "gold", true, 34, 100)
	for p in ps:
		var r := person(c, p["name"], "%s · %s" % [p["title"], "접속 중" if yes(p, "online") else "자리 비움"], false, K.GREEN if yes(p, "online") else K.DIM, 96)
		var b := K.btn(r, "주기", func():
			var a := await ask("%s에게 스톡옵션" % p["name"], [{"label": "몇 주 (최대 %s주)" % K.comma(p["left"]), "value": str(int(minf(float(p["left"]), 100.0))), "type": "num"}, {"label": "주당 살 값(원), 지금 %s원" % K.comma(f["price"]), "value": str(int(f["price"])), "type": "num"}], "주기", "한 번 주면 거둘 수 없어요.")
			if a.size() == 2:
				await act("option", {"act": "grant", "to": p["name"], "qty": num(a[0]), "strike": num(a[1])}), "gold", false, 34, 100)
		b.disabled = float(p["left"]) < 1
	for g2 in d.get("given", []):
		K.kv(c, "%s · %s주, %s" % [g2["name"], K.comma(g2["qty"]), K.won(g2["strike"])], {"on": "%d달 남음" % int(g2["wait"]) if int(g2["wait"]) > 0 else "쓸 수 있음", "used": "행사함"}.get(g2["state"], "사라짐"), K.SOFT, 28)
	if int(f["staff"]) > 0:
		K.btn(c, "모든 직원 임금 올리기", func():
			var a := await ask("임금 인상", [{"label": "몇 % 올릴까요 (1~50)", "value": "5", "type": "num"}], "올리기", "직원 %d명 모두의 월급이 바로 올라요. 임금 공약에도 쳐 줘요." % int(f["staff"]))
			if a.size() == 1:
				await act("option", {"act": "raise", "pct": num(a[0])}), "dark", true, 33, 100)
