extends "res://ui/page.gd"
## 상권 지도: 동네 넷을 그림으로 보고, 투표와 투자로 뜨는 상권을 만든다

const T = preload("res://ui/trade_kit.gd")
const PIC := {"station": "bg_subway_exit", "campus": "bg_street_day", "old": "bg_market_used", "newtown": "bg_stock_street"}
const FOLK := ["ch_citizen_a", "ch_citizen_b", "ch_worker_happy", "ch_player_sort", "ch_seoa_idle", "ch_doyun_happy"]

var sel := ""
var walkers: Array = []


func _init() -> void:
	view_name = "map"


func build(d: Dictionary) -> void:
	walkers.clear()
	T.head(self, "상권 지도", "이달 마감", "ind_retail", "estate", "부동산", K.DIM)
	var areas: Array = d["areas"]
	if sel == "":
		for a in areas:
			if a["hot"]:
				sel = str(a["id"])
	var top := 1.0
	for a in areas:
		top = maxf(top, float(a["score"]))
	var gr := K.grid(root, 2, 10)
	for a in areas:
		_tile(gr, a)
	var h := K.row(root, 16)
	for p in [["내 건물", Color(1.25, 1.05, 0.4)], ["유저 건물", Color(0.55, 0.85, 1.4)], ["빈 건물", Color(0.55, 0.55, 0.6)]]:
		K.icon(h, "ji_estate", 44).modulate = p[1]
		K.text(h, p[0], 27, K.SOFT)
	var c := K.card(root, "jb_card_gold", 12)
	var t := K.row(c)
	K.icon(t, "ji_demand", 60)
	K.text(t, "이번 달 뜨는 상권 경쟁", 36, K.WHITE, "b")
	K.push(t)
	K.timer(t, int(d["month_left"]), 32, K.RED)
	for a in areas:
		var r := K.row(c, 14)
		K.text(r, a["name"], 31, K.GOLD if float(a["score"]) >= top else K.SOFT, "b").custom_minimum_size.x = 130
		K.gauge(r, float(a["score"]) / top, "jb_bar_gold" if float(a["score"]) >= top else "jb_bar_blue", 30)
		K.text(r, "%s · %d표" % [K.short(a["fund"]), int(a["votes"])], 28, K.WHITE, "b", false, HORIZONTAL_ALIGNMENT_RIGHT).custom_minimum_size.x = 260
	K.text(c, "마감 때 1등이면 투자금이 110%로 돌아오고 땅값이 더 올라요. 나머지는 90%만 돌아와요. 한 표는 20만원 투자와 같아요.", 28, K.SOFT, "r", true)
	for a in areas:
		if a["id"] == sel:
			_detail(d, a)


func _tile(gr: Node, a: Dictionary) -> void:
	var id := str(a["id"])
	var on := sel == id
	var c := K.card_btn(gr, func():
		sel = id
		redraw(), "jb_card_gold" if on else ("jb_card_red" if a["hot"] else "jb_card"), 6, Vector4(12, 12, 12, 16))
	var s := K.scene(c, PIC[id], "", 400)
	var n := clampi(int(float(a["foot"]) / 9000.0) + 1, 1, 6)
	for i in n:
		walkers.append([T.stand(s, FOLK[(i + id.length()) % FOLK.size()], 0.5, 120, 66 + (i % 3) * 14), id.hash() % 97 + i * 0.37, 0.05 + 0.02 * (i % 3)])
	var bs: Array = a["builds"]
	for i in bs.size():
		var b: Dictionary = bs[i]
		var p := T.stand(s, "ji_estate", 0.14 + 0.24 * i, 92, 262 - (i % 2) * 30)
		p.modulate = Color(1.25, 1.05, 0.4) if b["mine"] else (Color(0.55, 0.85, 1.4) if b["owner"] != null else Color(0.55, 0.55, 0.6))
	if a["hot"]:
		var bd := K.badge(s, "뜨는 상권", 28)
		bd.position = Vector2(10, 10)
	var r := T.ribbon(s, 62)
	(r.get_parent() as PanelContainer).add_theme_stylebox_override("panel", K.box("jb_inset", Vector4(16, 6, 16, 10)))
	K.text(r, a["name"], 31, K.WHITE, "b")
	K.push(r)
	K.text(r, "%+.2f%%" % float(a["pct"]), 31, K.tone(float(a["pct"])), "b")
	var f := K.row(c, 6)
	K.icon(f, "ji_ps_network", 40)
	K.text(f, "지금 %s명" % K.comma(a["foot"]), 28, K.SOFT, "b")
	K.push(f)
	K.text(f, "x%.2f" % float(a["idx"]), 28, K.DIM)


func _process(dt: float) -> void:
	super(dt)
	var t := Time.get_ticks_msec() / 1000.0
	for w in walkers:
		if is_instance_valid(w[0]):
			var x := fmod(w[1] + t * w[2], 1.2) - 0.1
			w[0].anchor_left = x
			w[0].anchor_right = x


func _detail(d: Dictionary, a: Dictionary) -> void:
	K.section(root, a["name"], "내 투자 %s" % K.short(a["mine"]) if float(a["mine"]) > 0 else "")
	var r := K.row(root, 10)
	var voted: Variant = d["voted"]
	K.btn(r, "내 표를 줬어요" if voted == a["id"] else ("이번 달 투표 끝" if voted != null else "한 표 주기"), func(): act("map", {"act": "vote", "area": a["id"]}), "blue", true, 34, 112).disabled = voted != null
	K.btn(r, "동네에 투자", _invest.bind(d, a), "gold", true, 34, 112).disabled = float(d["left_inv"]) < 100000.0
	for b in a["builds"]:
		var mine: bool = b["mine"]
		var c := K.card_btn(root, go.bind("estate:mine" if mine else "estate"), "jb_card_gold" if mine else "jb_card", 0, Vector4(24, 14, 26, 18))
		var h := K.row(c, 16)
		K.icon(h, "ji_estate", 76).modulate = Color.WHITE if b["owner"] != null else Color(0.6, 0.6, 0.65)
		var v := K.col(h, 0)
		K.cut(v, b["name"], 33, K.WHITE, "b")
		K.text(v, "주인 %s · 세입자 %d / %d" % [b["owner"], int(b["full"]), int(b["units"])] if b["owner"] != null else ("경매 중이에요" if b["auc"] != null else "주인 없음, 곧 경매에 나와요"), 28, K.RED if b["auc"] != null else (K.BLUE if b["owner"] != null and not mine else K.DIM))
		K.text(h, K.short(b["val"]), 33, K.GOLD, "b")


func _invest(d: Dictionary, a: Dictionary) -> void:
	var n := await T.ask_num(self, "%s에 투자" % a["name"], "투자할 돈(원)", int(minf(1000000.0, float(d["left_inv"]))), "투자하기", "이번 달에 %s까지 더 넣을 수 있어요. 1등 동네가 되면 110%%, 아니면 90%%가 돌아와요." % K.short(d["left_inv"]))
	if n > 0:
		await act("map", {"act": "invest", "area": a["id"], "amt": n})
