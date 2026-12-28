extends "res://ui/page.gd"
## 알바: 상하차와 편의점. 한 달에 열 번

const T = preload("res://ui/trade_kit.gd")
const Shift = preload("res://scenes/shift.gd")

var game: Control


func _init() -> void:
	view_name = "alba"


func build(d: Dictionary) -> void:
	T.head(self, "알바", K.won(g.me().get("cash", 0)), "ind_retail", "life", "생활")
	var c := K.card(root, "jb_inset", 8)
	var h := K.row(c)
	K.text(h, "이번 달 알바 %d / %d" % [int(d["shifts"]), int(d["max"])], 32, K.WHITE, "b")
	K.push(h)
	K.timer(h, int(d["month_left"]), 28, K.DIM, "%s 뒤 다시 채워져요")
	K.gauge(c, float(d["shifts"]) / float(d["max"]))
	K.text(c, "이번 달에 알바로 %s 벌었어요" % T.money(d["got"]), 30, K.GOLD, "b")
	var full := int(d["shifts"]) >= int(d["max"])
	for o in [["load", "상하차", "bg_logistics", "ch_doyun_point", "컨베이어로 오는 상자 20개를 무게와 종류로 나눠요. 32초 안에 끝내세요. 틀리면 맞힌 것에서 하나씩 빠져요.", "체력", float(d["body"]), d["load"]],
		["store", "편의점", "bg_street_day", "ch_seoa_idle", "손님 여덟 명의 물건값을 더하고 거스름돈을 맞춰 주세요. 70초예요.", "숫자", float(d["num"]), d["store"]]]:
		var k := K.card(root, "jb_card", 12)
		var s := K.scene(k, o[2], "", 300)
		T.stand(s, o[3], 0.72, 250, 0)
		if o[0] == "load":
			T.stand(s, "prop_parcel_fragile", 0.35, 170, 0)
		var r := K.row(k)
		K.text(r, o[1], 46, K.GOLD, "k")
		K.push(r)
		K.text(r, "만점 일당 %s" % K.won(o[7]), 34, K.WHITE, "b")
		K.text(k, o[4], 31, K.SOFT, "r", true)
		K.text(k, "내 %s %.1f라서 일당을 %d%% 더 받아요." % [o[5], o[6], int(minf(20.0, o[6]) * 2.0)], 29, K.GREEN, "b")
		K.btn(k, "이번 달은 다 했어요" if full else "일하러 가기", _start.bind(o[0]), "gold", true, 42, 124).disabled = full


func _start(kind: String) -> void:
	if game != null and is_instance_valid(game):
		return
	var r := await act("alba", {"act": "start", "kind": kind}, true)
	if not r.get("ok", false):
		return
	game = Shift.new()
	game.kind = kind
	game.q = r["q"]
	var id := int(r["id"])
	game.solved.connect(func(ans: Array):
		var e := await act("alba", {"act": "done", "id": id, "ans": ans}, true)
		if is_instance_valid(game):
			game.result(e))
	T.cover(self, game)
