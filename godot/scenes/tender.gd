extends "res://scenes/pw_page.gd"
## 공개매수: 주식을 비싸게 사들여 대표 자리를 빼앗는다. 대표는 백기사, 황금낙하산, 맞불로 막는다

var arg := "":
	set(v):
		arg = v
		view_arg = v


func _init() -> void:
	view_name = "tender"


func build(d: Dictionary) -> void:
	if arg == "":
		_list(d)
	elif d.get("co") is Dictionary:
		_fight(d)
	else:
		head("공개매수", "ji_cash", "", "", "tender", "공개매수")
		empty("공개매수를 걸 수 없는 종목이에요", "코인에는 대표가 없어요.")


func _list(d: Dictionary) -> void:
	head("공개매수", "ji_cash", "시세보다 비싸게 주식을 사들여요. 과반을 모으면 그 자리에서 대표가 돼요. 10분 동안 모두가 지켜봐요.")
	var live: Array = d.get("live", [])
	K.section(root, "지금 벌어지는 싸움", "%d건" % live.size(), K.RED)
	if live.is_empty():
		K.text(root, "아직 조용해요. 아래에서 노릴 회사를 고르세요.", 31, K.DIM, "r", true)
	for x in live:
		var c := K.card_btn(root, go.bind("tender:" + str(x["cid"])), "jb_card_red", 10)
		var r := K.row(c)
		K.cut(r, x["name"], 42, K.WHITE, "k")
		K.timer(r, int(x["left"]), 44)
		K.gauge(c, float(x["hot"]) / 50.0, "jb_bar_red", 28)
		var r2 := K.row(c)
		K.text(r2, "%d명이 붙음 · 최고 %s" % [int(x["n"]), K.won(x["top"])], 30, K.SOFT)
		K.push(r2)
		K.text(r2, "%.1f%% / 과반" % float(x["hot"]), 31, K.GOLD, "b")
	var mine: Array = d.get("mine", [])
	if not mine.is_empty():
		K.section(root, "내가 주주인 회사")
		for x in mine.slice(0, 6):
			var r := K.row(K.card_btn(root, go.bind("tender:" + str(x["cid"])), "jb_card_gold" if yes(x, "ceo_me") else "jb_card"))
			var v := K.col(r, 0)
			K.cut(v, x["name"], 36, K.WHITE, "b")
			K.text(v, "내가 대표예요. 눌러서 방어 준비" if yes(x, "ceo_me") else "대표 %s" % (x["ceo"] if x.get("ceo") != null else "없음"), 28, K.GOLD if yes(x, "ceo_me") else K.DIM)
			K.text(r, "%.1f%%" % float(x["pct"]), 40, K.GOLD, "k")
	K.section(root, "노릴 회사", "과반까지 드는 돈(웃돈 25%)")
	for x in d.get("targets", []):
		var c := K.card_btn(root, go.bind("tender:" + str(x["cid"])), "jb_card_blue" if yes(x, "user") else "jb_card", 4, Vector4(28, 14, 28, 18))
		var r := K.row(c)
		var v := K.col(r, 0)
		K.cut(v, x["name"], 35, K.WHITE, "b")
		K.cut(v, "%s · 대표 %s" % ["유저 회사" if yes(x, "user") else K.won(x["last"]), x["ceo"] if x.get("ceo") != null else "없음"], 28, K.DIM)
		var ok := float(x["cost"]) <= float(d.get("free", 0))
		K.text(r, K.short(x["cost"]), 34, K.GREEN if ok else K.SOFT, "b")
		K.gauge(c, float(d.get("free", 0)) / maxf(1.0, float(x["cost"])), "jb_bar_green" if ok else "jb_bar_gold", 16)


