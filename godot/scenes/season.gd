extends "res://ui/page.gd"
## 신도시 시즌: 7일 동안 땅 36칸을 두고 청약·경매·공사로 겨룬다

const T = preload("res://ui/trade_kit.gd")
const LV := ["", "prop_stall", "ind_retail", "prop_shop_blank", "ji_estate", "ji_home"]
const LV_N := ["빈 땅", "노점", "상가", "번듯한 건물", "주상복합", "랜드마크"]
const GR := ["", "외곽", "주택가", "대로변", "역 앞", "중심지"]

var pick := -1


func _init() -> void:
	view_name = "season"


func build(d: Dictionary) -> void:
	T.head(self, "신도시 시즌", "", "ind_build", "estate", "부동산")
	var c := K.card(root, "jb_card_gold", 8)
	var h := K.row(c)
	K.text(h, "시즌 %d" % int(d["id"]), 42, K.GOLD, "k")
	K.push(h)
	if d["done"]:
		K.text(h, "끝났어요. 곧 새 시즌이 열려요", 32, K.SOFT, "b")
	else:
		K.timer(h, int(d["left"]), 34, K.ORANGE, "%s 남음") if int(d["left"]) < 86400 else K.text(h, "%d일 %d시간 남음" % [int(d["left"]) / 86400, int(d["left"]) % 86400 / 3600], 34, K.ORANGE, "b")
		K.gauge(c, 1.0 - float(d["left"]) / float(d["span"]), "jb_bar_gold", 22)
		if d["next"] != null:
			K.timer(c, int(d["next"]), 30, K.SOFT, "다음 땅은 %s 뒤에 나와요")
	var ps := float(d["rent_ps"])
	if float(d["rent"]) >= 1.0 or ps > 0.0:
		var r := K.row(c)
		var v := K.col(r, 0)
		K.text(v, "쌓인 임대료 (12시간까지)", 28, K.DIM)
		K.ticker(v, float(d["rent"]), ps, 44, K.GOLD)
		K.btn(r, "거두기", func(): act("season", {"act": "take"}), "gold", false, 36, 108)
	var plots: Array = d["plots"]
	if not plots.is_empty():
		_map(plots)
	for p in plots:
		if int(p["id"]) == pick:
			_plot(d, p)
	var open := plots.filter(func(p): return p["state"] == "open" and int(p["id"]) != pick)
	if not open.is_empty():
		K.section(root, "지금 나온 땅", "%d칸" % open.size(), K.RED)
	for p in open:
		_row(p)
	K.section(root, "시즌 순위", "칸 등급과 건물 단계로 점수")
	var rk: Array = d["rank"]
	if rk.is_empty():
		T.empty(root, "아직 땅을 가진 사람이 없어요. 첫 번째가 되어 보세요.")
	else:
		var t := K.card(root, "jb_card", 10)
		for i in rk.size():
			var x: Dictionary = rk[i]
			var r := K.row(t, 14)
			K.text(r, "%d위" % (i + 1), 32, K.GOLD if i < 3 else K.DIM, "k").custom_minimum_size.x = 80
			K.cut(r, x["name"], 32, K.GOLD if x.get("me", false) else (K.BLUE if x["user"] else K.SOFT), "b")
			K.text(r, "%d점" % int(x["pts"]), 32, K.WHITE, "b")
			K.text(r, K.short(d["prizes"][mini(i, 3)]), 28, K.GREEN, "b", false, HORIZONTAL_ALIGNMENT_RIGHT).custom_minimum_size.x = 170
	K.text(root, "시즌이 끝나면 땅과 공사에 들인 돈의 75%와 순위 상금을 받아요. 건물을 올리면 들인 돈의 1.2%가 달마다 임대료로 쌓여요. 땅은 여섯 칸까지예요.", 28, K.DIM, "r", true)


