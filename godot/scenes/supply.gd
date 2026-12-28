extends "res://scenes/pw_page.gd"
## 공급·운송 계약: 주는 회사는 초마다 돈을 받고, 받는 회사는 매출이 오른다. 단가와 기간을 흥정한다

var arg := "":
	set(v):
		arg = v
		view_arg = v
var tab := "sell"


func _init() -> void:
	view_name = "supply"


func build(d: Dictionary) -> void:
	if arg != "":
		if d.get("deal") is Dictionary:
			_deal(d["deal"])
		else:
			head("공급 계약", "ji_contract", "", "", "supply", "공급")
			empty("지금은 볼 수 없는 계약이에요")
		return
	head("공급·운송 계약", "ind_logistics", "받는 회사는 매출이 오르고, 주는 회사는 초마다 돈을 받아요. 업종 궁합이 맞을수록 이득이 커요.")
	if yes(d, "none"):
		empty("회사가 있어야 계약할 수 있어요")
		K.btn(root, "창업하기", go.bind("company"), "gold", true)
		return
	var on := []
	var wait := []
	for x in d.get("deals", []):
		(on if x["state"] == "on" else wait).append(x)
	if not wait.is_empty():
		K.section(root, "흥정 중", "%d건" % wait.size(), K.GOLD)
	for x in wait:
		var c := K.card_btn(root, go.bind("supply:%d" % int(x["id"])), "jb_card_gold" if yes(x, "mine") else "jb_card", 8)
		_flow(c, x)
		var r := K.row(c)
		K.text(r, "월 %s · %d달 · 매출 +%.0f%%" % [K.short(x["price"]), int(x["months"]), float(x["boost"])], 30, K.SOFT)
		K.push(r)
		if yes(x, "mine"):
			K.text(r, "답하기", 34, K.GOLD, "b")
		else:
			K.timer(r, int(x["left"]), 30, K.DIM)
	K.section(root, "이어지는 계약", "%d건, 주는 쪽과 받는 쪽 세 개씩" % on.size())
	if on.is_empty():
		K.text(root, "아직 계약이 없어요. 아래에서 상대를 고르세요.", 31, K.DIM, "r", true)
	for x in on:
		var sell: bool = x["side"] == "s"
		var c := K.card(root, "jb_card_green" if sell else "jb_card_blue", 10)
		_flow(c, x)
		var gr := K.grid(c, 2, 10)
		if sell:
			K.tile(gr, "들어오는 돈", "초당 +%s" % K.won(float(x["price"]) / 14400.0), K.GOLD)
			K.tile(gr, "원가", "초당 -%s" % K.won(float(x["cost"]) / 14400.0), K.BLUE)
		else:
			K.tile(gr, "매출", "+%.0f%%" % float(x["boost"]), K.RED)
			K.tile(gr, "내는 돈", "초당 -%s" % K.won(float(x["price"]) / 14400.0), K.BLUE)
		K.gauge(c, float(x["left"]) / (float(x["months"]) * 14400.0), "jb_bar_green" if sell else "jb_bar_blue", 20)
		var r := K.row(c)
		K.timer(r, int(x["left"]), 31, K.SOFT, "%s 남음")
		K.push(r)
		K.btn(r, "깨기", func():
			if await confirm("계약을 깰까요?", "위약금 %s을 금고에서 내고 평판이 떨어져요." % K.short(x["fee"]), "깨기"):
				await act("supply", {"act": "break", "id": int(x["id"])}), "red", false, 31, 92)
	K.section(root, "새 계약 찾기")
	K.tabs(root, [["sell", "우리가 공급"], ["buy", "공급받기"]], tab, func(t):
		tab = t
		redraw())
	for x in d.get("users", []):
		var q: Dictionary = x[tab]
		var c := K.card(root, "jb_card_gold", 8)
		var r := person(c, x["name"], "대표 %s · %s" % [x["owner"], "접속 중" if yes(x, "online") else "자리 비움"], false, K.GREEN if yes(x, "online") else K.DIM)
		_offer(r, x, q)
	for x in d.get(tab, []):
		var c := K.card(root, "jb_card", 4, Vector4(28, 14, 28, 18))
		var r := K.row(c)
		K.icon(r, "ind_" + str(x["ind"]), 80)
		var v := K.col(r, 0)
		K.cut(v, x["name"], 36, K.WHITE, "b")
		K.cut(v, "월 %s쯤 이득이 나는 자리" % K.short(x["est"]), 28, K.DIM)
		_offer(r, x, x)


