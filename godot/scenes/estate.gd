extends "res://ui/page.gd"
## 부동산: 법원 경매와 폐창고(유저끼리 실시간), 내 건물 임대, 이사

var arg := "":
	set(v):
		arg = v
		if v == "mine":
			tab = "mine"
var tab := "bid"
var more := {}  # 경매 번호 -> 내가 부르려는 돈
var pct := {}   # 건물 번호 -> 바꾸려는 월세 %


func _init() -> void:
	view_name = "estate"


func build(d: Dictionary) -> void:
	var mine: Array = d.get("mine", [])
	var sum := 0.0
	for b in mine:
		sum += float(b["value"])
	K.title(root, "부동산", "내 건물 %d채 · %s" % [mine.size(), K.short(sum)] if not mine.is_empty() else "", K.SOFT, "ji_estate")
	K.tabs(root, [["bid", "경매"], ["mine", "내 건물"], ["move", "이사"]], tab, func(id):
		if id == "move":
			go("life")
		else:
			tab = id
			redraw())
	var gr := K.grid(root, 4, 10)
	for a in d.get("areas", []):
		var v := float(a["pct"])
		K.tile(gr, a["name"], ("+" if v > 0 else "") + "%.2f%%" % v, K.tone(v))
	menu([["상권 지도", "map", "ind_realtor"], ["신도시 시즌", "season", "ind_build"], ["도시 사건", "city", "ji_alert"]], 3)
	if tab == "mine":
		_mine(mine)
	else:
		_auctions(d.get("auctions", []))


# ---------------------------------------------------------------- 경매

func _auctions(all: Array) -> void:
	all = all.duplicate()
	all.sort_custom(func(x, y): return int(x["id"]) < int(y["id"]))  # 새 경매가 위로 끼어들어 엉뚱한 단추가 눌리지 않게 나온 순서로 둔다
	var court := all.filter(func(a): return a["kind"] == "court")
	var store := all.filter(func(a): return a["kind"] == "storage")
	var jc := K.row(root)
	K.portrait(jc, "ch_npc_judge", 130)
	var jv := K.col(jc, 0)
	K.text(jv, "법원 경매 (유저끼리 실시간)", 38, K.WHITE, "b")
	K.text(jv, "진행 %d건. 마감 때 가장 높게 부른 사람이 가져가요." % court.size(), 29, K.DIM, "r", true)
	if court.is_empty():
		K.text(root, "지금은 나온 건물이 없어요. 곧 새 경매가 열려요.", 31, K.DIM, "r", true)
	for a in court:
		_court(a)
	K.section(root, "폐창고 경매", "진행 %d건" % store.size())
	if store.is_empty():
		K.text(root, "지금은 나온 창고가 없어요. 곧 새 경매가 열려요.", 31, K.DIM, "r", true)
	for a in store:
		_storage(a)


## 한 달에 들어오는 월세. 서버 estate_tick과 같은 식(시세의 0.6%, 방이 셋보다 적으면 그만큼 많이)
func _rent(value: float, units: int, p: float, rooms: float) -> float:
	return value * 0.006 * p / 100.0 / minf(units, 3) * 3.0 * rooms / units


func _top_line(c: Node, a: Dictionary) -> void:
	if a.get("top") == null:
		K.kv(c, "시작가", K.short(a["start"]) + " · 아직 입찰 없음", K.WHITE)
	else:
		K.kv(c, "지금 최고가", "%s · %s" % [K.short(a["top"]), "나" if a["mine"] else str(a.get("by"))], K.GREEN if a["mine"] else K.GOLD, 34)
	var me := str(g.me().get("name", ""))
	if not a["mine"]:
		for l in a.get("log", []):
			if str(l["who"]) == me:
				K.kv(c, "내 입찰", K.short(l["amt"]) + " (밀림)", K.BLUE)
				break
	var log: Array = a.get("log", [])
	if not log.is_empty():
		var r := K.row(c, 8)
		for l in log.slice(0, 3):
			K.badge(r, "%s %s" % [l["who"], K.short(l["amt"]).trim_suffix("원")], 26, K.WHITE, "jb_badge_dark")
		if int(a["bids"]) > 3:
			K.text(r, "입찰 %d번" % int(a["bids"]), 26, K.DIM)


