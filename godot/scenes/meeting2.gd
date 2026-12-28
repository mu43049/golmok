extends "res://ui/page.gd"
## 주주총회 실시간 중계: 찬반 막대와 과반 선, 공약, 투표와 위임, 관전 채팅, 지분 구성

const NAME_COL := [K.GOLD, K.BLUE, K.RED, K.GREEN, K.PURPLE]
const STAKE_COL := [K.GOLD, K.BLUE, K.GREEN, K.PURPLE, K.ORANGE]

var arg := "":
	set(v):
		arg = v
		view_arg = v
var _busy := false


## 가로로 쌓은 막대. parts = [[비율, 색]], tail은 오른쪽 끝에서 채우는 조각, mark는 세로 선 자리(0~1, 없으면 -1)
class Bar extends Control:
	var parts: Array = []
	var tail: Array = []
	var mark := -1.0

	func _draw() -> void:
		draw_style_box(K.box("jb_bar_bg"), Rect2(Vector2.ZERO, size))
		var x := 0.0
		for p in parts:
			var w := size.x * float(p[0])
			if w > 0.0:
				draw_rect(Rect2(x, 4, maxf(2.0, w - 3.0), size.y - 8), p[1])
			x += w
		if not tail.is_empty() and float(tail[0]) > 0.0:
			var w := maxf(2.0, size.x * float(tail[0]))
			draw_rect(Rect2(size.x - w, 4, w, size.y - 8), tail[1])
		if mark >= 0.0:
			draw_rect(Rect2(size.x * mark - 3, -8, 6, size.y + 16), K.GOLD)


func _init() -> void:
	view_name = "meeting"


func _extra_sig() -> String:
	return str(_chats()) + str(g.holdings().size())


func _chats() -> Array:
	return g.chats().slice(-8)


func _call(f: Callable) -> void:
	if _busy:
		return
	_busy = true
	var x: Dictionary = await f.call()
	_busy = false
	if str(x.get("msg", "")) != "":
		toast.emit(str(x["msg"]), bool(x.get("ok", false)))


func _vote(cid: String, choice: String) -> void:
	_call(func(): return await g.cast_vote(cid, choice))


func build(d: Dictionary) -> void:
	if d.get("cid") == null:
		K.title(root, "주주총회")
		K.text(root, "없는 회사예요.", 32, K.DIM)
		return
	var cid := str(d["cid"])
	var v: Variant = d.get("vote")
	var on: bool = v is Dictionary and not bool(v["closed"])
	K.title(root, "주주총회", ("생중계 · " if on else "") + "접속 %d명" % int(d.get("online", 0)), K.RED if on else K.SOFT, "ji_vote")
	if v is Dictionary:
		_board(d, v, on)
		if on:
			_pledges(v, cid)
			_ballot(v, cid)
	if not on:
		_propose(d, cid)
	K.btn(root, "공개매수로 주식 모으기", go.bind("tender:" + cid), "dark", true, 34, 104)
	_chat()
	_stakes(d)
	_others(d, cid)


