extends "res://ui/page.gd"
## 순위 9종. 누르면 그 사람의 프로필

const KINDS := [["worth", "순자산", "현금, 주식, 건물에서 빚을 뺀 값"], ["firm", "기업 가치", "대표로 있는 회사의 가치"], ["wage", "근로소득", "지금까지 받은 월급"], ["rev", "회사 매출", "회사가 1초에 버는 돈"], ["hire", "고용", "데리고 있는 직원 수"],
	["estate", "부동산", "가진 건물의 시세"], ["stock", "주식", "가진 주식에서 신용 빚을 뺀 값"], ["div", "배당", "지금까지 받은 배당"], ["day", "하루 증가", "하루 동안 늘어난 현금"]]

var arg := "":
	set(v):
		arg = v if v != "" else "worth"
		view_arg = arg
var _x := 0


func _init() -> void:
	view_name = "rank"
	view_arg = "worth"


func _show(v: float) -> String:
	match arg:
		"hire":
			return "%d명" % int(v)
		"rev":
			return "초당 %s" % K.won(v)
		"day":
			return ("+" if v > 0 else "") + K.short(v)
	return K.short(v)


func build(d: Dictionary) -> void:
	K.title(root, "순위", "체결될 때마다 바뀌어요", K.GREEN, "ji_rank")
	var s := K.chips(root, KINDS, view_arg, func(id):
		arg = id
		g.set_view(view_name, view_arg)
		scroll.scroll_vertical = 0
		redraw())
	s.get_h_scroll_bar().value_changed.connect(func(v): _x = int(v))
	var x := _x
	s.ready.connect(func(): s.set_deferred("scroll_horizontal", x))
	for k in KINDS:
		if k[0] == view_arg:
			K.text(root, k[2], 29, K.DIM)
	if str(d.get("kind", "")) != view_arg:
		K.text(root, "불러오는 중", 32, K.DIM)
		return
	var list: Array = d.get("list", [])
	for p in list:
		if p["me"]:
			var c := K.card(root, "jb_card_gold", 0, Vector4(30, 16, 30, 20))
			var r := K.row(c)
			K.text(r, "내 순위 %d위" % int(p["rank"]), 36, K.GOLD, "k")
			K.push(r)
			K.text(r, _show(float(p["v"])), 34, K.WHITE, "b")
	if list.is_empty():
		K.text(root, "아직 아무도 없어요.", 32, K.DIM)
	for p in list:
		var c := K.card_btn(root, go.bind("profile:" + str(p["name"])), "jb_card_blue" if p["me"] else "jb_card", 0, Vector4(26, 14, 26, 18))
		var r := K.row(c, 18)
		var n := K.text(r, str(int(p["rank"])), 40, K.GOLD if int(p["rank"]) <= 3 else K.DIM, "k", false, HORIZONTAL_ALIGNMENT_CENTER)
		n.custom_minimum_size = Vector2(56, 0)
		var v := K.col(r, 0)
		var h := K.row(v, 12)
		K.text(h, str(p["name"]) + (" (나)" if p["me"] else ""), 35, K.WHITE, "b")
		if p["online"] == true:
			K.text(h, "접속 중", 26, K.GREEN, "b")
		K.cut(v, p["what"], 28, K.DIM)
		K.text(r, _show(float(p["v"])), 34, K.tone(float(p["v"])) if view_arg == "day" else K.WHITE, "b")
