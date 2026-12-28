extends "res://ui/page.gd"
## 낭만경제일보: 실적 발표 예정, 소문(믿음/거짓), 기사, 업종 수요

var arg := "":
	set(v):
		arg = v
		if v in ["all", "rumor", "ind"]:
			tab = v
var tab := "all"
var writing := false
var picking := false
var cid := ""
var good := true
var body := ""


func _init() -> void:
	view_name = "news"


func _extra_sig() -> String:
	return str(g.market().size()) if writing else ""


func build(d: Dictionary) -> void:
	if writing:
		_write(d)
		return
	K.title(root, "낭만경제일보", "실제 기록만 실려요", K.DIM, "ji_news")
	K.tabs(root, [["all", "전체"], ["rumor", "소문"], ["ind", "업종 수요"]], tab, func(id):
		tab = id
		scroll.scroll_vertical = 0
		redraw())
	match tab:
		"all":
			_earnings(d.get("earnings", []))
			_rumors(d, 3)
			_articles(d.get("feed", []))
		"rumor":
			_rumors(d, 99)
		"ind":
			_inds(d.get("inds", []))


func _earnings(es: Array) -> void:
	K.section(root, "실적 발표 예정", "시장 예상은 65%만 맞아요")
	if es.is_empty():
		K.text(root, "예정된 발표가 없어요.", 31, K.DIM)
	for e in es:
		var r := K.row(K.card_btn(root, go.bind("stock:" + str(e["cid"]))))
		var v := K.col(r, 0)
		K.cut(v, e["name"], 34, K.WHITE, "b")
		K.text(v, "시장 예상 " + ("좋음 ▲" if e["hint"] else "나쁨 ▼"), 28, K.RED if e["hint"] else K.BLUE, "b")
		K.timer(r, int(e["left"]), 34, K.GOLD, "%s 뒤")


func _rumors(d: Dictionary, most: int) -> void:
	var rs: Array = d.get("rumors", [])
	K.section(root, "도는 소문", "%d개 · 미확인" % rs.size(), K.ORANGE)
	if rs.is_empty():
		K.text(root, "지금은 도는 소문이 없어요.", 31, K.DIM)
	for q in rs.slice(0, most):
		_rumor(q)
	if rs.size() > most:
		K.btn(root, "소문 더 보기", func():
			tab = "rumor"
			redraw(), "dark", true, 32, 96)
	var w := int(d.get("wait", 0))
	if w > 0:
		K.timer(K.card(root, "jb_inset"), w, 32, K.DIM, "%s 뒤에 소문을 올릴 수 있어요")
	else:
		K.btn(root, "소문 올리기 (거짓이면 신용이 깎여요)", func():
			writing = true
			picking = cid == ""
			scroll.scroll_vertical = 0
			redraw(), "gold", true, 36)


func _rumor(q: Dictionary) -> void:
	var c := K.card(root, "jb_card", 10)
	var r := K.row(c)
	K.text(r, "%s · %s" % ["나" if q["mine"] else q["by"], "오를 소문 ▲" if q["good"] else "내릴 소문 ▼"], 28, K.RED if q["good"] else K.BLUE, "b")
	K.push(r)
	K.timer(r, int(q["left"]), 30, K.ORANGE, "%s 뒤 밝혀져요")
	K.text(c, "%s, %s" % [q["name"], q["body"]], 35, K.WHITE, "b", true)
	var y := int(q["yes"])
	var n := int(q["no"])
	if y + n > 0:
		K.gauge(c, float(y) / (y + n), "jb_bar_gold", 22)
		K.text(c, "믿음 %d%% · 거짓 %d%% · %d명 투표" % [roundi(y * 100.0 / (y + n)), 100 - roundi(y * 100.0 / (y + n)), y + n], 28, K.SOFT)
	else:
		K.text(c, "아직 투표한 사람이 없어요.", 28, K.DIM)
	if q.get("sense") != null:
		var h := K.row(c)
		K.icon(h, "ji_ps_sense", 48)
		K.text(h, "내 촉: 진짜일 확률 %d%%" % int(q["sense"]), 31, K.GREEN if int(q["sense"]) >= 50 else K.ORANGE, "b")
	var b := K.row(c, 10)
	if not q["mine"]:
		var my: Variant = q.get("my")
		for o in [[true, "믿음"], [false, "거짓"]]:
			var on: bool = my != null and my == o[0]
			K.btn(b, o[1] + (" 고름" if on else ""), func(): await act("rumor", {"act": "vote", "id": int(q["id"]), "believe": o[0]}), "gold" if on else "dark", true, 32, 98)
	K.btn(b, "종목 보기", go.bind("stock:" + str(q["cid"])), "dark", true, 32, 98)


