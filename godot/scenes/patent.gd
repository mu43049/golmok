extends "res://scenes/pw_page.gd"
## 특허: 먼저 끝내는 회사가 가져간다. 등록하면 사용료를 받고, 빼앗기면 내야 한다


func _init() -> void:
	view_name = "patent"


func build(d: Dictionary) -> void:
	var f: Variant = d.get("firm")
	head("특허", "ji_ac_license", "먼저 연구를 끝낸 회사가 여섯 달 동안 혼자 써요. 같은 업종 회사는 매출에서 사용료를 내야 해요.", "금고 %s" % K.short(f["vault"]) if f is Dictionary else "")
	if yes(d, "none"):
		empty("회사가 있어야 연구할 수 있어요")
		K.btn(root, "창업하기", go.bind("company"), "gold", true)
		return
	var gr := K.grid(root, 3, 10)
	K.tile(gr, "특허 덕에 매출", "x%.2f" % float(f["mul"]), K.RED)
	K.tile(gr, "받는 사용료", "초당 +%s" % K.won(f["income"]), K.GOLD, 31)
	K.tile(gr, "내는 사용료", "초당 -%s" % K.won(f["cost"]), K.BLUE, 31)
	for s in d.get("suits", []):
		_suit(s)
	var busy := false
	for p in d.get("list", []):
		for r in p["race"]:
			busy = busy or yes(r, "mine")
	K.section(root, "%s 특허" % f["ind_name"], "겨루는 유저 회사 %d곳" % int(d["rivals"]))
	for p in d.get("list", []):
		_patent(p, f, busy)


func _suit(s: Dictionary) -> void:
	var c := K.card(root, "jb_card_red", 12)
	var r := K.row(c)
	K.portrait(r, "ch_npc_judge", 150)
	var v := K.col(r, 2)
	K.text(v, "특허 무효 소송", 28, K.ORANGE, "b")
	K.cut(v, s["name"], 40, K.WHITE, "k")
	K.cut(v, "%s 대 %s" % [s["by"], s["against"]], 30, K.SOFT)
	K.timer(r, int(s["left"]), 56)
	K.gauge(c, float(s["chance"]) / 100.0, "jb_bar_gold", 26)
	K.kv(c, "소송 건 쪽이 이길 확률", "%d%%%s" % [int(s["chance"]), " (변호사 있음)" if yes(s, "defended") else ""], K.GOLD, 31)
	if not yes(s, "mine") and not yes(s, "defended"):
		K.btn(c, "변호사 쓰기 (%s, 확률 -18%%p)" % K.short(s["fee"]), func(): act("patent", {"act": "defend", "id": int(s["id"])}), "blue", true)


func _patent(p: Dictionary, f: Dictionary, busy: bool) -> void:
	var own := yes(p, "mine")
	var taken: bool = p.get("owner") != null
	var race: Array = p["race"]
	var c := K.card(root, "jb_card_gold" if own else ("jb_card_red" if taken else "jb_card"), 12)
	var r := K.row(c)
	K.icon(r, "ind_" + str(f["ind"]) if int(p["tier"]) == 1 else "ji_star", 100)
	var v := K.col(r, 2)
	K.text(v, "기본 특허" if int(p["tier"]) == 1 else "핵심 특허", 27, K.GOLD, "b")
	K.cut(v, p["name"], 42, K.WHITE, "k")
	K.text(v, "내 특허예요" if own else ("%s 소유" % p["owner"] if taken else "아직 주인이 없어요"), 30, K.GREEN if own else (K.RED if taken else K.SOFT), "b")
	var gr := K.grid(c, 3, 10)
	K.tile(gr, "등록하면 매출", "+%d%%" % int(p["bonus"]), K.RED)
	K.tile(gr, "남들이 낼 사용료", "%d%%" % int(p["fee"]), K.GOLD)
	K.tile(gr, "우리 성공률", "%d%%" % int(float(p["chance"]) * 100), K.GREEN if float(p["chance"]) >= 0.6 else K.ORANGE)
	if taken:
		K.timer(c, int(n(p, "left")), 31, K.DIM, "%s 뒤에 풀려요")
		if not own:
			var b := K.btn(c, "이미 소송을 걸었어요" if yes(p, "sued") else "무효 소송 걸기 (%s)" % K.short(p["sue_cost"]), func():
				if await confirm("특허 소송을 걸까요?", "한 번만 걸 수 있어요. 3분 뒤 판결이 나고, 이기면 특허가 무효가 되고 소송비와 배상금을 받아요. 대표의 숫자와 말빨이 높을수록 유리해요.", "소송 걸기"):
					await act("patent", {"act": "sue", "id": int(p["id"])}), "red", true)
			b.disabled = yes(p, "sued")
		return
	if not race.is_empty():
		K.text(c, "연구 경주", 32, K.WHITE, "b")
	var in_it := false
	for x in race:
		var me := yes(x, "mine")
		in_it = in_it or me
		var rr := K.row(c, 12)
		K.portrait(rr, "ch_staff_dev" if me else face_of(str(x["name"]), yes(x, "npc")), 84)
		var rv := K.col(rr, 4)
		var rt := K.row(rv)
		K.cut(rt, "%s · 성공률 %d%%" % ["우리 회사" if me else x["name"], int(x["chance"])], 31, K.GOLD if me else K.WHITE, "b")
		K.timer(rt, int(x["left"]), 38, K.GREEN if me else K.RED)
		K.gauge(rv, 1.0 - float(x["left"]) / maxf(1.0, float(x["total"])), "jb_bar_gold" if me else "jb_bar_red", 22)
		if me:
			var b := K.btn(c, "밤샘 연구: 남은 시간 -30%% (%s, %d번 남음)" % [K.short(x["rush_cost"]), 3 - int(x["rush"])], func(): act("patent", {"act": "rush"}), "blue", true, 32)
			b.disabled = int(x["rush"]) >= 3 or float(f["vault"]) < float(x["rush_cost"])
	if in_it:
		return
	if busy:
		K.text(c, "연구는 한 번에 하나만 할 수 있어요.", 30, K.DIM)
		return
	var br := K.row(c)
	for k: int in [1, 2, 4]:
		var m := float(p["money"]) * k
		var b := K.btn(br, "%s\n%.0f분" % [K.short(m), float(p["mins"]) * pow(1.0 / k, 0.6)], func(): act("patent", {"act": "start", "id": int(p["id"]), "money": int(m)}), "gold", true, 32, 124)
		b.disabled = float(f["vault"]) < m
	K.text(c, "연구비를 많이 걸수록 빨리 끝나요. 성공률은 직원 능력 합 %.1f로 정해져요." % float(f["power"]), 28, K.DIM, "r", true)