func _fight(d: Dictionary) -> void:
	var co: Dictionary = d["co"]
	var ls: Array = d.get("list", [])
	var cid := str(co["cid"])
	head(co["name"], "ji_cash", "", "내 돈 %s" % K.short(d["free"]), "tender", "공개매수")
	for a in d.get("asks", []):
		var c := K.card(root, "jb_card_green", 12)
		var r := person(c, "%s 대표의 부탁" % a["ceo"], "백기사가 되어 회사를 지켜 주세요", false, K.GREEN)
		K.timer(r, int(a["left"]), 40, K.GREEN)
		var off := (1.0 - float(a["price"]) / maxf(1.0, float(co["last"]))) * 100.0
		K.text(c, "%s %s주를 주당 %s에 살 수 있어요. 시세보다 %.0f%% %s, 모두 %s." % ["자사주" if a["src"] == "own" else "새 주식", K.comma(a["qty"]), K.won(a["price"]), absf(off), "싸고" if off >= 0 else "비싸고", K.short(float(a["price"]) * float(a["qty"]))], 32, K.WHITE, "r", true)
		var b := K.row(c)
		K.btn(b, "백기사 되기", func(): act("tender", {"act": "ride", "id": int(a["id"])}), "gold", true)
		K.btn(b, "거절", func(): act("tender", {"act": "pass", "id": int(a["id"])}), "dark", true)
	_stage(d, co, ls)
	var mine: Variant = null
	for t in ls:
		_bid(t, co, d)
		if yes(t, "mine"):
			mine = t
	if mine == null:
		_open(d, co, ls)
	if yes(co, "ceo_me"):
		_defend(d, co, ls, cid)
	elif co.get("chute") != null:
		var c := K.card(root, "jb_card", 4)
		K.text(c, "황금낙하산이 걸려 있어요", 34, K.ORANGE, "b")
		K.text(c, "대표를 몰아내면 %s에서 %s이 나가요." % ["회사 금고" if yes(co, "user") else "새 대표 지갑", K.short(co["chute"])], 30, K.SOFT, "r", true)
	var b := K.row(root)
	K.btn(b, "차트 보기", go.bind("stock:" + cid), "dark", true, 34, 100)
	K.btn(b, "주주총회", go.bind("meeting:" + cid), "dark", true, 34, 100)