func _head(c: Node, a: Dictionary, sub: String) -> void:
	var r := K.row(c)
	var v := K.col(r, 0)
	K.text(v, sub, 27, K.DIM)
	K.cut(v, a["title"], 38, K.WHITE, "b")
	K.timer(r, int(a["left"]), 40, K.RED if int(a["left"]) < 30 else K.ORANGE)


func _court(a: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold" if a["mine"] else "jb_card", 8)
	var units := int(a.get("units", 1))
	_head(c, a, "%s · 방 %d개" % [a.get("area", ""), units])
	K.kv(c, "감정가", K.short(a["value"]))
	K.kv(c, "다 차면 월세", "달마다 약 %s" % K.short(_rent(float(a["value"]), units, 100, units)))
	_top_line(c, a)
	_bid(c, a)


func _storage(a: Dictionary) -> void:
	var c := K.card(root, "jb_card_gold" if a["mine"] else "jb_card", 8)
	_head(c, a, "폐창고 · 입찰 %d번" % int(a["bids"]))
	var seen: Dictionary = a["seen"]
	K.kv(c, "보이는 물건", "%s %s" % [seen["n"], K.short(seen["v"])])
	var pk: Variant = a.get("peek")
	if pk is Dictionary:
		K.kv(c, "손전등으로 본 물건", "%s %s" % [pk["n"], K.short(pk["v"])], K.GREEN)
	var hidden := int(a["items"]) - (2 if pk is Dictionary else 1)
	var r := K.row(c)
	K.text(r, "안 보이는 물건 %d개\n감정사 추정 %s ~ %s" % [hidden, K.short(a["lo"]), K.short(a["hi"])], 29, K.SOFT, "r", true)
	if not pk is Dictionary:
		K.btn(r, "손전등 비추기", func(): await act("estate", {"act": "peek", "id": int(a["id"])}), "dark", false, 31, 96)
	_top_line(c, a)
	_bid(c, a)


func _bid(c: Node, a: Dictionary) -> void:
	if a["mine"]:
		K.text(c, "지금 내가 최고가예요. 이대로 끝나면 낙찰돼요.", 30, K.GREEN, "b", true)
		return
	var id := int(a["id"])
	var low := int(a["min"])
	var now := maxi(low, int(more.get(id, 0)))
	var step := 10000
	for s in [50000, 100000, 500000, 1000000]:
		if low >= s * 50:
			step = s
	var r := K.row(c, 10)
	for s in [step, step * 4]:
		K.btn(r, "+%d만" % (s / 10000), func():
			more[id] = now + s
			redraw(), "dark", true, 32, 112).size_flags_stretch_ratio = 0.6
	K.btn(r, "직접", func():
		var v := await ask("입찰 금액", [{"label": "%s원부터" % K.comma(low), "value": str(now), "type": "num"}], "정하기", "정한 뒤 입찰 단추를 눌러야 불러져요.")
		if v.size() == 1:
			more[id] = int(v[0])
			redraw(), "dark", true, 32, 112).size_flags_stretch_ratio = 0.6
	var short_of := float(g.me().get("free", 0)) < now
	var b := K.btn(r, "%s 입찰" % K.short(now), func():
		var x: Dictionary = await act("estate", {"act": "bid", "id": id, "amount": now})
		if bool(x.get("ok", false)):
			more.erase(id), "red", true, 34, 112)
	b.size_flags_stretch_ratio = 1.5
	b.disabled = short_of
	if short_of:
		K.text(c, "현금이 모자라요. 쓸 수 있는 돈 %s" % K.short(maxf(0, float(g.me().get("free", 0)))), 27, K.ORANGE)
	elif now > low:
		K.text(c, "최소 입찰 %s" % K.short(low), 27, K.DIM)


# ---------------------------------------------------------------- 내 건물

func _mine(list: Array) -> void:
	K.section(root, "내 건물", "월세는 달마다 들어와요")
	if list.is_empty():
		K.text(root, "아직 건물이 없어요. 경매에서 낙찰받으면 여기에 들어와요.", 31, K.DIM, "r", true)
	for b in list:
		_building(b)


func _building(b: Dictionary) -> void:
	var id := int(b["id"])
	var units := int(b["units"])
	var npc := int(b["npc"])
	var ten: Array = b.get("tenants", [])
	var full := npc + ten.size()
	var value := float(b["value"])
	var c := K.card(root, "jb_card", 12)
	var r := K.row(c)
	K.cut(r, b["name"], 38, K.WHITE, "b")
	K.text(r, "임대 중 %d / %d" % [full, units], 31, K.GREEN if full > 0 else K.DIM, "b")
	var bought := float(b["bought"]) if b.get("bought") != null else 0.0
	var r2 := K.row(c)
	K.text(r2, "산 값 %s → 지금 %s" % [K.short(bought), K.short(value)], 29, K.SOFT)
	K.text(r2, "(%s)" % K.pct(value, bought), 29, K.tone(value - bought), "b")
	var gr := K.grid(c, 2, 10)
	for t in ten:
		var x := K.card(gr, "jb_inset", 4, Vector4(22, 14, 22, 18))
		K.text(x, "유저 세입자", 26, K.DIM)
		K.cut(x, t["name"], 34, K.WHITE, "b")
		if int(t["miss"]) > 0:
			K.text(x, "월세 %d번 밀림" % int(t["miss"]), 27, K.ORANGE, "b")
		var h := K.row(x, 8)
		K.btn(h, "메시지", go.bind("dm:" + str(t["name"])), "dark", true, 28, 92)
		K.btn(h, "내보내기", func():
			if await confirm("%s 님을 내보낼까요?" % t["name"], "바로 방이 비고, 상대에게 알림이 가요.", "내보내기"):
				await act("estate", {"act": "evict", "id": id, "name": t["name"]}), "dark", true, 28, 92)
	var one := _rent(value, units, float(b["pct"]), 1)
	if npc > 0:
		K.tile(gr, "일반 세입자 %d집" % npc, "한 달 약 +%s" % K.short(one * npc), K.RED, 31)
	if units > full:
		K.tile(gr, "빈 방 %d개" % (units - full), "다음 달에 찰 수 있어요" if int(b["pct"]) <= 130 else "월세가 비싸요", K.DIM, 29)
	K.line(c)
	var want := int(pct.get(id, int(b["pct"])))
	var r3 := K.row(c)
	var v := K.col(r3, 0)
	K.text(v, "월세 비율", 32, K.WHITE, "b")
	K.text(v, "비쌀수록 빈 방이 덜 차요", 26, K.DIM)
	K.stepper(r3, want, 50, 200, 10, func(n): return "%d%%" % int(n), func(n):
		pct[id] = int(n)
		redraw())
	var r4 := K.row(c)
	var ok := K.btn(r4, "월세 %d%%로 정하기" % want if want != int(b["pct"]) else "지금 %d%%" % want, func():
		await act("estate", {"act": "pct", "id": id, "pct": want})
		pct.erase(id)
		redraw(), "gold", true, 33)
	ok.disabled = want == int(b["pct"])
	K.btn(r4, "팔기 (수수료 4%)", func():
		if await confirm("%s 팔기" % b["name"], "수수료를 빼고 약 %s을 받아요. 세입자도 모두 나가고, 되돌릴 수 없어요." % K.short(value * 0.96), "팔기"):
			await act("estate", {"act": "sell", "id": id}), "dark", true, 33)