func _board(d: Dictionary, v: Dictionary, on: bool) -> void:
	var r := K.row(root)
	var a := K.col(r, 0)
	K.text(a, "%s 임시 주주총회" % d["company"], 30, K.DIM)
	K.text(a, "%s 해임안" % ("대표 " + str(v["target"]) if v.get("target") != null else "대표"), 46, K.WHITE, "k", true)
	var b := K.col(r, 0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	if on:
		K.text(b, "마감까지", 27, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT)
		K.timer(b, int(v["left"]), 52, K.RED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		K.text(b, "가결" if v["passed"] else "부결", 52, K.RED if v["passed"] else K.BLUE, "k")
	var total := maxf(1.0, float(v["total"]))
	var yes := int(v["yes"])
	var no := int(v["no"])
	var c := K.card(root, "jb_card", 12)
	var h := K.row(c)
	for o in [["찬성", yes, K.RED, 50, HORIZONTAL_ALIGNMENT_LEFT], ["안 찍은 표", int(v["pending"]), K.WHITE, 38, HORIZONTAL_ALIGNMENT_CENTER], ["반대", no, K.BLUE, 50, HORIZONTAL_ALIGNMENT_RIGHT]]:
		var x := K.col(h, 0)
		K.text(x, o[0], 29, K.SOFT, "b", false, o[4])
		K.text(x, K.comma(o[1]) + "주", o[3], o[2], "k", false, o[4])
	var bar := Bar.new()
	bar.custom_minimum_size = Vector2(0, 48)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.parts = [[yes / total, K.RED]]
	bar.tail = [no / total, K.BLUE]
	bar.mark = float(v["threshold"]) / total
	c.add_child(bar)
	var h2 := K.row(c)
	K.text(h2, "가결하려면 %s주 (노란 선)" % K.comma(v["threshold"]), 28, K.DIM)
	K.push(h2)
	var lack := int(v["threshold"]) - yes
	K.text(h2, "찬성 %s주 모자람" % K.comma(lack) if lack > 0 else "과반을 넘었어요", 30, K.GOLD, "b")
	if int(v["abstain"]) > 0:
		K.text(c, "기권 %s주" % K.comma(v["abstain"]), 28, K.DIM)
	if on:
		K.text(c, "일반 주주는 마감 때 유저 표가 많은 쪽을 따라가요.", 28, K.DIM, "r", true)
	var rf := float(v["ref"])
	var p := K.card_btn(root, go.bind("stock:" + str(v["cid"])), "jb_inset", 0, Vector4(28, 18, 28, 22))
	var pr := K.row(p)
	K.text(pr, "%s 주가" % d["company"], 30, K.SOFT)
	K.push(pr)
	K.text(pr, "%s원 (%s)" % [K.comma(v["last"]), K.pct(v["last"], rf)], 32, K.tone(float(v["last"]) - rf), "b")


func _pledges(v: Dictionary, cid: String) -> void:
	var gr := K.grid(root, 2)
	for o in [["proposer", "pledge_yes", "공약 (해임 찬성)", "jb_card_red"], ["target", "pledge_no", "공약 (방어)", "jb_card_blue"]]:
		var c := K.card(gr, o[3], 6, Vector4(24, 20, 24, 24))
		K.text(c, "%s %s" % [v[o[0]] if v.get(o[0]) != null else "대표 없음", o[2]], 28, K.WHITE, "b", true)
		var s: Variant = v.get(o[1])
		K.text(c, str(s) if s != null else "아직 공약이 없어요.", 31, K.SOFT if s != null else K.DIM, "r", true)
	K.btn(root, "지킬 수 있는 공약 고르기", go.bind("option"), "dark", true, 34, 104)
	if v.get("can_pledge") == true:
		K.btn(root, "내 공약 걸기", func():
			var a := await ask("공약", [{"label": "주주에게 약속할 것 (80자)", "value": "", "max": 80}], "걸기", "주주 모두에게 알림이 가요. 다시 걸면 바뀌어요.")
			if a.size() == 1:
				await act("vote", {"act": "pledge", "cid": cid, "body": a[0]}), "dark", true, 36)


func _ballot(v: Dictionary, cid: String) -> void:
	var mine := int(v["my_votes"])
	var ch := str(v["my_choice"])
	var c := K.card(root, "jb_card", 12)
	var r := K.row(c)
	K.text(r, "내 의결권", 34, K.WHITE, "b")
	K.text(r, "%s주" % K.comma(mine), 36, K.GOLD, "b")
	K.push(r)
	K.text(r, "마감 전에는 바꿀 수 있어요" if mine > 0 else "", 27, K.DIM)
	if mine <= 0:
		K.text(c, "지금 쓸 수 있는 표가 없어요. 안건이 나올 때 주식이 있었거나 표를 위임받아야 찍을 수 있어요.", 30, K.SOFT, "r", true)
		return
	var b := K.row(c, 10)
	for o in [["yes", "찬성", "red"], ["no", "반대", "blue"], ["abstain", "기권", "gold"]]:
		var on: bool = ch == o[0]
		K.btn(b, o[1] + (" 중" if on else ""), _vote.bind(cid, o[0]), o[2] if on or (ch == "" and o[0] != "abstain") else "dark", true, 36, 120)
	K.btn(b, "위임", func():
		var a := await ask("표 맡기기", [{"label": "맡길 사람 이름", "value": "", "max": 12}], "맡기기", "내 %s표를 모두 맡겨요. 이번 표결에서는 되돌릴 수 없어요." % K.comma(mine))
		if a.size() == 1:
			await act("vote", {"act": "proxy", "cid": cid, "to": a[0]}), "dark", true, 36, 120)
	K.text(c, "아직 안 찍었어요. 안 찍으면 반대와 결과가 같아요." if ch == "" else "지금 내 표: %s" % {"yes": "찬성", "no": "반대", "abstain": "기권"}.get(ch, ch), 29, K.ORANGE if ch == "" else K.GREEN, "b", true)


func _propose(d: Dictionary, cid: String) -> void:
	var c := K.card(root, "jb_card", 12)
	K.text(c, "%s 대표 해임안 내기" % d["company"], 38, K.WHITE, "b")
	K.kv(c, "지금 대표", str(d["ceo"]) if d.get("ceo") != null else "없음")
	var need := int(d["need"])
	var have := int(d["my_shares"])
	K.kv(c, "필요한 주식 (1%)", "%s주" % K.comma(need))
	K.kv(c, "내 주식", "%s주" % K.comma(have), K.GREEN if have >= need else K.ORANGE)
	K.gauge(c, float(have) / maxf(1.0, need), "jb_bar_green" if have >= need else "jb_bar_gold")
	K.text(c, "안건을 내면 10분 동안 표결해요. 찬성이 과반이면 내가 새 대표가 돼요.", 29, K.DIM, "r", true)
	var coin := false
	for m in g.market():
		if str(m["id"]) == cid and m["kind"] == "coin":
			coin = true
	if coin:
		K.text(c, "코인에는 주주총회가 없어요.", 30, K.ORANGE)
	elif bool(d.get("ceo_me", false)):
		K.text(c, "내가 이미 대표예요.", 30, K.GREEN, "b")
	elif have < need:
		K.btn(c, "주식 사러 가기", go.bind("stock:" + cid), "gold", true, 36)
	else:
		K.btn(c, "해임안 내기", func():
			if await confirm("%s 해임안을 낼까요?" % d["company"], "모든 주주에게 표결이 열리고 10분 뒤에 끝나요. 취소할 수 없어요.", "안건 내기"):
				_call(func(): return await g.propose(cid)), "red", true, 38)


func _chat() -> void:
	var cs := _chats()
	K.section(root, "관전 채팅", "모두에게 보여요")
	var c := K.card(root, "jb_card", 8)
	if cs.is_empty():
		K.text(c, "아직 조용해요. 첫 마디를 던져 보세요.", 30, K.DIM)
	for m in cs:
		var r := K.row(c, 12)
		var n := K.text(r, m["who"], 30, K.GOLD if m.get("me") == true else NAME_COL[absi(hash(m["who"])) % NAME_COL.size()], "b")
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		K.text(r, m["body"], 30, K.WHITE, "r", true)
	K.btn(c, "말하기", func():
		var a := await ask("관전 채팅", [{"label": "할 말 (80자)", "value": "", "max": 80}], "보내기")
		if a.size() == 1 and a[0].strip_edges() != "":
			_call(func(): return await g.chat(a[0])), "gold", true, 34, 100)


func _stakes(d: Dictionary) -> void:
	var hs: Array = d.get("holders") if d.get("holders") is Array else []
	if hs.is_empty():
		return
	K.section(root, "지분 구성", "내 지분 %.1f%%" % (float(d["my_shares"]) * 100.0 / maxf(1.0, float(d["total"]))))
	var c := K.card(root, "jb_card", 10)
	var bar := Bar.new()
	bar.custom_minimum_size = Vector2(0, 40)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bar)
	for i in hs.size():
		var col: Color = K.DIM if hs[i]["name"] == "일반 주주" else STAKE_COL[i % STAKE_COL.size()]
		bar.parts.append([float(hs[i]["pct"]) / 100.0, col])
		var r := K.row(c)
		var dot := ColorRect.new()  # 막대 조각의 이름표
		dot.color = col
		dot.custom_minimum_size = Vector2(22, 22)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(dot)
		K.text(r, hs[i]["name"], 31, K.SOFT)
		K.push(r)
		K.text(r, "%.1f%%" % float(hs[i]["pct"]), 32, K.WHITE, "b")


func _others(d: Dictionary, cid: String) -> void:
	var live: Array = d.get("live", []).filter(func(x): return str(x["cid"]) != cid)
	if not live.is_empty():
		K.section(root, "진행 중인 다른 표결", "%d건" % live.size())
	for x in live:
		var r := K.row(K.card_btn(root, go.bind("meeting:" + str(x["cid"]))))
		K.cut(r, "%s 대표 해임안" % x["name"], 34, K.WHITE, "b")
		K.timer(r, int(x["left"]), 34)
	var own: Array = g.holdings().filter(func(h): return h["kind"] == "stock" and int(h["qty"]) > 0 and str(h["id"]) != cid)
	if own.is_empty():
		return
	K.section(root, "내가 가진 다른 회사")
	for h in own.slice(0, 8):
		var r := K.row(K.card_btn(root, go.bind("meeting:" + str(h["id"]))))
		K.cut(r, h["name"], 34, K.WHITE, "b")
		K.text(r, "%s주" % K.comma(h["qty"]), 32, K.SOFT)
