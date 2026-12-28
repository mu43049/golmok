extends "res://ui/page.gd"
## 투자 목록. 종목이 많고 초마다 바뀌므로 줄은 한 번만 만들고 글자만 갱신한다.

const SECT := {"food": "식품 유통", "logi": "물류", "tech": "기술", "game": "게임", "build": "건설", "fin": "금융", "ent": "엔터", "auto": "자동차", "bio": "바이오", "energy": "에너지", "coin": "코인", "user": "유저 회사"}
const Spark = preload("res://ui/spark.gd")

var kind := "stock"
var filt := "all"
var rows := {}
var order_sig := ""
var built := false
var top_vals: Array = []


func _init() -> void:
	view_name = "invest"


func _ready() -> void:
	super()
	g.set_focus("")


func _on_data() -> void:
	if g.data_view != view_name:
		return
	last = g.data
	if not built or _order() != order_sig:
		_dirty = true
	else:
		_update()


func _list() -> Array:
	var held := {}
	for h in g.holdings():
		held[h["id"]] = h
	var out: Array = []
	for m in g.market():
		if (str(m["kind"]) == "coin") != (kind == "coin"):
			continue
		if filt == "mine" and not held.has(m["id"]) or filt == "user" and str(m["sector"]) != "user":
			continue
		if SECT.has(filt) and filt != "user" and str(m["sector"]) != filt:
			continue
		out.append(m)
	if filt == "up" or filt == "down":
		out.sort_custom(func(a, b): return float(a["last"]) / float(a["ref"]) > float(b["last"]) / float(b["ref"]) if filt == "up" else float(a["last"]) / float(a["ref"]) < float(b["last"]) / float(b["ref"]))
		out = out.slice(0, 20)
	return out


## 급등·급락은 순서가 자주 바뀌므로 구성만 보고 다시 만든다
func _order() -> String:
	var ids := PackedStringArray()
	for m in _list():
		ids.append(str(m["id"]))
	return ",".join(ids) + str((last.get("rumors", []) as Array).size()) + str(last.get("ipo"))


func _pick_kind(k: String) -> void:
	if k == "futures" or k == "ipo" or k == "bank":
		go(k)
		return
	kind = k
	filt = "all"
	scroll.scroll_vertical = 0
	redraw()


func build(d: Dictionary) -> void:
	built = true
	order_sig = _order()
	rows.clear()
	K.title(root, "투자", "24시간 장 열림", K.GREEN, "ji_invest")
	var ip := int(d.get("ipo", 0))
	K.tabs(root, [["stock", "주식"], ["coin", "코인"], ["futures", "선물"], ["ipo", "공모주 %d" % ip if ip > 0 else "공모주"], ["bank", "예금"]], kind, _pick_kind)
	var gr := K.grid(root, 3)
	top_vals = [K.tile(gr, "낭만지수", "", K.WHITE, 38), K.tile(gr, "내 평가금액", "", K.WHITE, 38), K.tile(gr, "쓸 수 있는 현금", "", K.WHITE, 38)]
	var rs: Array = d.get("rumors", [])
	if not rs.is_empty():
		var r: Dictionary = rs[0]
		var c := K.card_btn(root, go.bind("news"), "jb_card_gold", 0, Vector4(28, 16, 28, 20))
		var h := K.row(c)
		K.text(h, "소문", 31, K.GOLD, "b")
		K.cut(h, "%s %s · %s" % [r["name"], r["body"], r["by"]], 31)
		var tot := int(r["yes"]) + int(r["no"])
		K.text(h, "믿음 %d%%" % (int(r["yes"]) * 100 / tot) if tot > 0 else "투표 전", 31, K.GOLD, "b")
	menu([["지수 상품", "index", "ind_finance"], ["채굴기", "miner", "ind_it"], ["주식 대여", "lend", "ji_cash"], ["유상증자", "capital", "ji_star"]])
	var ch := [["all", "전체"], ["mine", "내 종목"], ["up", "급등"], ["down", "급락"]]
	if kind == "stock":
		ch.append(["user", "유저 회사"])
		for s in SECT:
			if s != "coin" and s != "user":
				ch.append([s, SECT[s]])
	K.chips(root, ch, filt, func(f):
		filt = f
		scroll.scroll_vertical = 0
		redraw())
	var hd := K.row(root, 10)
	for t in [["종목", 0, 0], ["40분", 200, 1], ["현재가", 200, 2], ["등락", 160, 2]]:
		var l := K.text(hd, t[0], 27, K.DIM, "r", false, t[2])
		if t[1] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			l.custom_minimum_size = Vector2(t[1], 0)
	var lst := _list()
	if lst.is_empty():
		K.text(root, "아직 상장한 유저 회사가 없어요. 첫 번째가 되어 보세요." if filt == "user" else "가진 종목이 없어요.", 32, K.DIM, "r", true)
	var names: Dictionary = d.get("names") if d.get("names") is Dictionary else {}
	for m in lst:
		var c := K.card_btn(root, go.bind("stock:" + str(m["id"])), "jb_card", 0, Vector4(28, 10, 24, 14))
		var h := K.row(c, 10)
		var v := K.col(h, 0)
		K.cut(v, m["name"], 36, K.WHITE, "b")
		var hold := K.cut(v, "대표 " + str(names.get(m["id"])) if names.get(m["id"]) != null else str(SECT.get(m["sector"], "")), 27, K.DIM)
		var sp := Spark.new()
		sp.custom_minimum_size = Vector2(170, 60)
		sp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sp)
		var p := K.text(h, "", 36, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		p.custom_minimum_size = Vector2(210, 0)
		var q := K.text(h, "", 31, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		q.custom_minimum_size = Vector2(150, 0)
		rows[m["id"]] = {"p": p, "q": q, "s": sp, "h": hold, "sub": hold.text, "last": int(m["last"])}
	_update()


func _update() -> void:
	var sk: Dictionary = last.get("spark") if last.get("spark") is Dictionary else {}
	var held := {}
	var ev := 0
	for h in g.holdings():
		held[h["id"]] = h
		ev += (int(h["qty"]) - int(h["short_qty"])) * int(h["last"]) - int(h["loan"])
	for m in g.market():
		var r: Variant = rows.get(m["id"])
		if r == null:
			continue
		var v := int(m["last"])
		var df := v - int(m["ref"])
		(r["p"] as Label).text = K.comma(v)
		(r["q"] as Label).text = K.pct(v, m["ref"])
		for l in [r["p"], r["q"]]:
			(l as Label).add_theme_color_override("font_color", K.tone(df))
		if v != r["last"]:
			(r["p"] as Label).modulate = Color(1.5, 1.2, 1.2) if v > r["last"] else Color(1.2, 1.3, 1.6)
			create_tween().tween_property(r["p"], "modulate", Color.WHITE, 0.5)
			r["last"] = v
		(r["s"]).set_points(sk.get(m["id"], []), K.tone(df))
		if held.has(m["id"]):
			var h: Dictionary = held[m["id"]]
			(r["h"] as Label).text = ("공매도 %s주" % K.comma(h["short_qty"])) if int(h["short_qty"]) > 0 else "보유 %s, %s" % [K.comma(h["qty"]), K.short(int(h["qty"]) * v)]
			(r["h"] as Label).add_theme_color_override("font_color", K.GOLD)
	var ix := float(last.get("index", 2500))
	(top_vals[0] as Label).text = "%.2f" % ix
	(top_vals[0] as Label).add_theme_color_override("font_color", K.tone(ix - 2500.0))
	(top_vals[1] as Label).text = K.short(ev)
	(top_vals[2] as Label).text = K.short(g.me().get("free", 0))
