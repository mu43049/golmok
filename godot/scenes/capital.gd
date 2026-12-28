extends "res://scenes/pw_page.gd"
## 자사주·증자: 상장한 회사의 주식 수를 다루는 곳. 사서 없애고, 새로 내고, 나눠 준다

var arg := ""


func _init() -> void:
	view_name = "capital"


func build(d: Dictionary) -> void:
	var f: Variant = d.get("firm")
	head("자사주·증자", "ind_finance", "")
	for x in d.get("live", []):
		_live(x, float(d["free"]))
	if not (f is Dictionary) or f.get("cid") == null:
		empty("상장한 회사 대표만 쓸 수 있어요", "석 달 연속 흑자, 금고 500만원, 직원 3명이면 상장할 수 있어요. 다른 회사가 새 주식을 내놓으면 여기서 청약해요.")
		K.btn(root, "내 회사 보기", go.bind("company"), "gold", true)
		return
	var total := float(f["total"])
	var c := K.card(root, "jb_card_blue", 12)
	var r := K.row(c)
	K.icon(r, "ind_" + str(f["ind"]), 92)
	var v := K.col(r, 0)
	K.cut(v, f["name"], 42, K.WHITE, "k")
	K.text(v, "%s원 (%s)" % [K.comma(f["last"]), K.pct(f["last"], f["ref"])], 34, K.tone(float(f["last"]) - float(f["ref"])), "b")
	var v2 := K.col(r, 0)
	v2.size_flags_horizontal = Control.SIZE_SHRINK_END
	K.text(v2, "금고", 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(v2, K.short(f["vault"]), 40, K.GOLD, "k")
	var own := float(f["mine"])
	var tr := float(f["treasury"])
	bar(c, [[own / total, K.GOLD], [tr / total, K.GREEN], [(total - own - tr) / total, K.DIM]], 48, 0.5)
	legend(c, K.GOLD, "내 주식", "%s주 (%.1f%%)" % [K.comma(own), own * 100.0 / total])
	legend(c, K.GREEN, "자사주 (표가 없어요)", "%s주" % K.comma(tr))
	legend(c, K.DIM, "다른 주주", "%s주" % K.comma(total - own - tr))
	var last := float(f["last"])
	var left := int(f["buy_left"])
	var b := K.card(root, "jb_card_green", 12)
	_top(b, "ji_cash", "자사주 매입", "금고 돈으로 시장에서 우리 주식을 사요. 주가를 받치고, 백기사에게 줄 수도 있어요.")
	K.gauge(b, left / maxf(1.0, total * 0.05), "jb_bar_green", 24)
	K.text(b, "이번 달 %s주 더 살 수 있어요 (한 달 5%%)" % K.comma(left), 29, K.SOFT)
	var br := K.row(b)
	for k in [0.2, 0.5, 1.0]:
		var q := int(floorf(left * k))
		var x := K.btn(br, "%s주\n약 %s" % [K.comma(q), K.short(last * q)], func(): act("capital", {"act": "buyback", "qty": q}), "gold", true, 32, 124)
		x.disabled = q < 1 or last * q * 1.02 > float(f["vault"])
	var e := K.card(root, "jb_card_red", 12)
	_top(e, "ji_alert", "소각", "가진 자사주를 없애요. 주식 수가 줄어 모두의 지분과 한 주의 값이 올라요.")
	var eb := K.btn(e, "자사주 %s주 모두 없애기" % K.comma(tr) if tr > 0 else "없앨 자사주가 없어요", func():
		if await confirm("자사주를 없앨까요?", "%s주가 사라지고 되돌릴 수 없어요. 내 지분은 %.1f%%에서 %.1f%%로 커져요." % [K.comma(tr), own * 100.0 / total, own * 100.0 / (total - tr)], "없애기"):
			await act("capital", {"act": "burn", "qty": int(tr)}), "red", true)
	eb.disabled = tr < 1
	var a := K.card(root, "jb_card_gold", 12)
	_top(a, "ji_star", "유상증자", "새 주식을 시세보다 싸게 팔아 금고를 채워요. 3분 동안 청약하고 기존 주주가 먼저 받아요. 내 지분은 옅어져요.")
	if yes(f, "rights_ok"):
		var ar := K.row(a)
		for k in [[5, 10], [10, 15], [20, 20]]:
			var q := int(floorf(total * k[0] / 100.0))
			K.btn(ar, "%d%% 발행\n%d%% 할인" % k, _rights.bind(q, k[1], last, own, total), "gold", true, 32, 124)
		K.btn(a, "직접 정하기", _rights.bind(int(total / 10), 20, last, own, total), "dark", true, 33, 100)
	else:
		K.timer(a, int(d["month_left"]), 32, K.ORANGE, "이번 달에는 했어요. %s 뒤 다시")
	var g2 := K.card(root, "jb_card", 12)
	_top(g2, "ji_demand", "무상증자 1:1", "한 주를 가진 사람에게 한 주를 공짜로 더 줘요. 주식은 두 배, 주가는 절반이에요. 값이 싸 보여 거래가 늘어요.")
	var gb := K.btn(g2, "%s주를 %s주로, 주가 %s원으로" % [K.comma(total), K.comma(total * 2), K.comma(floorf(last / 2))] if yes(f, "bonus_ok") else "석 달에 한 번만 할 수 있어요", func():
		if await confirm("무상증자를 할까요?", "걸려 있던 주문은 모두 취소돼요. 표결이나 공개매수 중에는 할 수 없어요.", "나눠 주기"):
			await act("capital", {"act": "bonus"}), "blue", true, 32)
	gb.disabled = not yes(f, "bonus_ok")
	var log: Array = d.get("log", [])
	if not log.is_empty():
		K.section(root, "지난 기록")
		var lc := K.card(root, "jb_card", 8)
		for x in log:
			K.kv(lc, "%s %s주%s" % [{"buy": "자사주 매입", "burn": "소각", "rights": "유상증자", "bonus": "무상증자"}[x["kind"]], K.comma(x["qty"]), " · " + K.short(x["amount"]) if float(x["amount"]) > 0 else ""], K.ago(int(x["ago"])), K.DIM, 30)


func _top(c: Node, art: String, s: String, sub: String) -> void:
	var r := K.row(c)
	K.icon(r, art, 84)
	var v := K.col(r, 0)
	K.text(v, s, 38, K.WHITE, "b")
	K.text(v, sub, 29, K.SOFT, "r", true)


func _rights(q: int, disc: int, last: float, own: float, total: float) -> void:
	var a := await ask("유상증자", [{"label": "새 주식 수 (%s주까지)" % K.comma(floorf(total * 0.3)), "value": str(q), "type": "num"}, {"label": "할인 (10~30%)", "value": str(disc), "type": "num"}], "청약 열기", "이대로 다 팔리면 약 %s이 들어와요. 내가 청약하지 않으면 지분이 %.1f%%에서 %.1f%%로 줄어요." % [K.short(last * (100 - disc) / 100.0 * q * 0.97), own * 100.0 / total, own * 100.0 / (total + q)])
	if a.size() == 2:
		await act("capital", {"act": "rights", "qty": num(a[0]), "disc": num(a[1])})


func _live(x: Dictionary, free: float) -> void:
	var c := K.card(root, "jb_card_gold", 12)
	var r := K.row(c)
	var v := K.col(r, 0)
	K.text(v, "새 주식 청약 중", 28, K.GOLD, "b")
	K.cut(v, x["name"], 44, K.WHITE, "k")
	K.timer(r, int(x["left"]), 52)
	var gr := K.grid(c, 3, 10)
	K.tile(gr, "주당", K.won(x["price"]), K.GOLD)
	K.tile(gr, "지금 시세보다", "-%.0f%%" % ((1.0 - float(x["price"]) / maxf(1.0, float(x["last"]))) * 100.0), K.BLUE)
	K.tile(gr, "먼저 받는 내 몫", "%s주" % K.comma(x["ent"]), K.GREEN)
	K.gauge(c, float(x["subs"]) / maxf(1.0, float(x["qty"])), "jb_bar_red" if float(x["subs"]) > float(x["qty"]) else "jb_bar_gold", 28)
	K.text(c, "신청 %s주 / 새 주식 %s주" % [K.comma(x["subs"]), K.comma(x["qty"])], 29, K.SOFT)
	if x.get("sub") != null:
		K.text(c, "%s주를 신청했어요. 내 몫을 먼저 받고, 남으면 더 받아요." % K.comma(x["sub"]), 32, K.GREEN, "b", true)
		return
	var most := int(minf(float(x["qty"]), floorf(free / maxf(1.0, float(x["price"])))))
	var b := K.btn(c, "청약하기" if most > 0 else "현금이 모자라요", func():
		var a := await ask("%s 새 주식" % x["name"], [{"label": "몇 주 (최대 %s주)" % K.comma(most), "value": str(mini(most, maxi(1, int(x["ent"])))), "type": "num"}], "청약하기", "내 몫 %s주는 꼭 받아요. 그보다 많이 신청하면 남은 주식을 나눠 받고, 못 받은 돈은 돌아와요." % K.comma(x["ent"]))
		if a.size() == 1:
			await act("capital", {"act": "sub", "id": int(x["id"]), "qty": num(a[0])}), "gold", true, 40)
	b.disabled = most < 1
