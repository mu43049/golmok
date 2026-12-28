extends "res://ui/page.gd"
## 은행: 신용과 빚, 빌리기와 갚기, 예금, 신용·공매도 포지션, 거래 내역, 개인회생


func _init() -> void:
	view_name = "bank"


func _extra_sig() -> String:
	return str(g.holdings())


func _ask(a: String, head: String, most: float, note: String, ok: String) -> void:
	var x := await ask(head, [{"label": "금액(원)", "value": str(int(maxf(0, most))), "type": "num"}], ok, note)
	if x.size() == 1:
		await act("bank", {"act": a, "amount": int(x[0])})


func build(d: Dictionary) -> void:
	var loan := float(d.get("loan", 0))
	var dep := float(d.get("deposit", 0))
	var free := maxf(0, float(d.get("free", 0)))
	var rate := float(d.get("rate", 0))
	var cr := int(d.get("credit", 0))
	var left := maxf(0, float(d.get("cap", 0)) - loan)
	K.title(root, "은행", "쓸 수 있는 돈 %s" % K.short(free), K.SOFT, "ji_bank")
	var gr := K.grid(root, 3)
	for o in [["신용", "%d점" % cr, "900점 만점", K.GREEN if cr >= 700 else (K.GOLD if cr >= 500 else K.ORANGE)],
			["빚 합계", K.short(loan), "이자 한 달 %s" % K.short(loan * rate / 100.0), K.WHITE],
			["예금", K.short(dep), "한 달 +0.3%", K.WHITE]]:
		var c := K.card(gr, "jb_card", 2, Vector4(22, 18, 22, 22))
		K.text(c, o[0], 28, K.DIM)
		K.cut(c, o[1], 38, o[3], "k")
		K.cut(c, o[2], 26, K.SOFT)
	K.timer(root, int(d.get("month_left", 0)), 28, K.DIM, "이자와 예금 이자는 %s 뒤에 붙어요")
	menu([["유저 대출", "loans", "ji_loan"], ["주식 대여", "lend", "ji_cash"], ["송금", "messenger:people", "ji_messenger"]], 3)
	K.section(root, "대출")
	var c := K.card(root, "jb_card", 12)
	var r := K.row(c)
	K.portrait(r, "ch_npc_banker", 130)
	var v := K.col(r, 0)
	K.text(v, "신용 대출", 36, K.WHITE, "b")
	K.text(v, "신용, 월급, 회사 이익만큼 한도가 늘어요", 27, K.DIM)
	var v2 := K.col(r, 0)
	v2.size_flags_horizontal = Control.SIZE_SHRINK_END
	K.text(v2, "더 빌릴 수 있는 돈", 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(v2, K.short(left), 36, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.gauge(c, loan / maxf(1.0, float(d.get("cap", 0))), "jb_bar_red" if left <= 0 else "jb_bar_gold")
	K.kv(c, "이자율", "한 달 %.1f%%" % rate, K.ORANGE)
	K.text(c, "신용 700점부터 1.5%, 500점부터 2%, 그 밑은 3.5%예요. 월세를 제때 내면 신용이 올라요.", 27, K.DIM, "r", true)
	var b := K.row(c)
	K.btn(b, "빌리기", func(): _ask("borrow", "얼마를 빌릴까요?", left, "이자는 한 달 %.1f%%예요. 지금 한도는 %s예요." % [rate, K.won(left)], "빌리기"), "gold", true).disabled = left <= 0
	K.btn(b, "갚기", func(): _ask("repay", "얼마를 갚을까요?", minf(loan, free), "빚 %s · 쓸 수 있는 돈 %s" % [K.won(loan), K.won(free)], "갚기"), "blue", true).disabled = loan <= 0
	K.section(root, "예금", "한 달 +0.3%", K.GREEN)
	var b2 := K.row(root)
	K.btn(b2, "예금하기", func(): _ask("save", "얼마를 맡길까요?", free, "언제든 찾을 수 있어요.", "맡기기"), "blue", true).disabled = free <= 0
	K.btn(b2, "찾기", func(): _ask("take", "얼마를 찾을까요?", dep, "예금 %s" % K.won(dep), "찾기"), "dark", true).disabled = dep <= 0
	_margin()
	if float(d.get("worth", 0)) <= 0 and loan > 0:
		var x := K.card(root, "jb_card_red", 12)
		K.text(x, "개인회생", 38, K.WHITE, "k")
		K.text(x, "빚이 재산보다 많아요. 신청하면 빚이 사라지고 원룸에서 다시 시작해요. 현금과 예금은 0원, 신용은 200점이 되고 비상장 회사는 문을 닫아요.", 30, K.SOFT, "r", true)
		K.btn(x, "개인회생 신청", func():
			if await confirm("개인회생을 신청할까요?", "빚, 현금, 예금이 모두 사라지고 신용은 200점이 돼요. 비상장 회사는 문을 닫아요. 되돌릴 수 없어요.", "신청하기"):
				await act("bank", {"act": "bankrupt"}), "red", true)
	K.section(root, "거래 내역")
	var ls: Array = d.get("ledger", [])
	var lc := K.card(root, "jb_card", 12)
	if ls.is_empty():
		K.text(lc, "아직 거래가 없어요.", 30, K.DIM)
	for l in ls:
		var h := K.row(lc)
		K.cut(h, l["reason"], 30, K.SOFT)
		K.text(h, K.ago(int(l["ago"])), 26, K.DIM)
		var n := float(l["amount"])
		var t := K.text(h, ("+" if n > 0 else "") + K.won(n), 31, K.tone(n), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		t.custom_minimum_size = Vector2(260, 0)


func _margin() -> void:
	var hs: Array = g.holdings().filter(func(h): return int(h["loan"]) > 0 or int(h["short_qty"]) > 0)
	K.section(root, "내 신용·공매도", "%d건" % hs.size())
	if hs.is_empty():
		K.text(root, "빌린 돈으로 산 주식이나 공매도가 없어요.", 30, K.DIM, "r", true)
	for h in hs:
		var last := float(h["last"])
		if int(h["loan"]) > 0:
			var ln := float(h["loan"])
			var ratio := float(h["qty"]) * last * 100.0 / ln
			var c := K.card(root, "jb_card_red" if ratio < 130.0 else "jb_card", 10)
			var r := K.row(c)
			K.cut(r, "%s %s주 담보" % [h["name"], K.comma(h["qty"])], 34, K.WHITE, "b")
			K.text(r, "담보 비율 %d%%" % int(ratio), 32, K.ORANGE if ratio < 150.0 else K.GREEN, "b")
			K.gauge(c, ratio / 260.0, "jb_bar_red" if ratio < 130.0 else "jb_bar_gold")
			K.text(c, "빌린 돈 %s · 주가 %s원에서 130%%에 닿아요. 130%% 밑이면 12시간 뒤, 105%% 밑이면 바로 강제로 팔려요." % [K.short(ln), K.comma(ln * 1.3 / maxf(1, float(h["qty"])))], 27, K.DIM, "r", true)
			K.btn(c, "주식 화면에서 정리하기", go.bind("stock:" + str(h["id"])), "dark", true, 32, 100)
		if int(h["short_qty"]) > 0:
			var c := K.card(root, "jb_card_blue", 10)
			var r := K.row(c)
			K.cut(r, "%s 공매도 %s주" % [h["name"], K.comma(h["short_qty"])], 34, K.WHITE, "b")
			K.text(r, "되갚을 값 %s" % K.short(float(h["short_qty"]) * last), 31, K.SOFT, "b")
			K.text(c, "주가가 오르면 손해예요. 담보가 120%% 밑이면 12시간 뒤, 105%% 밑이면 바로 강제로 되사요.".replace("%%", "%"), 27, K.DIM, "r", true)
			K.btn(c, "주식 화면에서 되사기", go.bind("stock:" + str(h["id"])), "dark", true, 32, 100)
