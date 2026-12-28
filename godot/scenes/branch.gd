extends "res://scenes/pw_page.gd"
## 지점: 지역 네 곳에서 손님을 나눠 갖는 실시간 땅따먹기

const SCENE := {"station": "bg_subway_exit", "campus": "bg_stock_street", "old": "bg_market_used", "newtown": "bg_street_day"}
const COLS := [K.RED, K.BLUE, K.GREEN, K.PURPLE, K.DIM]

var arg := "":
	set(v):
		arg = v
		if v != "":
			sel = v
var sel := "station"


func _init() -> void:
	view_name = "branch"


func build(d: Dictionary) -> void:
	var f: Variant = d.get("firm")
	head("지점", "ind_retail", "지역마다 유저 1위는 매출 +6%, 모든 가게를 제치면 +12%예요. 할인으로 손님을 끌고, 전단으로 빼앗아 오세요.", "금고 %s" % K.short(f["vault"]) if f is Dictionary else "")
	if f is Dictionary:
		var gr := K.grid(root, 3, 10)
		K.tile(gr, "지점 덕에 매출", "x%.3f" % float(f["mul"]), K.RED)
		K.tile(gr, "더 버는 돈", "초당 +%s" % K.won(float(f["raw"]) * (float(f["mul"]) - 1.0)), K.GOLD, 31)
		K.tile(gr, "유지비", "초당 -%s" % K.won(f["cost"]), K.BLUE, 31)
	var ar: Dictionary = {}
	var gd := K.grid(root, 2, 12)
	for a in d.get("areas", []):
		if a["id"] == sel:
			ar = a
		var c := K.card_btn(gd, func():
			sel = str(a["id"])
			redraw(), "jb_card_gold" if a["id"] == sel else "jb_card", 8, Vector4(22, 16, 22, 20))
		var r := K.row(c)
		K.text(r, a["name"], 36, K.WHITE, "k")
		K.push(r)
		if int(a["lv"]) > 0:
			K.badge(r, "%d단계" % int(a["lv"]), 27)
		var ls: Array = a["list"]
		var mine := 0.0
		var parts := []
		for i in ls.size():
			var col: Color = K.GOLD if yes(ls[i], "me") else COLS[i % COLS.size()].darkened(0.25)
			parts.append([float(ls[i]["pct"]) / 100.0, col])
			if yes(ls[i], "me"):
				mine = float(ls[i]["pct"])
		bar(c, parts, 34)
		K.cut(c, "우리 %.0f%% · 1위" % mine if yes(a, "top_me") else ("우리 %.0f%% · 유저 1위 %s" % [mine, a["top"]] if a.get("top") != null else "유저 1위 자리가 비었어요"), 28, K.GREEN if yes(a, "top_me") else (K.ORANGE if a.get("top") == null else K.SOFT), "b")
	if not ar.is_empty():
		_area(ar, f)


func _area(a: Dictionary, f: Variant) -> void:
	var s := K.scene(root, SCENE.get(a["id"], "bg_street_night"), "bg_street_night", 300)
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(28, 10, 28, 14)))
	cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_top = -78
	s.add_child(cap)
	var cr := K.row(cap)
	K.text(cr, a["name"], 36, K.WHITE, "k")
	K.push(cr)
	K.text(cr, "우리가 이 거리의 왕이에요" if yes(a, "top_me") and yes(a, "king") else ("유저 1위 %s" % a["top"] if a.get("top") != null else "아직 유저 지점이 없어요"), 30, K.GOLD, "b")
	var c := K.card(root, "jb_card", 12)
	K.text(c, "손님 점유율", 34, K.WHITE, "b")
	var ls: Array = a["list"]
	var lv := int(a["lv"])
	for i in ls.size():
		var x: Dictionary = ls[i]
		var me := yes(x, "me")
		var r := K.row(c, 12)
		K.icon(r, "ind_" + str(x["ind"]), 72)
		var v := K.col(r, 4)
		var t := K.row(v)
		K.cut(t, "%d. %s%s" % [i + 1, x["name"], " %d단계" % int(x["lv"]) if x.get("lv") != null else ""], 31, K.GOLD if me else (K.WHITE if x.get("firm") != null else K.SOFT), "b")
		if yes(x, "promo"):
			K.text(t, "할인 중", 27, K.RED, "b")
		if yes(x, "hit"):
			K.text(t, "손님 줄음", 27, K.BLUE, "b")
		K.text(t, "%.1f%%" % float(x["pct"]), 33, K.WHITE, "b")
		K.gauge(v, float(x["pct"]) / 60.0, "jb_bar_gold" if me else ("jb_bar_red" if x.get("firm") != null else "jb_bar_blue"), 20)
		if lv > 0 and not me:
			var p := {"act": "hit", "area": a["id"]}
			if x.get("firm") != null:
				p["firm"] = int(x["firm"])
			else:
				p["name"] = x["name"]
			var b := K.btn(r, "전단", func():
				if await confirm("%s 앞에 전단을 뿌릴까요?" % x["name"], "%s이 들고 상대 손님이 줄어요. 상대에게 알림이 가요." % K.short(250000 * lv), "뿌리기"):
					await act("branch", p), "red", false, 30, 92)
			b.disabled = yes(x, "hit")
	if int(a["hit"]) > 0:
		var w := K.card(root, "jb_card_red", 0)
		var r := K.row(w)
		K.icon(r, "ji_alert", 64)
		K.text(r, "%s의 전단 때문에 손님이 30%% 줄었어요" % (a["hit_by"] if a.get("hit_by") != null else "경쟁사"), 32, K.WHITE, "b", true)
		K.timer(r, int(a["hit"]), 38)
	if not (f is Dictionary):
		K.text(root, "회사를 세우면 지점을 낼 수 있어요.", 32, K.ORANGE, "b")
		return
	var g2 := K.card(root, "jb_card_gold", 12)
	if a.get("up") != null:
		var b := K.btn(g2, "%s (%s)" % ["지점 열기" if lv == 0 else "%d단계로 키우기" % (lv + 1), K.short(a["up"])], func(): act("branch", {"act": "up", "area": a["id"]}), "gold", true, 38)
		b.disabled = float(f["vault"]) < float(a["up"])
	K.text(g2, "단계마다 매출 +1.5%, 유지비 월 6만원. 직원이 많고 평판이 좋을수록 손님이 더 와요.", 28, K.SOFT, "r", true)
	if lv > 0:
		var r := K.row(g2)
		if int(a["promo"]) > 0:
			K.timer(r, int(a["promo"]), 34, K.RED, "할인 행사 중 %s")
			K.push(r)
		else:
			K.btn(r, "할인 행사 x1.5\n%s, 10분" % K.short(200000 * lv), func(): act("branch", {"act": "promo", "area": a["id"]}), "blue", true, 32, 124)
		K.btn(r, "지점 접기\n+%s" % K.short(float(a["spent"]) * 0.4), func():
			if await confirm("%s 지점을 접을까요?" % a["name"], "들인 돈의 40%만 돌려받아요.", "접기"):
				await act("branch", {"act": "close", "area": a["id"]}), "dark", true, 32, 124)
