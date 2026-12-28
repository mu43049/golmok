extends "res://ui/page.gd"
## 리셀: 카운트다운이 끝나는 순간 먼저 눌러 한정판을 잡고, 중고장터에서 되판다

const T = preload("res://ui/trade_kit.gd")

var open_at := 0
var id := -1
var big: Label
var hit: Button


func _init() -> void:
	view_name = "resell"


func build(d: Dictionary) -> void:
	T.head(self, "리셀", "쓸 돈 " + K.short(d["free"]), "ind_fashion", "life", "생활")
	big = null
	hit = null
	var n: Variant = d.get("now")
	if n is Dictionary:
		_now(d, n)
	else:
		T.empty(root, "다음 발매를 준비하고 있어요.")
	var who: Array = d["who"]
	if not who.is_empty():
		K.section(root, "이번에 잡은 사람", "%d명" % who.size())
		var c := K.card(root, "jb_inset", 8)
		for i in who.size():
			var w: Dictionary = who[i]
			var r := K.row(c)
			K.text(r, "%d" % (i + 1), 30, K.GOLD, "k")
			K.cut(r, w["who"], 31, K.GOLD if w["me"] == true else (K.BLUE if w["user"] else K.SOFT), "b" if w["user"] else "r")
			K.text(r, "%.2f초" % (float(w["ms"]) / 1000.0), 30, K.WHITE, "b")
	K.section(root, "지난 한정판 시세", "초마다 출렁여요")
	for p in d["past"]:
		var c := K.card_btn(root, go.bind("flea:mine" if int(p["mine"]) > 0 else "flea"), "jb_card_gold" if int(p["mine"]) > 0 else "jb_card", 0, Vector4(20, 14, 26, 18))
		var r := K.row(c, 18)
		T.thumb(r, p["art"], 110)
		var v := K.col(r, 0)
		K.cut(v, p["name"], 33, K.WHITE, "b")
		K.text(v, "발매가 %s%s" % [T.money(p["price"]), " · 내 것 %d개" % int(p["mine"]) if int(p["mine"]) > 0 else ""], 27, K.DIM)
		T.spark(r, p["spark"], 150, 60)
		var q := K.col(r, 0)
		q.size_flags_horizontal = Control.SIZE_SHRINK_END
		q.custom_minimum_size.x = 200
		K.text(q, T.money(p["now"]), 33, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.text(q, K.pct(p["now"], p["price"]), 28, K.tone(float(p["now"]) - float(p["price"])), "b", false, HORIZONTAL_ALIGNMENT_RIGHT)
	K.btn(root, "중고장터에서 팔기", go.bind("flea:mine"), "blue", true)


func _now(d: Dictionary, n: Dictionary) -> void:
	id = int(n["id"])
	open_at = Time.get_ticks_msec() + int(n["ms"])
	var soon: bool = n["state"] == "soon"
	var done: bool = n["state"] == "done"
	var c := K.card(root, "jb_card_gold", 14, Vector4(34, 28, 34, 34))
	var h := K.row(c)
	K.badge(h, "발매 예정" if soon else ("품절" if done else "지금 발매 중"), 30)
	K.push(h)
	K.text(h, "기다리는 사람 %s명" % K.comma(n["want"]), 30, K.ORANGE, "b")
	var r := K.row(c, 26)
	T.thumb(r, n["art"], 260)
	var v := K.col(r, 6)
	K.text(v, n["name"], 44, K.WHITE, "k", true)
	K.text(v, "발매가 %s" % K.won(n["price"]), 34, K.GOLD, "b")
	K.text(v, "딱 %d개, 한 사람에 하나" % int(n["qty"]), 30, K.SOFT)
	if n.get("price_now") != null:
		var up := float(n["price_now"]) - float(n["price"])
		K.text(v, "지금 시세 %s (%s)" % [T.money(n["price_now"]), K.pct(n["price_now"], n["price"])], 32, K.tone(up), "b", true)
	else:
		K.text(v, "시세는 열려야 알 수 있어요", 29, K.DIM)
	if done:
		K.text(c, "잡았어요! 중고장터에 올려 보세요." if n["got"] else "다 팔렸어요. 다음 발매를 노려 보세요.", 36, K.GREEN if n["got"] else K.SOFT, "b", false, HORIZONTAL_ALIGNMENT_CENTER)
		return
	big = K.text(c, "", 96, K.WHITE, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
	if not soon:
		K.gauge(c, float(n["stock"]) / float(n["qty"]), "jb_bar_red", 34)
	hit = K.btn(c, "", _grab, "gold", true, 52, 170)
	hit.disabled = n["got"]
	_tick_big()
	if int(d["slots"]) >= 12:
		K.text(c, "창고가 꽉 찼어요. 중고장터에서 물건을 비우세요.", 30, K.RED, "b", true)


func _process(dt: float) -> void:
	super(dt)
	_tick_big()


func _tick_big() -> void:
	if big == null or not is_instance_valid(big) or not last.get("now") is Dictionary:
		return
	var n: Dictionary = last["now"]
	var ms := open_at - Time.get_ticks_msec()
	if ms > 10000:
		big.text = K.clock(int(ceil(ms / 1000.0)))
	elif ms > 0:
		big.text = "%.1f" % (ms / 1000.0)
		big.add_theme_color_override("font_color", K.RED)
	else:
		big.text = "%d개 남음" % int(n["stock"]) if n["state"] == "open" else "열렸어요!"
		big.add_theme_color_override("font_color", K.GOLD)
	if hit != null and is_instance_valid(hit):
		hit.text = "잡았어요!" if n["got"] else ("지금 잡기!" if ms <= 0 else "열리면 바로 누르세요")


func _grab() -> void:
	var r := await act("resell", {"id": id})
	if r.get("got", false):
		var m := get_tree().root.find_child("Main", true, false)
		if m == null:
			m = get_tree().current_scene
		if m != null and m.has_method("burst"):
			m.burst("fx_win")