func _offer(r: Node, x: Dictionary, q: Dictionary) -> void:
	var v := K.col(r, 0)
	v.size_flags_horizontal = Control.SIZE_SHRINK_END
	K.text(v, "궁합", 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.text(v, "+%.0f%%" % float(q["boost"]), 38, K.RED if float(q["boost"]) >= 8 else K.SOFT, "k")
	K.btn(r, "제안", _propose.bind(x, q), "gold", false, 34, 100)


func _propose(x: Dictionary, q: Dictionary) -> void:
	var sell := tab == "sell"
	var a := await ask("%s에 공급 제안" % x["name"] if sell else "%s에서 공급받기" % x["name"], [{"label": "한 달 값(원)", "value": str(int(float(q["est"]) * (0.8 if sell else 0.6) / 10000.0) * 10000), "type": "num"}, {"label": "몇 달 (1~6)", "value": "3", "type": "num"}, {"label": "한마디", "value": "", "max": 60}], "제안하기", "받는 쪽은 매출이 %.0f%% 올라 한 달에 %s쯤 더 벌어요. 주는 쪽 원가는 한 달 %s이에요. 그 사이 값에서 만나요." % [float(q["boost"]), K.short(q["est"]), K.short(q["cost"])])
	if a.size() != 3:
		return
	var p := {"act": "propose", "role": tab, "price": num(a[0]), "months": num(a[1]), "msg": a[2]}
	if x.has("firm"):
		p["firm"] = int(x["firm"])
	else:
		p["cid"] = x["cid"]
	var o := await act("supply", p)
	if yes(o, "ok"):
		go("supply:%d" % int(o["id"]))


func _flow(c: Node, x: Dictionary) -> void:
	var r := K.row(c, 10)
	K.icon(r, "ind_" + str(x["s_ind"]), 72)
	K.cut(r, x["s"], 33, K.GOLD if x["side"] == "s" else K.WHITE, "b")
	K.text(r, "→", 44, K.ORANGE, "k")
	K.cut(r, x["b"], 33, K.GOLD if x["side"] == "b" else K.WHITE, "b", HORIZONTAL_ALIGNMENT_RIGHT)
	K.icon(r, "ind_" + str(x["b_ind"]), 72)


func _deal(x: Dictionary) -> void:
	var sell: bool = x["side"] == "s"
	var id := int(x["id"])
	head("공급 흥정", "ji_contract", "", "%d번째 안" % int(x["round"]), "supply", "공급")
	var c := K.card(root, "jb_card_gold", 12)
	_flow(c, x)
	var h := K.row(c)
	var v := K.col(h, 0)
	K.text(v, "한 달 값 · %d달" % int(x["months"]), 28, K.DIM)
	K.text(v, K.short(x["price"]), 62, K.GOLD, "k")
	if x["state"] == "open":
		K.timer(h, int(x["left"]), 36, K.ORANGE)
	# 원가와 받는 쪽 이득 사이 어디쯤인지
	var lo := float(x["cost"])
	var hi := float(x["est"])
	bar(c, [[lo / (hi * 1.3), K.BLUE], [(hi - lo) / (hi * 1.3), K.GREEN], [0.3 / 1.3, K.RED]], 44, clampf(float(x["price"]) / (hi * 1.3), 0.0, 1.0))
	legend(c, K.BLUE, "주는 쪽 원가", K.short(lo))
	legend(c, K.GREEN, "받는 쪽이 더 버는 돈 (매출 +%.0f%%)" % float(x["boost"]), K.short(hi))
	var gain := (float(x["price"]) - lo) if sell else (hi - float(x["price"]))
	K.kv(c, "이 값이면 우리 이득", "한 달 %s%s" % ["+" if gain > 0 else "", K.short(gain)], K.tone(gain), 34)
	var ch := K.card(root, "jb_card", 10)
	for m in x.get("msgs", []):
		var mr := K.row(ch, 12)
		K.text(mr, m["who"], 30, K.GOLD, "b").size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		K.text(mr, m["body"], 31, K.WHITE, "r", true)
	if x["state"] != "open":
		K.text(root, {"on": "계약이 이어지고 있어요.", "no": "흥정이 깨졌어요.", "broken": "깨진 계약이에요."}.get(x["state"], "끝난 계약이에요."), 36, K.GREEN if x["state"] == "on" else K.DIM, "b", true)
		return
	if yes(x, "mine"):
		K.btn(root, "서명하기", func(): act("supply", {"act": "sign", "id": id}), "gold", true, 42)
		K.btn(root, "다른 값 부르기", func():
			var a := await ask("다시 부르기", [{"label": "한 달 값(원)", "value": str(int(x["price"])), "type": "num"}, {"label": "몇 달 (1~6)", "value": str(int(x["months"])), "type": "num"}, {"label": "한마디", "value": "", "max": 60}], "부르기")
			if a.size() == 3:
				await act("supply", {"act": "counter", "id": id, "price": num(a[0]), "months": num(a[1]), "msg": a[2]}), "blue", true)
	else:
		K.text(root, "%s의 답을 기다리고 있어요." % (x["b"] if sell else x["s"]), 33, K.ORANGE, "b", true)
	K.btn(root, "그만두기", func(): act("supply", {"act": "reject", "id": id}), "dark", true, 33, 100)
