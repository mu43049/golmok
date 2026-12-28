extends "res://ui/page.gd"
## 한 사람과의 대화: 말하기, 송금, 주식 주기, 고용 제안

var arg := "":
	set(v):
		arg = v
		view_arg = v
var giving := false
var _count := -1
var _bottom := false


func _init() -> void:
	view_name = "messenger"


func _extra_sig() -> String:
	return str(g.holdings()) + str(g.me().get("path"))


func _keep(y: int) -> void:
	if not _bottom:
		super._keep(y)
		return
	_bottom = false
	for i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = 1000000


func build(d: Dictionary) -> void:
	if d.get("with") == null:
		K.title(root, "대화")
		K.text(root, "그런 사람이 없어요.", 32, K.DIM)
		K.btn(root, "메신저로", go.bind("messenger"), "dark")
		return
	var who := str(d["with"])
	var on: bool = d.get("online") == true
	K.title(root, who, "접속 중" if on else "자리 비움", K.GREEN if on else K.DIM)
	var ms: Array = d.get("msgs", [])
	if giving:
		_give(who)
	else:
		if ms.is_empty():
			K.text(root, "아직 나눈 말이 없어요. 먼저 말을 걸어 보세요.", 31, K.DIM, "r", true)
		for m in ms:
			_bubble(m)
		if ms.size() != _count:
			_bottom = true
		_count = ms.size()
	K.gap(foot, 6)
	var r := K.row(foot, 10)
	K.btn(r, "송금", _send.bind(who), "dark", true, 32, 100)
	K.btn(r, "그만두기" if giving else "주식 주기", func():
		giving = not giving
		_count = -1
		scroll.scroll_vertical = 0
		redraw(), "dark", true, 32, 100)
	if str(g.me().get("path")) == "founder":
		K.btn(r, "고용 제안", go.bind("company"), "dark", true, 32, 100)
	K.btn(r, "프로필", go.bind("profile:" + who), "dark", true, 32, 100)
	K.btn(foot, "말하기", func():
		var a := await ask(who, [{"label": "할 말 (100자)", "value": "", "max": 100}], "보내기")
		if a.size() == 1 and a[0].strip_edges() != "":
			await act("dm", {"to": who, "body": a[0]}, true), "gold", true, 40, 124)
	K.gap(foot, 16)


func _bubble(m: Dictionary) -> void:
	var me: bool = m["me"]
	var r := K.row(root, 0)
	if me:
		K.push(r)
	var c := K.card(r, "jb_card_blue" if me else "jb_card", 2, Vector4(28, 16, 28, 20))
	(c.get_parent() as Control).size_flags_stretch_ratio = 3.0
	if float(m.get("amount", 0)) > 0:
		K.text(c, "송금 %s" % K.won(m["amount"]), 34, K.GOLD, "b")
	K.text(c, m["body"], 33, K.WHITE, "r", true)
	K.text(c, K.ago(int(m["ago"])), 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_RIGHT if me else HORIZONTAL_ALIGNMENT_LEFT)
	if not me:
		K.push(r)


func _send(who: String) -> void:
	var a := await ask("%s 님에게 송금" % who, [{"label": "보낼 돈(원)", "value": "", "type": "num"}, {"label": "한마디 (안 써도 돼요)", "value": "", "max": 60}], "보내기", "쓸 수 있는 돈 %s. 보낸 돈은 되돌릴 수 없어요." % K.won(maxf(0, float(g.me().get("free", 0)))))
	if a.size() == 2 and int(a[0]) > 0:
		await act("dm", {"to": who, "amount": int(a[0]), "body": a[1]})


func _give(who: String) -> void:
	K.section(root, "어떤 주식을 줄까요?", "신용으로 산 주식은 못 줘요")
	var hs: Array = g.holdings().filter(func(h): return int(h["qty"]) > 0 and int(h["loan"]) == 0)
	if hs.is_empty():
		K.text(root, "줄 수 있는 주식이 없어요.", 31, K.DIM)
	for h in hs:
		var r := K.row(K.card_btn(root, func():
			var a := await ask("%s 주기" % h["name"], [{"label": "몇 주 (가진 것 %s주)" % K.comma(h["qty"]), "value": "", "type": "num"}], "주기", "%s 님에게 줘요. 되돌릴 수 없어요." % who)
			if a.size() == 1 and int(a[0]) > 0:
				var x: Dictionary = await act("dm", {"to": who, "cid": h["id"], "qty": int(a[0])})
				if bool(x.get("ok", false)):
					giving = false
					redraw()))
		K.cut(r, h["name"], 34, K.WHITE, "b")
		K.text(r, "%s주 · %s" % [K.comma(h["qty"]), K.short(float(h["qty"]) * float(h["last"]))], 31, K.SOFT)
