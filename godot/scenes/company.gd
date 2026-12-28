extends "res://ui/page.gd"
## 내 회사: 운영, 직원, 상장, 지분. 회사가 없으면 창업 화면

const MONTH := 14400.0
const CUTS := [Color("f5c542"), Color("4f8dff"), Color("3ddc84"), Color("c792ea"), Color("ffb020"), Color("6b7690")]

var tab := "run"
var ind := ""
var firm_name := ""
var more := ""       # 운영 탭에서 펼친 칸: office, ind
var inds: Array = []
var s1 := "dev"
var s2 := "num"


func _init() -> void:
	view_name = "company"


func _extra_sig() -> String:
	return str(g.me().get("free", 0))


func build(d: Dictionary) -> void:
	if d.get("none", false):
		_found(d)
		return
	var f: Dictionary = d["firm"]
	var listed: bool = f.get("cid") != null
	K.title(root, "회사", "금고 " + K.short(f["vault"]), K.GOLD, "ji_company")
	var many: Array = d.get("my_firms", [])
	if many.size() > 1:
		K.chips(root, many.map(func(x): return [str(int(x["id"])), x["name"]]), str(int(f["id"])), func(i):
			if int(i) != int(f["id"]):
				act("firm", {"act": "switch", "id": int(i)}))
	K.tabs(root, [["run", "운영"], ["staff", "직원 %d" % int(f["staff"])], ["ipo", "상장"], ["stake", "지분"]], tab, func(t):
		tab = t
		scroll.scroll_vertical = 0
		redraw())
	var c := K.card(root, "jb_card", 14)
	var h := K.row(c)
	K.icon(h, "ind_" + str(f["ind"]), 84)
	var v := K.col(h, 0)
	K.cut(v, f["name"], 44, K.WHITE, "k")
	K.cut(v, "%s · %s · 창업 %d일" % [f["ind_name"], f["office_name"], int(f["days"])], 29, K.DIM)
	K.badge(h, "상장사" if listed else "비상장", 28)
	var net := float(f["rev"]) - float(f["cost"])
	var gr := K.grid(c, 3, 10)
	K.tile(gr, "지금 매출", "초당 " + K.won(f["rev"]), K.GOLD)
	K.tile(gr, "남는 돈", "초당 %s%s" % ["+" if net > 0 else "", K.won(net)], K.tone(net))
	var vc := K.card(gr, "jb_inset", 0, Vector4(10, 12, 10, 12))
	K.text(vc, "회사 금고", 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.ticker(vc, float(f["vault"]), net, 32).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	match tab:
		"run": _run(d, f, listed, net)
		"staff": _staff(d, f)
		"ipo": _ipo(d, f, listed)
		"stake": _stake(d, f, listed)


# ---------------------------------------------------------------- 운영

func _run(d: Dictionary, f: Dictionary, listed: bool, net: float) -> void:
	var q := K.row(root, 12)
	K.btn(q, "수주 입찰", go.bind("bids"), "gold", true, 36, 120)
	K.btn(q, "돈 넣기", _inject, "dark", true, 36, 120)
	K.btn(q, "배당", _dividend.bind(d, f), "dark", true, 36, 120)
	menu([["공급 계약", "supply", "ind_logistics"], ["지점", "branch", "ind_retail"], ["특허", "patent", "ji_ac_license"], ["인수·합병", "merge", "ji_st_sales"], ["노조", "union", "ji_scout"], ["스톡옵션", "option", "ji_contract"], ["자사주·증자", "capital", "ind_finance"], ["경영권 방어", "tender:" + str(f["cid"]) if listed else "tender", "ji_alert"]])
	var c := K.card(root, "jb_card", 8)
	var mult := float(f["demand"]) * float(f["equip_mult"]) * float(f["rep"])
	K.text(c, "매출이 나오는 길", 36, K.WHITE, "b")
	K.kv(c, "대표와 직원 능력 합", "%.1f" % float(f["power"]))
	if float(f["power"]) > 0.0 and mult > 0.0:
		K.kv(c, "능력 1점이 버는 돈", "초당 약 %.1f원" % (float(f["rev"]) / float(f["power"]) / mult))
	K.kv(c, "업종 수요", "x%.2f (%s)" % [float(f["demand"]), K.pct(f["demand"], f["demand_ref"])], K.tone(float(f["demand"]) - float(f["demand_ref"])))
	K.kv(c, "설비 %d단계" % int(f["equip"]), "x%.2f" % float(f["equip_mult"]))
	K.kv(c, "평판", "x%.2f" % float(f["rep"]), K.tone(float(f["rep"]) - 1.0))
	K.line(c)
	K.kv(c, "매출", "초당 +%s" % K.won(f["rev"]), K.GOLD)
	K.kv(c, "급여", "초당 -%s" % K.won(f["wage_ps"]), K.BLUE)
	K.kv(c, "사무실 임대료", "초당 -%s" % K.won(f["rent_ps"]), K.BLUE)
	K.line(c)
	K.kv(c, "이번 달 이익", K.short(f["month_net"]), K.tone(float(f["month_net"])))
	K.kv(c, "지난달 이익", K.short(f["last_net"]), K.tone(float(f["last_net"])))
	K.kv(c, "회사 가치", K.short(f["value"]))
	if net < 0:
		K.text(c, "금고가 비면 대표 지갑에서 나가요. 그래도 모자라면 직원이 떠나요.", 29, K.ORANGE, "r", true)
	# 설비
	var e := K.card(root, "jb_card", 0, Vector4(30, 20, 26, 24))
	var r := K.row(e, 16)
	K.icon(r, "ji_equip", 76)
	var v := K.col(r, 2)
	K.text(v, "설비 %d단계 / 30" % int(f["equip"]), 37, K.WHITE, "b")
	var top := int(f["equip"]) >= 30
	K.text(v, "최고 단계예요" if top else "올리면 매출 x%.2f → x%.2f" % [float(f["equip_mult"]), float(f["equip_mult"]) + 0.06], 29, K.GREEN)
	if not top:
		var b := K.btn(r, "%s 올리기" % K.short(f["equip_cost"]), func(): act("firm", {"act": "equip"}), "gold", false, 33, 104)
		b.disabled = float(f["vault"]) < float(f["equip_cost"])
	# 사무실
	_fold("office", "사무실 이전", "%s, 직원 %d / %d명" % [f["office_name"], int(f["staff"]), int(f["cap"])], "ji_company")
	if more == "office":
		var dep := 0.0
		for o in d["offices"]:
			if int(o["n"]) == int(f["office"]):
				dep = float(o["dep"])
		for o in d["offices"]:
			var here := int(o["n"]) == int(f["office"])
			var oc := K.card(root, "jb_card_gold" if here else "jb_inset", 0, Vector4(28, 16, 24, 20))
			var x := K.row(oc)
			_thumb(x, "office_%d" % int(o["n"]))
			var w := K.col(x, 2)
			K.text(w, "%s, %d명" % [o["name"], int(o["cap"])], 35, K.GOLD if here else K.WHITE, "b")
			K.text(w, "보증금 %s · 월 %s" % [K.short(o["dep"]), K.short(o["rent"])], 29, K.SOFT, "r", true)
			var need := float(o["dep"]) - dep
			var b := K.btn(x, "쓰는 중" if here else ("자리 부족" if int(o["cap"]) < int(f["staff"]) else ("금고 부족" if need > float(f["vault"]) else "이전")), _office.bind(o, need), "gold", false, 34, 100)
			b.custom_minimum_size.x = 190
			b.disabled = here or need > float(f["vault"]) or int(o["cap"]) < int(f["staff"])
	# 업종
	if not listed:
		_fold("ind", "업종 바꾸기", "금고에서 차리는 돈이 나가고 평판이 처음으로 돌아가요", "ji_demand")
		if more == "ind":
			if inds.is_empty():
				K.text(root, "불러오는 중", 30, K.DIM)
			var gr := K.grid(root, 3, 10)
			for i in inds:
				if i["id"] == f["ind"]:
					continue
				var b := K.card_btn(gr, _change.bind(i), "jb_inset", 0, Vector4(16, 14, 16, 18))
				K.icon(b, "ind_" + str(i["id"]), 84).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				K.cut(b, i["name"], 31, K.WHITE, "b", HORIZONTAL_ALIGNMENT_CENTER)
				K.text(b, K.short(i["setup"]), 28, K.GOLD if float(f["vault"]) >= float(i["setup"]) else K.DIM, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
				K.text(b, "수요 x%.2f" % float(i["demand"]), 27, K.tone(float(i["demand"]) - 1.0), "r", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.btn(root, "폐업하기", _close.bind(f), "red", true, 34, 104)


func _thumb(p: Node, n: String) -> void:
	var t := K.scene(p, n, "", 100)
	t.custom_minimum_size.x = 170
	t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _fold(id: String, head: String, sub: String, ic: String) -> void:
	var c := K.card_btn(root, func():
		more = "" if more == id else id
		if more == "ind" and inds.is_empty():
			_load_inds()
		redraw(), "jb_card", 0, Vector4(30, 20, 30, 24))
	var r := K.row(c, 16)
	K.icon(r, ic, 76)
	var v := K.col(r, 2)
	K.text(v, head, 37, K.WHITE, "b")
	K.text(v, sub, 29, K.DIM, "r", true)
	K.text(r, "▲" if more == id else "▼", 34, K.SOFT)


## 업종 목록은 시작 설정 화면의 값에만 있다
func _load_inds() -> void:
	var d: Dictionary = await g.rpc_call("gm_sync", {"p_token": g.token, "p_focus": "-", "p_full": false, "p_view": "setup", "p_arg": ""})
	if d.get("data") is Dictionary:
		inds = d["data"].get("inds", [])
		redraw()


func _amount(head: String, most: float, note: String) -> int:
	var a := await ask(head, [{"label": "금액(원)", "value": "", "type": "num", "max": 13}], "확인", "%s까지 돼요. %s" % [K.won(most), note])
	return int(a[0]) if a.size() == 1 else 0


func _inject() -> void:
	var n := await _amount("금고에 돈 넣기", float(g.me().get("free", 0)), "넣은 돈은 배당이나 폐업으로만 되찾아요.")
	if n > 0:
		await act("firm", {"act": "inject", "amount": n})


func _dividend(d: Dictionary, f: Dictionary) -> void:
	var pct := 0.0
	for s in d.get("stakes", []):
		if s["name"] == g.me().get("name"):
			pct = float(s["pct"])
	var n := await _amount("배당하기", float(f["vault"]), "지분대로 나눠요. 내 몫은 %.1f%%예요." % pct)
	if n > 0:
		await act("firm", {"act": "dividend", "amount": n})


func _office(o: Dictionary, need: float) -> void:
	var t := "금고에서 보증금 %s이 나가요." % K.short(need) if need > 0 else "보증금 %s이 금고로 돌아와요." % K.short(-need)
	if await confirm("%s 이전" % o["name"], "%s 임대료는 월 %s, 직원은 %d명까지예요." % [t, K.short(o["rent"]), int(o["cap"])], "이전하기"):
		if (await act("firm", {"act": "office", "n": int(o["n"])})).get("ok", false):
			more = ""
			redraw()


func _change(i: Dictionary) -> void:
	if await confirm("%s 업종으로 바꾸기" % i["name"], "금고에서 %s이 나가고 평판과 지원자가 초기화돼요. 직원 능력이 안 맞으면 매출이 떨어져요." % K.short(i["setup"]), "바꾸기"):
		if (await act("firm", {"act": "ind", "ind": i["id"]})).get("ok", false):
			more = ""
			redraw()


func _close(f: Dictionary) -> void:
	if await confirm("%s 폐업" % f["name"], "직원이 모두 나가고 회사가 사라져요. 금고와 보증금은 지분대로 나눠요. 되돌릴 수 없어요.", "폐업하기"):
		await act("firm", {"act": "close"})


# ---------------------------------------------------------------- 직원

func _staff(d: Dictionary, f: Dictionary) -> void:
	var ofs: Array = d.get("offers", [])
	if not ofs.is_empty():
		K.section(root, "협상 중", "%d건" % ofs.size())
		for o in ofs:
			var c := K.card_btn(root, go.bind("offer:%d" % int(o["id"])), "jb_card_gold" if o["mine"] else "jb_card", 0, Vector4(28, 16, 28, 20))
			var r := K.row(c)
			K.cut(r, o["name"], 36, K.WHITE, "b")
			K.text(r, "월 " + K.short(o["wage"]), 32, K.SOFT, "b")
			K.text(r, "답하기" if o["mine"] else "기다리는 중", 32, K.GOLD if o["mine"] else K.DIM, "b")
	var list: Array = d.get("staff", [])
	s1 = str(f["s1"])
	s2 = str(f["s2"])
	K.section(root, "우리 직원", "%d / %d명" % [list.size(), int(f["cap"])])
	if list.is_empty():
		K.text(root, "아직 혼자예요. 아래에서 사람을 뽑으세요.", 31, K.DIM)
	for s in list:
		_person(s)
	if list.size() >= int(f["cap"]):
		K.text(root, "자리가 꽉 찼어요. 운영에서 사무실을 넓히면 더 뽑을 수 있어요.", 29, K.ORANGE, "r", true)
	# 구인 공고
	var h := K.card(root, "jb_card", 0, Vector4(30, 20, 26, 24))
	var hr := K.row(h)
	var hv := K.col(hr, 2)
	K.text(hv, "구인 공고 (유저가 봐요)", 28, K.DIM)
	K.text(hv, str(f["hiring"]) if f.get("hiring") != null else "아직 공고가 없어요", 33, K.WHITE, "b", true)
	K.btn(hr, "고치기", _hiring.bind(f), "dark", false, 33, 100)
	# NPC 지원자
	var apps: Array = d["apps"] if d.get("apps") is Array else []
	K.section(root, "지원자", "%d명" % apps.size())
	for i in apps.size():
		var a: Dictionary = apps[i]
		var c := K.card(root, "jb_card", 0, Vector4(28, 18, 24, 22))
		var r := K.row(c)
		K.portrait(r, K.face(a["stats"]))
		var v := K.col(r, 2)
		var n := K.row(v, 12)
		K.text(n, a["name"], 36, K.WHITE, "b")
		K.text(n, a["trait"], 28, K.DIM)
		K.text(v, "%s %d, %s %d · 능력 %.1f" % [K.STATS[f["s1"]], int(a["stats"].get(f["s1"], 0)), K.STATS[f["s2"]], int(a["stats"].get(f["s2"], 0)), float(a["power"])], 29, K.GREEN)
		K.text(r, "월 " + K.short(a["wage"]), 32, K.WHITE, "b")
		var b := K.btn(r, "뽑기", func(): act("firm", {"act": "hire", "n": i}), "gold", false, 34, 100)
		b.disabled = list.size() >= int(f["cap"])
	var free: bool = d.get("apps_free", false) == true
	K.btn(root, "지원자 받기 (이번 달 무료)" if free else "지원자 다시 받기 (공고비 10만원)", func(): act("firm", {"act": "apps"}), "gold" if free else "dark", true, 35, 110)
	# 스카우트
	var seek: Array = d.get("seekers", [])
	K.section(root, "스카우트할 유저", "다른 회사 직원도 돼요")
	if seek.is_empty():
		K.text(root, "지금은 데려올 수 있는 유저가 없어요.", 31, K.DIM)
	for p in seek:
		var c := K.card(root, "jb_card", 0, Vector4(28, 18, 24, 22))
		var r := K.row(c)
		K.portrait(r, "ch_worker_sit")
		var v := K.col(r, 2)
		var n := K.row(v, 12)
		K.text(n, p["name"], 36, K.WHITE, "b")
		K.text(n, "접속 중" if p.get("online", false) == true else "자리 비움", 28, K.GREEN if p.get("online", false) == true else K.DIM)
		K.cut(v, str(p["job"]), 29, K.DIM)
		var w := K.col(r, 0)
		w.size_flags_horizontal = Control.SIZE_SHRINK_END
		K.text(w, "궁합 %d%%" % int(p["fit"]), 32, K.GREEN if int(p["fit"]) >= 80 else K.GOLD, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(w, "능력 %.1f" % float(p["power"]), 28, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
		var busy := ofs.any(func(o): return o["name"] == p["name"])
		K.btn(r, "협상 중" if busy else "제안", _scout.bind(str(p["name"]), f, float(p["power"])), "blue", false, 34, 100).disabled = busy
	K.btn(root, "이름으로 제안하기", _scout.bind("", f, 0.0), "dark", true, 34, 104)


func _person(s: Dictionary) -> void:
	var gain := float(s["makes"]) - float(s["costs"])
	var c := K.card(root, "jb_card", 10, Vector4(28, 18, 24, 22))
	var r := K.row(c)
	K.portrait(r, "ch_worker_sit" if s["user"] else K.face({s1: 2, s2: 1} if int(s["id"]) % 3 > 0 else {s2: 1}))
	var v := K.col(r, 2)
	var n := K.row(v, 12)
	K.text(n, s["name"], 38, K.WHITE, "b")
	K.text(n, str(s["title"]), 29, K.SOFT)
	if s["user"]:
		K.text(n, "유저, 접속 중" if s.get("online", false) == true else "유저", 28, K.GREEN, "b")
	var t := "능력 %.1f · 이번 달 운 x%.2f" % [float(s["power"]), float(s["luck"])]
	if s.get("ends_in") != null:
		t += " · 계약 %d달 남음" % int(s["ends_in"])
	elif s.get("trait") != null:
		t += " · " + str(s["trait"])
	K.text(v, t, 28, K.DIM, "r", true)
	if int(s.get("slack", 0)) > 0:
		K.btn(r, "딴짓 잡기 %d" % int(s["slack"]), func(): act("work", {"act": "catch", "id": int(s["id"])}), "red", false, 34, 104)
	elif s["user"] and s.get("need") != null and int(s.get("pts", 0)) >= int(s["need"]):
		K.btn(r, "승진", func(): act("work", {"act": "promote", "id": int(s["id"])}), "gold", false, 34, 104)
	K.btn(r, "해고", _fire.bind(s), "dark", false, 32, 92)
	var gr := K.grid(c, 3, 10)
	K.tile(gr, "버는 돈", "초당 +%s" % K.won(s["makes"]), K.GOLD, 31)
	K.tile(gr, "나가는 돈", "초당 -%s" % K.won(s["costs"]), K.BLUE, 31)
	K.tile(gr, "남기는 돈", "초당 %s%s" % ["+" if gain > 0 else "", K.won(gain)], K.tone(gain), 31)
	K.text(c, "월 %s + 성과급 %d%%%s" % [K.short(s["wage"]), int(s["bonus"]), " · 승진 점수 %d / %d" % [int(s["pts"]), int(s["need"])] if s["user"] and s.get("need") != null else ""], 28, K.DIM)


func _fire(s: Dictionary) -> void:
	if await confirm("%s 해고" % s["name"], "금고에서 퇴직금 %s이 나가요. 되돌릴 수 없어요." % K.short(float(s["wage"]) / 2.0), "해고하기"):
		await act("firm", {"act": "fire", "id": int(s["id"])})


func _hiring(f: Dictionary) -> void:
	var a := await ask("구인 공고", [{"label": "40자까지. 비우면 공고를 내려요", "value": str(f["hiring"]) if f.get("hiring") != null else "", "max": 40}], "올리기")
	if a.size() == 1:
		await act("firm", {"act": "hiring", "text": a[0]})


func _scout(who: String, f: Dictionary, power: float) -> void:
	var fair := 1800000.0
	var per := float(f["power"]) * float(f["demand"]) * float(f["equip_mult"]) * float(f["rep"])
	if power > 0.0 and per > 0.0:  # 이 사람이 한 달에 벌어 줄 돈의 절반쯤
		fair = maxf(500000.0, roundf(power * float(f["rev"]) / per * MONTH * 0.5 / 10000.0) * 10000.0)
	var fields := [{"label": "월 기본급(원)", "value": str(int(fair)), "type": "num", "max": 10}, {"label": "성과급(%)", "value": "20", "type": "num", "max": 2}, {"label": "주식(월 몇 주)", "value": "0", "type": "num", "max": 3}, {"label": "계약 기간(달)", "value": "3", "type": "num", "max": 2}]
	if who == "":
		fields.push_front({"label": "유저 이름", "value": "", "max": 12})
	var a := await ask("%s 스카우트" % who if who != "" else "스카우트 제안", fields, "제안 보내기", "직급과 위약금은 협상하면서 정해요.")
	if a.size() != fields.size():
		return
	if who == "":
		who = a[0]
		a.remove_at(0)
	var r := await act("offer", {"to": who, "terms": {"wage": int(a[0]), "bonus": int(a[1]), "stock": int(a[2]), "title": 1, "months": int(a[3]), "fee": 500000}})
	if r.get("ok", false) and r.get("offer") != null:
		go("offer:%d" % int(r["offer"]))


# ---------------------------------------------------------------- 상장

func _ipo(d: Dictionary, f: Dictionary, listed: bool) -> void:
	if listed:
		var c := K.card(root, "jb_card_gold", 12)
		K.text(c, "낭만거래소 상장사", 42, K.GOLD, "k")
		K.text(c, "누구나 우리 주식을 사고 공매도할 수 있어요. 실제 매출이 주가를 끌고 가요.", 31, K.SOFT, "r", true)
		K.btn(c, "주가 보러 가기", go.bind("stock:" + str(f["cid"])), "gold", true)
		return
	var ip: Variant = d.get("ipo")
	if ip is Dictionary:
		var c := K.card(root, "jb_card_gold", 12)
		var h := K.row(c)
		K.text(h, "공모주 청약 중", 42, K.GOLD, "k")
		K.push(h)
		K.timer(h, int(ip["left"]), 42, K.RED)
		var rate := float(ip["subs"]) / maxf(1.0, float(ip["shares"]) * 0.6)
		var gr := K.grid(c, 3, 10)
		K.tile(gr, "공모가", K.won(ip["price"]))
		K.tile(gr, "내놓은 주식", K.comma(ip["shares"]) + "주")
		K.tile(gr, "유저 청약", K.comma(ip["subs"]) + "주", K.GREEN)
		K.gauge(c, rate, "jb_bar_gold", 30)
		K.text(c, "유저 몫은 60%%이고 지금 %.0f%% 찼어요. 끝나면 바로 상장하고 판 돈의 97%%가 금고로 들어와요." % (rate * 100.0), 30, K.SOFT, "r", true)
		return
	var months := int(f["good_months"])
	var conds := [["석 달 연속 흑자", months >= 3, "%d / 3달" % months, months / 3.0],
		["회사 금고 500만원 이상", float(f["vault"]) >= 5000000.0, "%s / 500만원" % K.short(f["vault"]), float(f["vault"]) / 5000000.0],
		["직원 3명 이상", int(f["staff"]) >= 3, "%d / 3명" % int(f["staff"]), int(f["staff"]) / 3.0]]
	var lack := 0
	var c := K.card(root, "jb_card", 12)
	K.text(c, "상장 준비", 38, K.WHITE, "b")
	for x in conds:
		if not x[1]:
			lack += 1
		K.kv(c, x[0], "달성" if x[1] else x[2], K.GREEN if x[1] else K.ORANGE, 33)
		K.gauge(c, x[3], "jb_bar_green" if x[1] else "jb_bar_gold", 22)
	K.text(c, "상장하면 3분 동안 공모주 청약이 열려요. 전체 주식의 4분의 1이 새로 나가서 내 지분이 줄고, 폐업과 업종 바꾸기를 못 해요.", 30, K.SOFT, "r", true)
	var b := K.btn(c, "상장 신청" if lack == 0 else "상장 신청 (조건 %d개 남음)" % lack, func():
		if await confirm("상장 신청", "새 주식을 팔아 금고를 채워요. 내 지분은 줄어요. 한번 상장하면 되돌릴 수 없어요.", "상장 신청"):
			await act("ipo"), "gold", true, 38, 120)
	b.disabled = lack > 0


# ---------------------------------------------------------------- 지분

func _stake(d: Dictionary, f: Dictionary, listed: bool) -> void:
	var c := K.card(root, "jb_card", 14)
	var st: Array = d["stakes"] if d.get("stakes") is Array else []
	K.text(c, "지분", 38, K.WHITE, "b")
	var bar := K.row(c, 4)
	var sum := 0.0
	var rows := []
	for i in st.size():
		rows.append([st[i]["name"], float(st[i]["pct"]), CUTS[mini(i, 4)], K.comma(st[i]["qty"]) + "주"])
		sum += float(st[i]["pct"])
	if sum < 99.5:
		rows.append(["그 외", 100.0 - sum, CUTS[5], ""])
	for x in rows:
		var b := ColorRect.new()
		b.color = x[2]
		b.custom_minimum_size = Vector2(4, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = maxf(0.1, x[1])
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(b)
	for x in rows:
		var r := K.row(c)
		K.text(r, "%.1f%%" % x[1], 34, x[2], "k").custom_minimum_size = Vector2(150, 0)
		K.cut(r, x[0] + (" (나, 대표)" if x[0] == g.me().get("name") else ""), 33, K.WHITE, "b")
		K.text(r, x[3], 31, K.DIM)
	if listed:
		K.text(root, "다른 사람이 주식을 모아 해임안을 통과시키면 대표 자리를 뺏겨요.", 30, K.ORANGE, "r", true)
		var r := K.row(root, 12)
		K.btn(r, "주주총회", go.bind("meeting:" + str(f["cid"])), "gold", true)
		K.btn(r, "주식 더 사기", go.bind("stock:" + str(f["cid"])), "dark", true)
	else:
		K.text(root, "직원에게 주식을 주기로 계약하면 달마다 새 주식이 나가고 내 지분이 줄어요. 주주총회는 상장한 뒤부터 열 수 있어요.", 30, K.SOFT, "r", true)
		K.btn(root, "다른 회사 주주총회 보기", go.bind("meeting"), "dark", true, 34, 110)


# ---------------------------------------------------------------- 창업

func _found(d: Dictionary) -> void:
	K.title(root, "내 회사 차리기", "가진 돈 " + K.short(g.me().get("free", 0)), K.GOLD)
	K.text(root, "업종마다 차리는 돈이 달라요. 다니는 회사가 있으면 먼저 사표를 내야 해요.", 30, K.SOFT, "r", true)
	var c := K.card_btn(root, _name, "jb_inset", 2)
	K.text(c, "회사 이름", 28, K.DIM)
	K.text(c, firm_name if firm_name != "" else "눌러서 정하기", 42, K.WHITE if firm_name != "" else K.GOLD, "b")
	var list: Array = d["inds"] if d.get("inds") is Array else []
	K.section(root, "업종 %d개" % list.size(), "숫자는 내 능력치와의 궁합")
	var gr := K.grid(root, 3, 10)
	var cur := {}
	for i in list:
		var on: bool = i["id"] == ind
		if on:
			cur = i
		var fit := int(i["fit"])
		var b := K.card_btn(gr, func():
			ind = i["id"]
			redraw(), "jb_card_gold" if on else "jb_card", 0, Vector4(14, 14, 14, 18))
		var ic := K.icon(b, "ind_" + str(i["id"]), 84)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.cut(b, i["name"], 31, K.WHITE, "b", HORIZONTAL_ALIGNMENT_CENTER)
		K.text(b, "%d%%" % fit, 32, K.GREEN if fit >= 80 else (K.GOLD if fit >= 50 else K.DIM), "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		K.text(b, K.short(i["setup"]), 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
	K.gap(foot, 10)
	var r := K.row(foot, 14)
	K.btn(r, "취직하기", go.bind("jobs"), "dark", true, 36, 130).size_flags_stretch_ratio = 0.5
	var poor := not cur.is_empty() and float(g.me().get("free", 0)) < float(cur["setup"])
	var b := K.btn(r, "업종을 골라 주세요" if cur.is_empty() else ("%s이 필요해요" % K.short(cur["setup"]) if poor else ("회사 이름 정하기" if firm_name == "" else "%s에 창업" % K.short(cur["setup"]))), _open.bind(cur), "gold", true, 40, 130)
	b.disabled = cur.is_empty() or poor
	K.gap(foot, 24)


func _name() -> void:
	var a := await ask("회사 이름", [{"label": "한글, 영문, 숫자 2~12자", "value": firm_name, "max": 12}])
	if a.size() == 1:
		firm_name = a[0]
		redraw()


func _open(i: Dictionary) -> void:
	if firm_name == "":
		_name()
	elif await confirm("%s 창업" % firm_name, "%s 회사를 차려요. 내 돈 %s이 나가요." % [i["name"], K.short(i["setup"])], "창업하기"):
		await act("found", {"firm": firm_name, "ind": i["id"]})
