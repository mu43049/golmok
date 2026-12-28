extends "res://ui/page.gd"
## 프로필: 자산 구성, 회사와 직장, 능력치, 메시지·주식 보기·스카우트

var arg := "":
	set(v):
		arg = v
		view_arg = v


class Bar extends Control:
	var parts: Array = []  # [[비율, 색]]

	func _draw() -> void:
		draw_style_box(K.box("jb_bar_bg"), Rect2(Vector2.ZERO, size))
		var x := 0.0
		for p in parts:
			var w := size.x * float(p[0])
			if w > 0.0:
				draw_rect(Rect2(x, 4, maxf(2.0, w - 3.0), size.y - 8), p[1])
			x += w


func _init() -> void:
	view_name = "profile"


func _extra_sig() -> String:
	return str(g.me().get("path"))


func build(d: Dictionary) -> void:
	if d.get("gone") == true or d.get("name") == null:
		K.title(root, "프로필")
		K.text(root, "그런 사람이 없어요.", 32, K.DIM)
		K.btn(root, "순위로", go.bind("rank"), "dark")
		return
	var nm := str(d["name"])
	var on: bool = d.get("online") == true
	K.title(root, "%s의 프로필" % nm, "접속 중" if on else "자리 비움", K.GREEN if on else K.DIM)
	_wealth(d)
	_work(d)
	K.section(root, "능력치")
	var gr := K.grid(root, 3)
	var st: Dictionary = d.get("stats") if d.get("stats") is Dictionary else {}
	for k in K.STATS:
		var c := K.card(gr, "jb_card", 6, Vector4(24, 14, 24, 20))
		var r := K.row(c, 10)
		K.icon(r, "ji_st_" + k, 48)
		K.text(r, K.STATS[k], 31, K.SOFT)
		K.push(r)
		var v := float(st.get(k, 0))
		K.text(r, "%.1f" % v if v != floorf(v) else "%d" % int(v), 34, K.WHITE, "b")
		K.gauge(c, v / 10.0, "jb_bar_gold", 20)
	_buttons(d, nm)


func _wealth(d: Dictionary) -> void:
	var worth := float(d["worth"])
	var cash := float(d["cash"])
	var stock := float(d["stock"])
	var est := float(d["estate"])
	var loan := float(d["loan"])
	var parts := [["현금", cash, K.GREEN], ["주식", stock, K.RED], ["부동산", est, K.GOLD], ["그 밖", worth - (cash + stock + est - loan), K.PURPLE], ["빚", loan, K.DIM]]
	var sum := 0.0
	for p in parts:
		sum += maxf(0.0, p[1])
	var c := K.card(root, "jb_card", 12)
	var r := K.row(c)
	K.portrait(r, "ch_boss_m_sit" if d.get("firm") is Dictionary else "ch_worker_sit", 120)
	K.text(r, "순자산", 32, K.DIM)
	K.text(r, K.short(worth), 48, K.WHITE, "k")
	var bar := Bar.new()
	bar.custom_minimum_size = Vector2(0, 44)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bar)
	var gr := K.grid(c, 2, 8)
	gr.add_theme_constant_override("h_separation", 40)
	for p in parts:
		var v := maxf(0.0, p[1])
		if v <= 0.0:
			continue
		bar.parts.append([v / sum, p[2]])
		var h := K.row(gr, 10)
		var dot := ColorRect.new()  # 막대 조각의 이름표
		dot.color = p[2]
		dot.custom_minimum_size = Vector2(22, 22)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(dot)
		K.text(h, "%s %d%%" % [p[0], roundi(v * 100.0 / sum)], 29, K.SOFT)
		K.push(h)
		K.text(h, K.short(v), 29, K.WHITE, "b")
	if worth - (cash + stock + est - loan) > 0:
		K.text(c, "그 밖은 회사 금고 몫, 선물, 걸어 둔 입찰과 청약이에요.", 26, K.DIM)


func _work(d: Dictionary) -> void:
	var c := K.card(root, "jb_card", 10)
	var f: Variant = d.get("firm")
	if f is Dictionary:
		K.kv(c, "회사", "%s 대표" % f["name"], K.GOLD, 34)
		K.kv(c, "업종", "%s · 직원 %d명 · %s" % [f["ind_name"], int(f["staff"]), "상장" if f.get("cid") != null else "비상장"])
	if d.get("job") != null:
		K.kv(c, "직장", str(d["job"]), K.WHITE, 34)
	elif not f is Dictionary:
		K.kv(c, "직장", "구직 중")
	K.kv(c, "사는 곳", str(d.get("home", "")))
	K.kv(c, "가진 건물", "%d채" % int(d.get("buildings", 0)))


func _buttons(d: Dictionary, nm: String) -> void:
	var f: Variant = d.get("firm")
	var stock: bool = f is Dictionary and f.get("cid") != null
	var r := K.row(root)
	if d.get("me") != true:
		K.btn(r, "메시지", go.bind("dm:" + nm), "blue", true)
	if stock:
		K.btn(r, "회사 주식 보기", go.bind("stock:" + str(f["cid"])), "dark", true)
	if d.get("me") != true and str(g.me().get("path")) == "founder" and str(d.get("path")) == "employee":
		K.btn(r, "스카우트", _scout.bind(nm), "gold", true)
	if d.get("me") == true:
		K.btn(r, "순위 보기", go.bind("rank"), "dark", true)


func _scout(nm: String) -> void:
	var a := await ask("%s 님에게 고용 제안" % nm, [{"label": "월급(원)", "value": "1800000", "type": "num"}, {"label": "성과급(%, 최대 80)", "value": "20", "type": "num"}, {"label": "주식(주, 최대 200)", "value": "0", "type": "num"}], "제안하기", "상대에게 바로 알림이 가요. 나머지 조건은 협상하면서 바꿀 수 있어요.")
	if a.size() != 3:
		return
	var x: Dictionary = await act("offer", {"to": nm, "terms": {"wage": int(a[0]), "bonus": int(a[1]), "stock": int(a[2])}})
	if x.get("offer") != null:
		go("offer:%d" % int(x["offer"]))