func _map(plots: Array) -> void:
	var gr := K.grid(root, 6, 8)
	for p in plots:
		var id := int(p["id"])
		var st := str(p["state"])
		var art := "jb_card"
		if st == "open":
			art = "jb_card_red"
		elif st == "own":
			art = "jb_card_gold" if p["mine"] else ("jb_card_blue" if p["user"] else "jb_card_green")
		else:
			art = "jb_inset"
		var c := K.card_btn(gr, func():
			pick = -1 if pick == id else id
			redraw(), art, 0, Vector4(6, 8, 6, 10))
		(c.get_parent() as Control).custom_minimum_size = Vector2(0, 156)
		c.alignment = BoxContainer.ALIGNMENT_CENTER
		if pick == id:
			(c.get_parent() as Control).self_modulate = Color(1.5, 1.5, 1.5)
		if st == "own" and int(p["lv"]) > 0:
			K.icon(c, LV[int(p["lv"])], 92).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		elif st == "open":
			K.icon(c, "ji_gavel" if p["kind"] == "bid" else "ji_vote", 74).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		else:
			K.text(c, "%d" % int(p["spot"]), 34, K.WHITE if st == "own" else K.DIM, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
		if p["up"] != null:
			K.timer(c, int(p["up"]), 26, K.ORANGE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif st == "open":
			K.timer(c, int(p["left"]), 26, K.GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			K.text(c, GR[int(p["grade"])], 26, K.SOFT if st == "own" else K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	var h := K.row(root, 14)
	for x in [["내 땅", K.GOLD], ["유저", K.BLUE], ["개발사", K.GREEN], ["지금 나옴", K.RED]]:
		K.text(h, x[0], 27, x[1], "b")


func _plot(d: Dictionary, p: Dictionary) -> void:
	var st := str(p["state"])
	if st == "open":
		_row(p)
		return
	var c := K.card(root, "jb_card_gold" if p["mine"] else "jb_card", 12)
	var h := K.row(c, 18)
	if int(p["lv"]) > 0:
		T.thumb(h, LV[int(p["lv"])], 150)
	var v := K.col(h, 2)
	K.text(v, "%d번 땅 · %s" % [int(p["spot"]), GR[int(p["grade"])]], 36, K.WHITE, "b")
	if st == "wait":
		K.text(v, "%s로 나와요 · 기준값 %s" % ["청약" if p["kind"] == "sub" else "경매", K.short(p["price"])], 30, K.SOFT)
		K.text(v, "%s 뒤" % K.clock(int(p["opens"])) if int(p["opens"]) < 86400 else "%d일 %d시간 뒤" % [int(p["opens"]) / 86400, int(p["opens"]) % 86400 / 3600], 32, K.ORANGE, "b")
		return
	K.text(v, "주인 %s · %s" % [p["who"], LV_N[int(p["lv"])]], 30, K.SOFT)
	K.text(v, "%d점 · 초당 %.1f원" % [int(p["pts"]), float(p["ps"])], 30, K.GREEN, "b")
	if not p["mine"]:
		return
	if p["up"] != null:
		K.timer(c, int(p["up"]), 36, K.ORANGE, "공사 중, %s 남음")
	elif int(p["lv"]) < 5:
		K.btn(c, "%s 짓기 · %s · %d분" % [LV_N[int(p["lv"]) + 1], K.short(p["cost"]), (int(p["lv"]) + 1) * 10], func(): act("season", {"act": "build", "id": int(p["id"])}), "gold", true, 36, 112).disabled = float(d["free"]) < float(p["cost"])


func _row(p: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold" if p["mine"] or p["subbed"] else "jb_card", 10)
	var h := K.row(c, 16)
	K.icon(h, "ji_gavel" if p["kind"] == "bid" else "ji_vote", 84)
	var v := K.col(h, 0)
	K.text(v, "%d번 땅 · %s" % [int(p["spot"]), GR[int(p["grade"])]], 35, K.WHITE, "b")
	if p["kind"] == "bid":
		K.text(v, ("지금 %s %s" % [p["who"], K.short(p["top"])]) if p["top"] != null else "기준값 %s, 아직 입찰 없음" % K.short(p["price"]), 30, K.GOLD if p["mine"] else (K.BLUE if p["user"] else K.SOFT), "b")
	else:
		K.text(v, "분양가 %s · 신청 %d" % [K.short(p["price"]), int(p["bids"])], 30, K.SOFT, "b")
	K.timer(h, int(p["left"]), 38, K.RED)
	if p["kind"] == "bid":
		if p["mine"]:
			K.text(c, "내가 최고가예요", 31, K.GREEN, "b")
		else:
			var r := K.row(c, 10)
			var mn := int(p["min"])
			K.btn(r, "%s 부르기" % K.short(ceilf(mn / 10000.0) * 10000.0), _bid.bind(p, int(ceilf(mn / 10000.0)) * 10000), "gold", true, 34, 104)
			K.btn(r, "직접 부르기", func():
				var n := await T.ask_num(self, "%d번 땅 입찰" % int(p["spot"]), "부를 값(원)", int(ceilf(mn / 10000.0)) * 10000, "부르기", "%s부터 부를 수 있어요." % K.won(mn))
				if n > 0:
					_bid(p, n), "blue", true, 34, 104)
	else:
		var sb := K.btn(c, "청약했어요. 마감 때 추첨해요" if p["subbed"] else "%s 넣고 청약하기" % K.short(p["price"]), func(): act("season", {"act": "sub", "id": int(p["id"])}), "gold", true, 34, 104)
		sb.disabled = p["subbed"]


func _bid(p: Dictionary, n: int) -> void:
	await act("season", {"act": "bid", "id": int(p["id"]), "amt": n})
