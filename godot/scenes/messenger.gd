extends "res://ui/page.gd"
## 메신저: 답을 기다리는 제안, 대화 목록, 사람 목록, 포장마차(전체 대화)

const NAME_COL := [K.GOLD, K.BLUE, K.RED, K.GREEN, K.PURPLE]

var arg := "":
	set(v):
		arg = v
		if v in ["offer", "room", "people", "pub"]:
			tab = v
var tab := "offer"


func _init() -> void:
	view_name = "messenger"


func _chats() -> Array:
	return g.chats().slice(-20)


func _extra_sig() -> String:
	return str(_chats()) + str(g.ranking().get("online", 0))


func build(d: Dictionary) -> void:
	var os: Array = d.get("offers", [])
	var wait := os.filter(func(o): return o["mine"]).size()
	K.title(root, "메신저", "접속 %d명" % int(g.ranking().get("online", 0)), K.GREEN, "ji_messenger")
	K.tabs(root, [["offer", "제안함" + (" %d" % wait if wait > 0 else "")], ["room", "대화"], ["people", "사람"], ["pub", "포장마차"]], tab, func(id):
		tab = id
		scroll.scroll_vertical = 0
		redraw())
	match tab:
		"offer":
			_offers(os)
		"room":
			_rooms(d.get("rooms", []))
		"people":
			_people(d.get("people", []))
		"pub":
			_pub(_chats())
	if tab == "offer":
		_rooms(d.get("rooms", []).slice(0, 4))
		_pub(_chats().slice(-5))


func _offers(os: Array) -> void:
	K.section(root, "제안함", "%d건" % os.size())
	if os.is_empty():
		K.text(root, "진행 중인 제안이 없어요.", 31, K.DIM)
	for o in os:
		var r := K.row(K.card_btn(root, go.bind("offer:%d" % int(o["id"])), "jb_card_gold" if o["mine"] else "jb_card"))
		K.icon(r, "ji_contract", 68)
		var v := K.col(r, 0)
		K.text(v, "연봉 협상 · 내가 답할 차례" if o["mine"] else "연봉 협상 · 상대 답을 기다려요", 27, K.GOLD if o["mine"] else K.DIM, "b")
		K.cut(v, "%s: 월 %s" % [o["name"], K.short(o["wage"])], 35, K.WHITE, "b")
		K.timer(r, int(o["left"]), 28, K.DIM)


func _rooms(rs: Array) -> void:
	K.section(root, "대화")
	if rs.is_empty():
		K.text(root, "아직 나눈 대화가 없어요. 사람 칸에서 말을 걸어 보세요.", 31, K.DIM, "r", true)
	for x in rs:
		var r := K.row(K.card_btn(root, go.bind("dm:" + str(x["name"]))))
		var v := K.col(r, 0)
		K.text(v, x["name"], 34, K.WHITE, "b")
		K.cut(v, x["body"], 30, K.SOFT)
		if x["online"] == true:
			K.text(r, "접속 중", 28, K.GREEN, "b")


func _people(ps: Array) -> void:
	K.section(root, "사람", "누르면 프로필이 열려요")
	if ps.is_empty():
		K.text(root, "아직 아무도 없어요.", 31, K.DIM)
	for p in ps:
		var r := K.row(K.card_btn(root, go.bind("profile:" + str(p["name"]))))
		var v := K.col(r, 0)
		var h := K.row(v, 10)
		K.text(h, p["name"], 34, K.WHITE, "b")
		if p["online"] == true:
			K.text(h, "접속 중", 27, K.GREEN, "b")
		K.cut(v, p["what"], 28, K.DIM)
		K.btn(r, "메시지", go.bind("dm:" + str(p["name"])), "dark", false, 31, 96)


func _pub(cs: Array) -> void:
	K.section(root, "포장마차", "모두가 듣는 자리")
	var c := K.card(root, "jb_card", 10)
	if cs.is_empty():
		K.text(c, "아직 조용해요. 첫 마디를 던져 보세요.", 30, K.DIM)
	for m in cs:
		var r := K.row(c, 12)
		var n := K.text(r, m["who"], 31, K.GOLD if m.get("me") == true else NAME_COL[absi(hash(m["who"])) % NAME_COL.size()], "b")
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		K.text(r, m["body"], 31, K.WHITE, "r", true)
	K.btn(c, "말하기", func():
		var a := await ask("포장마차", [{"label": "할 말 (80자)", "value": "", "max": 80}], "보내기")
		if a.size() == 1 and a[0].strip_edges() != "":
			var x: Dictionary = await g.chat(a[0])
			if not bool(x.get("ok", false)):
				toast.emit(str(x.get("msg", "")), false), "gold", true, 34, 100)
