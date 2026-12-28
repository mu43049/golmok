extends "res://ui/page.gd"
## 수주 입찰: 가격이 낮아질수록 이기는 역경매. 우리 업종 일감이 위에 온다


func _init() -> void:
	view_name = "bids"


func build(d: Dictionary) -> void:
	var top := K.row(root)
	K.btn(top, "← 회사", go.bind("company"), "dark", false, 31, 92)
	K.push(top)
	K.text(top, "우리 능력 합 %.1f" % float(d.get("power", 0)), 32, K.GREEN, "b")
	K.title(root, "수주 입찰", "", K.SOFT, "ji_bid")
	K.text(root, "가장 낮게 부른 회사가 따는 역경매예요. 일을 잘 끝내면 재료비 30%를 뺀 돈이 금고로 들어와요.", 30, K.SOFT, "r", true)
	var ours: Array = []
	var rest: Array = []
	for x in d.get("list", []):
		(ours if x["ok"] == true else rest).append(x)
	var work: Array = d.get("work", [])
	if d.get("ind") == null:
		K.text(root, "회사가 있어야 입찰할 수 있어요.", 34, K.ORANGE, "b")
		K.btn(root, "창업하기", go.bind("company:found"), "gold", true)
	else:
		var hold := work.size() + ours.filter(func(x): return x["mine"] == true).size()
		K.section(root, "우리 업종 일감", "맡은 일 %d / 3" % hold)
		if ours.is_empty():
			K.text(root, "지금은 우리 업종 일감이 없어요. 새 일감이 곧 나와요.", 31, K.DIM, "r", true)
		for x in ours:
			_job(x, hold >= 3)
	if not work.is_empty():
		K.section(root, "진행 중인 일감")
		for x in work:
			var c := K.card(root, "jb_card_green", 8)
			var r := K.row(c)
			K.cut(r, "%s %s" % [x["client"], x["title"]], 36, K.WHITE, "b")
			K.timer(r, int(x["left"]), 36, K.GREEN)
			K.gauge(c, 1.0 - int(x["left"]) / 600.0, "jb_bar_green", 22)
			K.kv(c, "성공 확률 %d%%" % int(x["chance"]), "성공하면 +" + K.short(float(x["price"]) * 0.7), K.GOLD, 30)
	if not rest.is_empty():
		K.section(root, "다른 업종 일감", "구경만 할 수 있어요")
		for x in rest:
			var c := K.card(root, "jb_inset", 0, Vector4(28, 14, 28, 18))
			var r := K.row(c)
			K.icon(r, "ind_" + str(x["ind"]), 64)
			var v := K.col(r, 0)
			K.cut(v, "%s %s" % [x["client"], x["title"]], 32, K.SOFT, "b")
			K.cut(v, "%s · %s" % [x["ind_name"], "%s %s" % [x["by"], K.short(x["price"])] if x.get("price") != null else "예산 %s, 첫 입찰 전" % K.short(x["budget"])], 28, K.DIM)
			K.timer(r, int(x["left"]), 31, K.DIM)


func _job(x: Dictionary, full: bool) -> void:
	var mine: bool = x["mine"] == true
	var has: bool = x.get("price") != null
	var now := float(x["price"]) if has else float(x["budget"])
	var c := K.card(root, "jb_card_gold" if mine else "jb_card", 12)
	var h := K.row(c)
	K.cut(h, "%s %s" % [x["client"], x["title"]], 40, K.WHITE, "k")
	K.timer(h, int(x["left"]), 42, K.RED)
	var p := K.row(c)
	var v := K.col(p, 0)
	K.text(v, "지금 최저가" if has else "예산 (첫 입찰을 기다려요)", 28, K.DIM)
	K.text(v, K.short(now), 52, K.GOLD, "k")
	var w := K.col(p, 0)
	K.text(w, "부른 곳, 입찰 %d번" % int(x["bids"]), 28, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(w, "우리 회사" if mine else (str(x["by"]) if x.get("by") != null else "아직 없음"), 38, K.GREEN if mine else K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	var gr := K.grid(c, 3, 10)
	var ch := int(x["chance"]) if x.get("chance") != null else 0
	K.tile(gr, "성공 확률", "%d%%" % ch, K.GREEN if ch >= 80 else (K.GOLD if ch >= 55 else K.RED))
	K.tile(gr, "필요 능력", "%.1f" % float(x["need"]))
	K.tile(gr, "예산", K.short(x["budget"]))
	K.kv(c, "이 가격에 따면 받는 돈", K.short(now * 0.7), K.GOLD, 30)
	if mine:
		K.text(c, "지금 우리가 가장 낮아요. 마감까지 지키면 우리 일이에요.", 31, K.GREEN, "b", true)
		return
	if full:
		K.text(c, "일감은 한 번에 세 개까지예요. 하나가 끝나면 다시 부를 수 있어요.", 30, K.ORANGE, "b", true)
		return
	var low := ceilf(float(x["budget"]) * 0.3)
	var r := K.row(c, 12)
	for cut in [5, 10]:
		var to := floorf(now * (100 - cut) / 1000000.0) * 10000.0
		var b := K.btn(r, "%d%% 깎기\n%s" % [cut, K.short(to)], func(): act("bid", {"id": int(x["id"]), "price": int(to)}), "blue" if cut == 5 else "red", true, 32, 124)
		b.disabled = to < low
	K.btn(r, "직접 입력", _type.bind(x, now, low, has), "dark", true, 32, 124)


func _type(x: Dictionary, now: float, low: float, has: bool) -> void:
	var hi := floorf(now * 0.98) if has else now
	var a := await ask("%s %s" % [x["client"], x["title"]], [{"label": "부를 가격(원)", "value": str(int(floorf(now * 0.95 / 10000.0) * 10000.0)), "type": "num", "max": 11}], "입찰", "%s부터 %s까지 부를 수 있어요. 받는 돈은 여기서 재료비 30%%를 뺀 금액이에요." % [K.short(low), K.short(hi)])
	if a.size() == 1:
		await act("bid", {"id": int(x["id"]), "price": int(a[0])})
