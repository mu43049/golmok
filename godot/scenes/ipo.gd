extends "res://ui/page.gd"
## 공모주 청약


func _init() -> void:
	view_name = "ipo"


func build(d: Dictionary) -> void:
	var free := maxf(0, float(d.get("free", 0)))
	K.title(root, "공모주 청약", "쓸 수 있는 돈 %s" % K.short(free), K.SOFT, "ji_star")
	K.text(root, "유저가 키운 회사가 상장하기 전에 미리 사는 자리예요. 공모 물량의 60%를 유저에게 주고, 많이 몰리면 신청한 만큼 나눠요. 못 받은 몫은 돈으로 돌아와요.", 30, K.DIM, "r", true)
	var list: Array = d.get("list", [])
	K.section(root, "진행 중인 청약", "%d건" % list.size())
	if list.is_empty():
		var e := K.card(root, "jb_card", 10)
		K.text(e, "지금은 청약이 없어요", 38, K.WHITE, "b")
		K.text(e, "석 달 연속 흑자, 금고 500만원, 직원 3명을 채운 회사가 상장할 수 있어요. 청약이 열리면 홈에 떠요.", 30, K.SOFT, "r", true)
		K.btn(e, "내 회사 보기", go.bind("company"), "dark", true, 34)
	for q in list:
		_one(q, free)


func _one(q: Dictionary, free: float) -> void:
	var c := K.card(root, "jb_card_gold", 12)
	var r := K.row(c)
	var v := K.col(r, 0)
	K.text(v, "%s · 대표 %s" % [q["ind_name"], q["owner"] if q.get("owner") != null else "없음"], 28, K.DIM)
	K.cut(v, q["name"], 44, K.WHITE, "k")
	K.timer(r, int(q["left"]), 44)
	var price := float(q["price"])
	var pool := maxf(1.0, floorf(float(q["shares"]) * 0.6))
	var subs := float(q["subs"])
	var gr := K.grid(c, 3)
	K.tile(gr, "주당 가격", K.won(price))
	K.tile(gr, "공모 주식", "%s주" % K.comma(q["shares"]))
	K.tile(gr, "지난달 이익", K.short(q["last_net"] if q.get("last_net") != null else 0), K.tone(float(q["last_net"]) if q.get("last_net") != null else 0.0))
	K.gauge(c, subs / pool, "jb_bar_red" if subs > pool else "jb_bar_gold")
	var r2 := K.row(c)
	K.text(r2, "신청 %s주 / 유저 몫 %s주" % [K.comma(subs), K.comma(pool)], 28, K.SOFT)
	K.push(r2)
	K.text(r2, "경쟁 %.2f : 1" % (subs / pool), 30, K.GOLD, "b")
	if q.get("mine") != null:
		var got := float(q["mine"]) * minf(1.0, pool / maxf(1.0, subs))
		K.text(c, "%s주를 신청했어요. 지금대로면 %s주를 받아요." % [K.comma(q["mine"]), K.comma(floorf(got))], 32, K.GREEN, "b", true)
	elif str(q.get("owner")) == str(g.me().get("name")):
		K.text(c, "내 회사예요. 청약이 끝나면 바로 상장돼요.", 31, K.GREEN, "b", true)
	else:
		var most := int(minf(float(q["shares"]), floorf(free / price)))
		var b := K.btn(c, "청약하기" if most > 0 else "현금이 모자라요", func():
			var a := await ask("%s 청약" % q["name"], [{"label": "몇 주 (최대 %s주)" % K.comma(most), "value": str(mini(most, 100)), "type": "num"}], "청약하기", "주당 %s. 청약이 끝날 때까지 돈이 묶이고 취소할 수 없어요." % K.won(price))
			if a.size() == 1:
				await act("ipo", {"act": "sub", "id": int(q["id"]), "qty": int(a[0])}), "gold", true, 40)
		b.disabled = most < 1