## 공격자와 대표가 마주 보는 그림, 지분 막대와 과반 선
func _stage(d: Dictionary, co: Dictionary, ls: Array) -> void:
	var atk: Variant = null
	for t in ls:
		if t["side"] == "attack" and (atk == null or float(t["have"]) > float(atk["have"])):
			atk = t
	var c := K.card(root, "jb_card_red" if atk != null else "jb_card", 14)
	var r := K.row(c)
	var ceo := str(co["ceo"]) if co.get("ceo") != null else "빈자리"
	for o in [[str(atk["who"]) if atk != null else "", "공격", K.RED, atk != null and yes(atk, "npc")], [ceo, "지금 대표", K.BLUE, ceo == "한결" or ceo.contains("한여사") or ceo.contains("펀드")]]:
		var v := K.col(r, 2)
		if o[0] == "":
			K.gap(v, 40)
			K.text(v, "공격 없음", 38, K.DIM, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			if o[0] != "빈자리":
				K.portrait(v, face_of(o[0], o[3]), 190).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			else:
				K.icon(v, "ji_lock", 150).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			K.cut(v, o[0], 38, K.WHITE, "k", HORIZONTAL_ALIGNMENT_CENTER)
			K.text(v, o[1], 28, o[2], "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		if r.get_child_count() == 1:
			var m := K.col(r, 0)
			m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			m.alignment = BoxContainer.ALIGNMENT_CENTER
			if atk != null:
				K.timer(m, int(atk["left"]), 60).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			K.text(m, "시세 %s" % K.won(co["last"]), 32, K.tone(float(co["last"]) - float(co["ref"])), "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	var cols := {}
	var pal := [K.PURPLE, K.GREEN, K.ORANGE, K.SOFT]
	var parts := []
	var hs: Array = d.get("holders", [])
	hs = hs.duplicate()
	hs.sort_custom(func(a, z): return (1 if a["name"] == "일반 주주" else 0) < (1 if z["name"] == "일반 주주" else 0))
	for h in hs:
		var nm := str(h["name"])
		cols[nm] = K.DIM if nm == "일반 주주" else (K.BLUE if nm == ceo else (K.RED if atk != null and nm == str(atk["who"]) else (K.GOLD if yes(h, "me") else pal.pop_front())))
		parts.append([float(h["pct"]) / 100.0, cols[nm]])
	parts.sort_custom(func(a, z): return a[1] == K.RED and z[1] != K.RED)
	bar(c, parts, 52, 0.5)
	K.text(c, "흰 선이 과반이에요. 한 사람이 %s주를 모으면 대표가 돼요." % K.comma(co["half"]), 28, K.DIM, "r", true)
	for h in hs:
		legend(c, cols[str(h["name"])], str(h["name"]) + (" (나)" if yes(h, "me") else ""), "%.1f%%" % float(h["pct"]))


func _bid(t: Dictionary, co: Dictionary, d: Dictionary) -> void:
	var mine := yes(t, "mine")
	var c := K.card(root, "jb_card_gold" if mine else "jb_card", 12)
	var r := person(c, str(t["who"]) + (" (나)" if mine else ""), ("방어 매수" if t["side"] == "defend" else "공격 매수") + (" · 지금 최고가" if yes(t, "top") else ""), yes(t, "npc"), K.GOLD if yes(t, "top") else K.DIM)
	K.timer(r, int(t["left"]), 42)
	var gr := K.grid(c, 3, 10)
	K.tile(gr, "주당", K.won(t["price"]), K.GOLD)
	K.tile(gr, "웃돈", "+%d%%" % int(t["pm"]), K.RED)
	K.tile(gr, "모은 주식", "%s주" % K.comma(t["got"]))
	K.gauge(c, float(t["got"]) / maxf(1.0, float(t["want"])), "jb_bar_red" if t["side"] == "attack" else "jb_bar_blue", 28)
	K.text(c, "%s주까지 삼 · 지금 가진 주식 %s주%s" % [K.comma(t["want"]), K.comma(t["have"]), ", 과반까지 %s주" % K.comma(maxf(0, float(co["half"]) - float(t["have"]))) if t["side"] == "attack" else ""], 29, K.SOFT, "r", true)
	if mine:
		var b := K.row(c)
		K.btn(b, "값·수량 올리기", _raise.bind(t, co, d), "gold", true)
		var x := K.btn(b, "거두기", func():
			if await confirm("공개매수를 거둘까요?", "산 주식은 그대로 갖고, 묶인 돈 %s을 돌려받아요." % K.short(t["hold"]), "거두기"):
				await act("tender", {"act": "cancel", "id": int(t["id"])}), "dark", true)
		x.disabled = not yes(t, "can_cancel")
	elif float(co["can_sell"]) > 0:
		var most := int(minf(float(co["can_sell"]), float(t["want"]) - float(t["got"])))
		K.btn(c, "이 값에 팔기 (최대 %s주, %s)" % [K.comma(most), K.short(float(t["price"]) * most)], func():
			var a := await ask("%s에게 팔기" % t["who"], [{"label": "몇 주 (최대 %s주)" % K.comma(most), "value": str(most), "type": "num"}], "팔기", "주당 %s. 바로 팔리고 되돌릴 수 없어요.%s" % [K.won(t["price"]), " 이 주식으로 대표가 바뀔 수도 있어요." if t["side"] == "attack" else ""])
			if a.size() == 1:
				await act("tender", {"act": "accept", "id": int(t["id"]), "qty": num(a[0])}), "blue", true, 34)


func _open(d: Dictionary, co: Dictionary, ls: Array) -> void:
	var me_ceo := yes(co, "ceo_me")
	if me_ceo and ls.is_empty():
		return
	var need := int(maxf(float(co["min_qty"]), float(co["half"]) - float(co["mine"])))
	var c := K.card(root, "jb_card", 12)
	K.text(c, "맞불 공개매수" if me_ceo else ("더 높은 값으로 맞붙기" if not ls.is_empty() else "공개매수 걸기"), 38, K.WHITE, "b")
	K.kv(c, "내 주식", "%s주 (%.1f%%)" % [K.comma(co["mine"]), float(co["mine"]) * 100.0 / float(co["total"])])
	if not me_ceo:
		K.kv(c, "과반까지", "%s주" % K.comma(maxf(0, float(co["half"]) - float(co["mine"]))), K.GOLD)
	K.kv(c, "부를 수 있는 가장 낮은 값", K.won(co["min"]))
	K.text(c, "웃돈이 클수록 일반 주주가 많이 팔아요. 10%면 10분에 다섯 명 중 한 명, 25%면 절반 넘게 넘어와요. 신고비 0.5%.", 29, K.DIM, "r", true)
	var b := K.row(c)
	var base := maxf(ceilf(float(co["last"]) * 1.1), float(co["min"]))
	for k in [1.0, 1.14, 1.27]:
		var pr := int(ceilf(base * k))
		var pm := (pr / maxf(1.0, float(co["last"])) - 1.0) * 100.0
		K.btn(b, "웃돈 +%.0f%%\n%s" % [pm, K.won(pr)], _go.bind(co, pr, need, d), "red" if not me_ceo else "blue", true, 32, 124)


func _go(co: Dictionary, pr: int, need: int, d: Dictionary) -> void:
	var most := int(float(d["free"]) / 1.005 / pr)
	var a := await ask("%s 공개매수" % co["name"], [{"label": "주당 가격(원)", "value": str(pr), "type": "num"}, {"label": "몇 주까지 살까요", "value": str(mini(need, maxi(most, 0))), "type": "num"}], "선언하기", "돈이 바로 묶이고 모두에게 알림이 가요. 지금 돈으로는 최대 %s주예요. 남은 돈은 끝나면 돌아와요." % K.comma(maxi(0, most)))
	if a.size() == 2:
		await act("tender", {"act": "open", "cid": co["cid"], "price": num(a[0]), "qty": num(a[1])})


func _raise(t: Dictionary, co: Dictionary, _d: Dictionary) -> void:
	var need := int(maxf(float(t["want"]), float(t["got"]) + float(co["half"]) - float(t["have"])))
	var a := await ask("값·수량 올리기", [{"label": "주당 가격(원)", "value": str(int(maxf(ceilf(float(t["price"]) * 1.03), float(co["min"])))), "type": "num"}, {"label": "몇 주까지 살까요", "value": str(need), "type": "num"}], "올리기", "이미 산 %s주는 그대로예요. 더 드는 돈이 바로 묶이고, 마감이 2분보다 적으면 2분으로 늘어나요." % K.comma(t["got"]))
	if a.size() == 2:
		await act("tender", {"act": "raise", "id": int(t["id"]), "price": num(a[0]), "qty": num(a[1])})


func _defend(d: Dictionary, co: Dictionary, ls: Array, cid: String) -> void:
	var hot := ls.any(func(t): return not yes(t, "mine"))
	K.section(root, "대표의 방어", "공격받는 중" if hot else "지금은 평온해요", K.RED if hot else K.DIM)
	var c := K.card(root, "jb_card_blue", 12)
	var r := K.row(c)
	K.icon(r, "ji_ps_heart", 80)
	var v := K.col(r, 0)
	K.text(v, "백기사 부르기", 38, K.WHITE, "b")
	K.text(v, "믿는 사람에게 주식을 싸게 넘겨요. 새 주식은 과반 문턱도 올려요.", 29, K.SOFT, "r", true)
	K.kv(c, "줄 수 있는 새 주식 / 자사주", "%s주 / %s주" % [K.comma(co["new_left"]), K.comma(co["treasury"])], K.GOLD, 30)
	for s in d.get("sent", []):
		K.kv(c, "%s에게 %s주, 주당 %s" % [s["name"], K.comma(s["qty"]), K.won(s["price"])], {"open": "답 기다리는 중", "done": "백기사가 됐어요", "no": "거절"}.get(s["state"], "지나감"), K.GREEN if s["state"] == "done" else K.DIM, 28)
	if hot:
		people(c, d.get("people", []), _knight.bind(co, cid))
	else:
		K.text(c, "공격이 시작되면 부를 수 있어요.", 29, K.DIM)
	var c2 := K.card(root, "jb_card_gold", 12)
	var r2 := K.row(c2)
	K.icon(r2, "ji_star", 80)
	var v2 := K.col(r2, 0)
	K.text(v2, "황금낙하산", 38, K.WHITE, "b")
	if co.get("chute") != null:
		K.text(v2, "걸려 있어요. 자리를 빼앗기면 %s을 받아요." % K.short(co["chute"]), 30, K.GOLD, "b", true)
	else:
		K.text(v2, "자리를 빼앗기면 큰돈을 받고 나가요. 공격할 마음이 줄어요. 대표마다 한 번뿐이에요.", 29, K.SOFT, "r", true)
		var top := floorf(float(co["last"]) * float(co["total"]) / 10.0)
		K.btn(c2, "낙하산 걸기 (최대 %s)" % K.short(top), func():
			var a := await ask("황금낙하산", [{"label": "받을 돈(원)", "value": str(int(top)), "type": "num"}], "걸기", "한 번 걸면 바꿀 수 없어요. 자리를 빼앗길 때 회사 금고에 있는 만큼 나가요.")
			if a.size() == 1:
				await act("tender", {"act": "chute", "cid": cid, "amount": num(a[0])}), "gold", true)


func _knight(nm: String, co: Dictionary, cid: String) -> void:
	var own := float(co["treasury"]) > 0
	var most := int(co["treasury"] if own else co["new_left"])
	var a := await ask("%s에게 백기사 부탁" % nm, [{"label": "몇 주 (최대 %s주)" % K.comma(most), "value": str(most), "type": "num"}, {"label": "주당 가격(시세 %s원의 70%%부터)" % K.comma(co["last"]), "value": str(int(ceilf(float(co["last"]) * 0.8))), "type": "num"}], "부탁하기", "%s를 줘요. 10분 안에 답해야 해요." % ("자사주" if own else "새 주식"))
	if a.size() == 2:
		await act("tender", {"act": "knight", "cid": cid, "to": nm, "src": "own" if own else "new", "qty": num(a[0]), "price": num(a[1])})
