extends "res://ui/page.gd"
## 홈: 내 사무실(사장) 또는 내 자리(월급쟁이), 초당 버는 돈, 지금 벌어지는 일, 내 종목

const EV := {"offer": ["협상", K.GOLD, "ji_contract"], "bid": ["수주 입찰", K.GREEN, "ji_bid"], "vote": ["주주총회", K.BLUE, "ji_vote"], "ipo": ["공모주 청약", K.PURPLE, "ji_invest"], "earning": ["실적 발표", K.GOLD, "ji_news"], "auction": ["경매", K.RED, "ji_gavel"], "work": ["업무", K.GOLD, "ji_time"], "fight": ["경영권 싸움", K.RED, "ji_alert"], "city": ["도시 사건", K.ORANGE, "ji_alert"], "union": ["노조", K.ORANGE, "ji_st_sales"], "deal": ["거래", K.GREEN, "ji_cash"], "play": ["놀이", K.PURPLE, "ji_star"]}

var place := "work"


func _init() -> void:
	view_name = "home"


func _extra_sig() -> String:
	return str(g.me()) + str(g.holdings())


func build(d: Dictionary) -> void:
	var me: Dictionary = g.me()
	var firm: Variant = d.get("firm")
	var job: Variant = d.get("job")
	var h: Dictionary = d.get("home", {})
	var top := K.row(root)
	var a := K.col(top, 0)
	var who := str(me.get("name", ""))
	if firm is Dictionary:
		who = "%s 대표 %s, 창업 %d일" % [firm["name"], who, int(firm["days"])]
	elif job is Dictionary:
		who = "%s %s %s" % [job["company"], job["title"], who]
	else:
		who += ", 구직 중"
	K.text(a, who, 30, K.DIM)
	var rate := 0.0
	if job is Dictionary:  # 월급은 초마다 통장에 들어온다
		rate = float(job["rate"])
	K.ticker(a, float(me.get("cash", 0)), rate, 62, K.WHITE).add_theme_font_override("font", K.font("k"))
	var rk: Dictionary = g.ranking()
	var rb := K.card_btn(top, go.bind("rank"), "jb_inset", 0, Vector4(26, 10, 26, 14))
	(rb.get_parent() as Control).size_flags_horizontal = Control.SIZE_SHRINK_END
	K.text(rb, "실시간 순위", 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(rb, "%d위 / %d명" % [int(rk.get("mine", 0)), int(rk.get("count", 0))], 34, K.GOLD, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(root, "순자산 %s" % K.short(me.get("net_worth", 0)), 32, K.SOFT, "b")
	_scene(d, firm, job, h)
	if firm is Dictionary:
		_firm(firm)
	elif job is Dictionary:
		_job(job)
	else:
		var c := K.card(root, "jb_card_gold", 12)
		K.text(c, "아직 들어오는 돈이 없어요", 40, K.GOLD, "k")
		K.text(c, "능력치에 맞는 회사를 골라 입사하거나, 돈을 모아 창업하세요.", 31, K.SOFT, "r", true)
		var r := K.row(c)
		K.btn(r, "회사 고르기", go.bind("jobs"), "gold", true)
		K.btn(r, "창업하기", go.bind("company:found"), "dark", true)
	var rent := K.card_btn(root, go.bind("life"), "jb_card", 0, Vector4(30, 18, 30, 22))
	var rr := K.row(rent)
	K.icon(rr, "ji_estate", 52)
	K.cut(rr, "%s 월세 %s%s" % [h.get("name", ""), K.short(h.get("rent", 0)), ", 집주인 %s" % h["landlord"] if h.get("landlord") != null else ""], 32, K.SOFT)
	if int(h.get("miss", 0)) > 0:
		K.text(rr, "밀림 %d/3" % int(h["miss"]), 30, K.RED, "b")
	K.timer(rr, int(d.get("month_left", 0)), 32, K.ORANGE, "%s 뒤")
	K.section(root, "지금 벌어지는 일", "접속 %d명" % int(rk.get("online", 0)), K.GREEN)
	var evs: Array = d.get("more", []) + d.get("events", [])
	if evs.is_empty():
		K.text(root, "잠잠해요. 곧 뭔가 터질 거예요.", 32, K.DIM)
	for e in evs:
		var t: Array = EV.get(e["kind"], ["소식", K.SOFT, ""])
		var c := K.card_btn(root, go.bind(str(e["link"])), "jb_card", 0, Vector4(28, 14, 28, 18))
		var r := K.row(c)
		K.icon(r, t[2], 72)
		var v := K.col(r, 0)
		K.text(v, t[0], 27, t[1], "b")
		K.cut(v, e["title"], 33)
		if int(e["left"]) >= 0:
			K.timer(r, int(e["left"]), 34, t[1])
		else:
			K.text(r, "답하기" if e["kind"] == "offer" else "가기", 34, t[1], "b")
	var hs: Array = g.holdings()
	if not hs.is_empty():
		K.section(root, "내 종목")
		var gr := K.grid(root, 3)
		var ref := {}
		for m in g.market():
			ref[m["id"]] = int(m["ref"])
		for x in hs.slice(0, 6):
			var last := int(x["last"])
			var rf := int(ref.get(x["id"], last))
			var b := K.card_btn(gr, go.bind("stock:" + str(x["id"])), "jb_card", 0, Vector4(24, 14, 24, 18))
			K.cut(b, x["name"], 28, K.DIM)
			K.text(b, K.comma(last), 38, K.WHITE, "b")
			K.text(b, K.pct(last, rf), 28, K.tone(last - rf), "b")
	var q := K.grid(root, 5, 10)
	for m in [["messenger", "메신저", "ji_messenger", "ic_app_messenger"], ["news", "소식", "ji_news", "ic_app_news"], ["rank", "순위", "ji_rank", "ic_app_rank"], ["bank", "은행", "ji_bank", "ic_app_bank"], ["all", "전체", "ji_all", "ic_menu"]]:
		var b := K.card_btn(q, go.bind(m[0]), "jb_card", 0, Vector4(8, 14, 8, 16))
		var ic := K.icon(b, m[2] if K.has_art(m[2]) else m[3], 80)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var n := int(me.get("unread", 0)) if m[0] == "messenger" else 0
		K.text(b, m[1] + (" %d" % n if n > 0 else ""), 29, K.GOLD if n > 0 else K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
	menu([["복권", "lotto", "ji_star"], ["경기 예측", "predict", "ji_ps_sense"], ["중고장터", "flea", "ind_shop"], ["신도시", "season", "ind_build"], ["도시 사건", "city", "ji_alert"]], 5)
	var ns: Array = d.get("notes", [])
	if not ns.is_empty():
		K.section(root, "알림")
		var c := K.card(root, "jb_card", 14)
		for n in ns.slice(0, 8):
			var r := K.row(c)
			K.text(r, n["body"], 30, K.SOFT, "r", true)
			K.text(r, K.ago(int(n["ago"])), 26, K.DIM)
	var o := K.row(root)
	K.btn(o, "로그아웃", func(): g.logout(), "dark", true, 30, 90)
	var mute: bool = g.pref("mute") == "1"
	K.btn(o, "소리 켜기" if mute else "소리 끄기", func():
		g.pref("mute", "0" if mute else "1")
		redraw(), "dark", true, 30, 90)
	K.btn(o, "환생", reborn, "red", true, 30, 90)


func _scene(d: Dictionary, firm: Variant, job: Variant, h: Dictionary) -> void:
	var at_work := place == "work" and (firm is Dictionary or job is Dictionary)
	var img := "home_%d" % int(h.get("n", 1))
	var cap := str(h.get("name", "원룸"))
	var who := ""
	if at_work and firm is Dictionary:
		img = "office_%d" % int(firm["office"])
		cap = "%s, 직원 %d / %d명" % [firm["office_name"], int(firm["staff"]), int(firm["cap"])]
	elif at_work:
		img = "seat_%d" % int(job["title_n"])
		cap = "%s의 %s 자리" % [job["company"], job["title"]]
	var s := K.scene(root, img, "", 540)
	# 방 그림 가운데 빈 의자를 가리도록 내 사람을 앞에 앉힌다. 누르면 캐릭터가 바뀐다
	var boss := "f" if g.pref("look") == "f" else "m"
	var mood := "sit"
	if firm is Dictionary:
		var net := float(firm["rev"]) - float(firm["cost"])
		mood = "sad" if net < 0 else ("happy" if float(firm["month_net"]) > 0 and int(firm["good_months"]) >= 1 else "sit")
		who = "ch_boss_%s_%s" % [boss, mood]
	elif job is Dictionary:
		var lk := float(job["luck"])
		who = "ch_worker_" + ("tired" if lk < 0.85 else ("happy" if lk >= 1.05 else "sit"))
	else:
		who = "ch_worker_tired"
	var p := TextureRect.new()
	p.texture = K.Art.tex(who)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.offset_left = -200
	p.offset_right = 200
	p.offset_top = -430
	p.offset_bottom = -62
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(p)
	if firm is Dictionary:
		var sw := K.btn(s, "캐릭터", func():
			g.pref("look", "m" if boss == "f" else "f")
			redraw(), "dark", false, 28, 84)
		sw.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		sw.offset_left = -170
		sw.offset_right = -18
		sw.offset_top = 18
		sw.offset_bottom = 102
	if firm is Dictionary or job is Dictionary:
		var r := HBoxContainer.new()
		r.position = Vector2(18, 18)
		r.add_theme_constant_override("separation", 8)
		s.add_child(r)
		for o in [["work", "사무실" if firm is Dictionary else "내 자리"], ["home", "집"]]:
			var on: bool = place == o[0]
			var b := K.btn(r, o[1], func():
				place = o[0]
				redraw(), "gold" if on else "dark", false, 30, 84)
			b.custom_minimum_size.x = 130
	var nx: Variant = d.get("next_office")
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(28, 10, 28, 14)))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -70
	s.add_child(bar)
	var br := K.row(bar)
	K.cut(br, cap, 31, K.WHITE, "b")
	if at_work and nx is Dictionary:
		K.text(br, "다음: %s, 보증금 %s" % [nx["name"], K.short(nx["dep"])], 27, K.DIM)


func _firm(f: Dictionary) -> void:
	var c := K.card_btn(root, go.bind("company"), "jb_card", 14)
	var r := K.row(c)
	var v := K.col(r, 0)
	var vh := K.row(v, 10)
	K.icon(vh, "ind_" + str(f.get("ind", "")), 44)
	K.text(vh, "회사 매출 (실시간)", 28, K.DIM)
	K.text(v, "초당 +%s" % K.won(f["rev"]), 58, K.GOLD, "k")
	var v2 := K.col(r, 2)
	v2.size_flags_horizontal = Control.SIZE_SHRINK_END
	var net := float(f["rev"]) - float(f["cost"])
	K.text(v2, "비용 초당 -%s" % K.won(f["cost"]), 30, K.BLUE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.text(v2, "남는 돈 초당 %s%s" % ["+" if net > 0 else "", K.won(net)], 30, K.tone(net), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.ticker(v2, float(f["vault"]), net, 30, K.WHITE, "금고 %s").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var gr := K.grid(c, 4, 10)
	var dm := float(f["demand"]) - float(f["demand_ref"])
	K.tile(gr, "업종 수요", "x%.2f %s" % [float(f["demand"]), "▲" if dm > 0 else "▼"], K.tone(dm))
	K.tile(gr, "능력 합", "%.1f" % float(f["power"]))
	K.tile(gr, "설비", "x%.2f" % float(f["equip_mult"]))
	K.tile(gr, "평판", "x%.2f" % float(f["rep"]), K.tone(float(f["rep"]) - 1.0, K.WHITE))


func _job(j: Dictionary) -> void:
	var c := K.card_btn(root, go.bind("work"), "jb_card", 14)
	var r := K.row(c)
	var v := K.col(r, 0)
	K.text(v, "월급 (초마다 통장으로)", 28, K.DIM)
	K.text(v, "초당 +%.0f원" % float(j["rate"]), 58, K.GOLD, "k")
	var v2 := K.col(r, 2)
	v2.size_flags_horizontal = Control.SIZE_SHRINK_END
	K.ticker(v2, float(j["accrued"]), float(j["rate"]), 34, K.WHITE, "이번 달 %s").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var lk := float(j["luck"])
	K.text(v2, "이번 달 운 %s x%.2f" % ["대박" if lk >= 1.5 else ("좋음" if lk >= 1.05 else ("보통" if lk >= 0.85 else "나쁨")), lk], 30, K.tone(lk - 0.95), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	var gr := K.grid(c, 4, 10)
	K.tile(gr, "회사 궁합", "%d%%" % int(j["fit"]), K.GREEN if int(j["fit"]) >= 80 else K.GOLD)
	K.tile(gr, "월 기본급", K.short(j["wage"]), K.WHITE, 30)
	K.tile(gr, "성과급", "%d%%" % int(j["bonus"]))
	if j.get("ends_in") != null:
		K.tile(gr, "계약", "%d달 남음" % int(j["ends_in"]), K.WHITE, 30)
	else:
		K.tile(gr, "회사 실적", "x%.2f" % float(j["co_mult"]), K.tone(float(j["co_mult"]) - 1.0))