func _articles(fs: Array) -> void:
	K.section(root, "기사")
	if fs.is_empty():
		K.text(root, "아직 기사가 없어요.", 31, K.DIM)
	for f in fs:
		var c := K.card(root, "jb_card", 2, Vector4(28, 16, 28, 20))
		var r := K.row(c)
		K.text(r, f["who"], 26, K.DIM, "b")
		K.push(r)
		K.text(r, K.ago(int(f["ago"])), 26, K.DIM)
		K.text(c, f["body"], 32, K.WHITE, "r", true)


func _inds(xs: Array) -> void:
	K.section(root, "업종 수요", "오늘 오른 순서")
	K.text(root, "수요가 높으면 그 업종 회사의 매출이 그만큼 늘어요.", 30, K.DIM, "r", true)
	var c := K.card(root, "jb_card", 12)
	for x in xs:
		var r := K.row(c, 16)
		K.text(r, x["name"], 32, K.WHITE, "b").custom_minimum_size = Vector2(250, 0)
		K.gauge(r, float(x["demand"]) / 1.7, "jb_bar_gold", 22)
		K.text(r, "x%.2f" % float(x["demand"]), 31, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT).custom_minimum_size = Vector2(110, 0)
		var p := float(x["pct"])
		K.text(r, ("+" if p > 0 else "") + "%.1f%%" % p, 30, K.tone(p), "b", false, HORIZONTAL_ALIGNMENT_RIGHT).custom_minimum_size = Vector2(130, 0)


# ---------------------------------------------------------------- 소문 올리기

func _write(d: Dictionary) -> void:
	var nm := ""
	for m in g.market():
		if str(m["id"]) == cid:
			nm = m["name"]
	K.title(root, "종목 고르기" if picking else "소문 올리기")
	if picking:
		K.btn(root, "닫기", func():
			picking = false
			writing = cid != ""
			redraw(), "dark", false, 32, 92)
		var busy := {}
		for q in d.get("rumors", []):
			busy[q["cid"]] = true
		var gr := K.grid(root, 3)
		for m in g.market():
			if busy.has(m["id"]):  # 이미 소문이 도는 종목에는 못 올린다
				continue
			var b := K.card_btn(gr, func():
				cid = str(m["id"])
				picking = false
				scroll.scroll_vertical = 0
				redraw(), "jb_card_gold" if m["id"] == cid else "jb_card", 0, Vector4(22, 14, 22, 18))
			K.cut(b, m["name"], 30, K.WHITE, "b")
			K.text(b, K.pct(m["last"], m["ref"]), 27, K.tone(float(m["last"]) - float(m["ref"])), "b")
		return
	var c := K.card_btn(root, func():
		picking = true
		redraw(), "jb_inset", 2)
	K.text(c, "종목", 28, K.DIM)
	K.text(c, nm if nm != "" else "눌러서 고르기", 40, K.WHITE if nm != "" else K.GOLD, "b")
	var r := K.row(root)
	K.btn(r, "오를 소문 ▲", func():
		good = true
		redraw(), "red" if good else "dark", true)
	K.btn(r, "내릴 소문 ▼", func():
		good = false
		redraw(), "dark" if good else "blue", true)
	var t := K.card_btn(root, func():
		var a := await ask("소문 내용", [{"label": "4자부터 50자까지", "value": body, "max": 50}], "적기")
		if a.size() == 1:
			body = a[0].strip_edges()
			redraw(), "jb_inset", 2)
	K.text(t, "내용", 28, K.DIM)
	K.text(t, body if body != "" else "눌러서 적기", 36, K.WHITE if body != "" else K.GOLD, "b", true)
	K.text(root, "올리면 주가가 조금 움직이고, 4분 뒤에 진짜인지 밝혀져요. 진짜면 신용이 5점 오르고, 거짓이면 15점 깎여요. 10분에 한 번만 올릴 수 있어요.", 30, K.ORANGE, "r", true)
	var f := K.row(foot)
	K.btn(f, "그만두기", func():
		writing = false
		redraw(), "dark", true, 36, 124).size_flags_stretch_ratio = 0.5
	K.btn(f, "퍼뜨리기", func():
		var x: Dictionary = await act("rumor", {"cid": cid, "good": good, "body": body})
		if bool(x.get("ok", false)):
			writing = false
			cid = ""
			body = ""
			tab = "rumor"
			redraw(), "gold", true, 40, 124).disabled = cid == "" or body.length() < 4
	K.gap(foot, 16)
