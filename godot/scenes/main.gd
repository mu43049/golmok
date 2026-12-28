extends Control
## 뼈대: 배경 + 지금 화면 + 아래 메뉴 5칸 + 알림 띠. 화면은 link 문자열로 바꾼다("stock:saebyeok").

const K = preload("res://ui/kit.gd")
const Art = preload("res://ui/art.gd")
const UI = preload("res://ui/ui.gd")

const NAV_H := 176.0
const NAV := [["home", "홈", "ji_home", "ic_tab_street"], ["life", "생활", "ji_life", "ic_tab_bag"], ["invest", "투자", "ji_invest", "ic_tab_stock"], ["estate", "부동산", "ji_estate", "ic_app_realestate"], ["company", "회사", "ji_company", "ic_app_company"]]
## 화면 이름 -> [파일, 아래 메뉴에서 켜질 칸]. 파일이 아직 없으면 준비 중 화면이 뜬다.
const PAGES := {
	"home": ["home", "home"], "life": ["life", "life"], "jobs": ["jobs", "life"], "offer": ["offer", "life"], "street": ["street2", "life"],
	"invest": ["invest", "invest"], "stock": ["stock2", "invest"], "futures": ["futures", "invest"], "ipo": ["ipo", "invest"], "estate": ["estate", "estate"],
	"company": ["company", "company"], "bids": ["bids", "company"], "meeting": ["meeting2", "company"], "messenger": ["messenger", "home"], "dm": ["dm", "home"],
	"bank": ["bank", "home"], "news": ["news2", "home"], "rank": ["rank", "home"], "profile": ["profile", "home"], "all": ["all", "home"], "setup": ["setup", ""],
	"work": ["work", "company"],
	"tender": ["tender", "company"], "merge": ["merge", "company"], "capital": ["capital", "company"], "union": ["union", "company"], "supply": ["supply", "company"], "branch": ["branch", "company"], "patent": ["patent", "company"], "option": ["option", "company"],
	"flea": ["flea", "life"], "resell": ["resell", "life"], "delivery": ["delivery", "life"], "alba": ["alba", "life"], "miner": ["miner", "invest"], "index": ["index", "invest"], "loans": ["loans", "home"], "lend": ["lend", "invest"],
	"lotto": ["lotto", "home"], "predict": ["predict", "home"], "map": ["map", "estate"], "season": ["season", "estate"], "city": ["city", "home"],
}

## 알림 글에 이 말이 있으면 띄울 효과 그림
const FX := [["fx_win", ["낙찰!", "일감을 땄어요", "상장 완료", "대표가 됐어요", "승진했어요", "이달의 사원이 됐어요"]], ["fx_lose", ["강제 청산", "퇴거됐어요", "밀려났어요", "망쳤어요", "딴짓을 잡았어요", "딴짓을 일러바쳤어요"]], ["fx_money", ["월급으로", "배당 ", "벌었어요"]], ["fx_stamp_sign", ["서명했어요"]]]

var g: Node
var bg: TextureRect
var holder: Control
var nav: Control
var nav_on: Array = []
var nav_labels: Array = []
var toasts: VBoxContainer
var current := ""
var history: PackedStringArray = []
var _note_seen := -1
var on_title := true


func _ready() -> void:
	theme = K.theme()
	g = get_node("/root/Game")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	bg = TextureRect.new()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	holder = Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_build_nav()
	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toasts.offset_left = 40
	toasts.offset_right = -40
	toasts.offset_top = 40
	toasts.add_theme_constant_override("separation", 10)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toasts)
	var pk := Timer.new()
	pk.wait_time = 8.0
	pk.autostart = true
	pk.timeout.connect(_peek)
	add_child(pk)
	if g._base != g.URL:  # 시험용: 시험 도구가 화면을 바꿀 수 있게 한다. 실제 서버에서는 꺼져 있다
		var tm := Timer.new()
		tm.wait_time = 0.2
		tm.autostart = true
		tm.timeout.connect(func():
			var l := str(JavaScriptBridge.eval("(()=>{const l=window.GM_GO||'';window.GM_GO='';return l})()", true))
			if l != "":
				open(l))
		add_child(tm)
	g.changed.connect(_refresh)
	g.logged_out.connect(_show_login, CONNECT_DEFERRED)
	_show_login()  # 로그인돼 있어도 켤 때는 언제나 타이틀부터


func _dark() -> void:
	if K.has_art("bg_jibun_game"):
		bg.texture = Art.tex("bg_jibun_game")
		bg.modulate = Color.WHITE
	else: # 새 배경이 오기 전에는 옛 야경을 아주 어둡게 깐다
		bg.texture = Art.tex("bg_stock_street")
		bg.modulate = Color(0.16, 0.18, 0.26)


func _build_nav() -> void:
	nav = Control.new()
	nav.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	nav.offset_top = -NAV_H
	add_child(nav)
	var b := TextureRect.new()
	b.texture = Art.tex("jb_navbar")
	b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	nav.add_child(b)
	var r := HBoxContainer.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_theme_constant_override("separation", 0)
	nav.add_child(r)
	for n in NAV:
		var c := Button.new()
		c.flat = true
		c.focus_mode = Control.FOCUS_NONE
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(c)
		var on := TextureRect.new()
		on.texture = Art.tex("jb_navbar_on")
		on.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		on.set_anchors_preset(Control.PRESET_FULL_RECT)
		on.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(on)
		nav_on.append(on)
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_top = 16
		v.offset_bottom = -14
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(v)
		var ic := K.icon(v, n[2] if K.has_art(n[2]) else n[3], 84)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		nav_labels.append(K.text(v, n[1], 29, K.DIM, "b", false, HORIZONTAL_ALIGNMENT_CENTER))
		c.pressed.connect(open.bind(n[0]), CONNECT_DEFERRED)


func open(link: String) -> void:
	if link == "":
		return
	on_title = false
	if link == "company" and g.me().get("path") == "employee":  # 회사원의 "회사" 칸은 내 책상
		link = "work"
	if link == "back":
		link = "home"
		if history.size() > 0:
			link = history[history.size() - 1]
			history.remove_at(history.size() - 1)
	elif current != "" and link != current and current != "setup":
		history.append(current)
		if history.size() > 20:
			history.remove_at(0)
	if link == current:
		return
	current = link
	var nm := link.get_slice(":", 0)
	var arg := link.substr(nm.length() + 1) if link.contains(":") else ""
	var spec: Array = PAGES.get(nm, ["", "home"])
	K.clear(holder)
	_dark()
	nav.visible = nm != "setup"
	for i in NAV.size():
		var sel: bool = NAV[i][0] == spec[1]
		(nav_on[i] as Control).visible = sel
		(nav_labels[i] as Label).add_theme_color_override("font_color", K.GOLD if sel else K.DIM)
	if nm != "stock" and nm != "invest" and nm != "futures":
		g.set_focus("-")
	var path := "res://scenes/%s.gd" % spec[0]
	var page: Control
	if spec[0] != "" and FileAccess.file_exists(path):
		page = load(path).new()
	else:
		page = load("res://scenes/soon.gd").new()
	if "arg" in page:
		page.set("arg", arg)
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	if nav.visible:
		page.offset_bottom = -NAV_H
	page.connect("navigate", open, CONNECT_DEFERRED)
	page.connect("toast", say)
	holder.add_child(page)


func say(msg: String, good: bool = true, link: String = "") -> void:
	K.sfx("alert" if link != "" else ("ok" if good else "bad"))
	while toasts.get_child_count() > 2:
		var o := toasts.get_child(0)
		toasts.remove_child(o)
		o.queue_free()
	var c: VBoxContainer
	if link != "":
		c = K.card_btn(toasts, open.bind(link), "jb_popup", 0, Vector4(34, 22, 34, 26))
	else:
		c = K.card(toasts, "jb_popup" if good else "jb_card_red", 0, Vector4(34, 22, 34, 26))
	K.text(c, msg, 34, K.WHITE, "b", true)
	var p := c.get_parent() as Control
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.6 if link == "" else 4.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.3)
	tw.tween_callback(p.queue_free)


func _refresh() -> void:
	if on_title:
		return
	if g.me().get("path") == null:
		if current != "setup":
			current = ""
			open("setup")
		return
	if current == "" or current == "setup":
		current = ""
		open("home")
	if g.data_view == "home":
		_notes(g.data.get("notes", []))


## 홈이 아닌 화면에 있을 때도 새 알림을 받아 온다
func _peek() -> void:
	if on_title or g.token == "" or g.view == "home" or g.me().get("path") == null:
		return
	var d: Dictionary = await g.rpc_call("gm_sync", {"p_token": g.token, "p_focus": "-", "p_full": false, "p_view": "home", "p_arg": ""})
	if d.get("data") is Dictionary:
		_notes(d["data"].get("notes", []))


func _notes(ns: Array) -> void:
	var top := 0
	for n in ns:
		top = maxi(top, int(n.get("id", 0)))
		if _note_seen >= 0 and int(n.get("id", 0)) > _note_seen and int(n.get("ago", 99)) < 60:
			var s := str(n.get("body", ""))
			say(s, true, str(n.get("link", "")))
			for f in FX:
				if f[1].any(func(w): return s.contains(w)):
					burst(f[0])
					break
	_note_seen = maxi(_note_seen, top)


## 가운데에 크게 터졌다 사라지는 그림
func burst(n: String) -> void:
	K.sfx({"fx_win": "win", "fx_lose": "bad", "fx_money": "coin"}.get(n, "stamp"))
	var r := TextureRect.new()
	r.texture = Art.tex(n)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(400, 400)
	r.pivot_offset = r.size / 2.0
	r.position = (size - r.size) / 2.0
	r.scale = Vector2(0.4, 0.4)
	add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "scale", Vector2(2.3, 2.3), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35)
	tw.tween_property(r, "modulate:a", 0.0, 0.4)
	tw.tween_callback(r.queue_free)


func _show_login() -> void:
	on_title = true
	current = ""
	history.clear()
	_note_seen = -1
	K.clear(holder)
	nav.visible = false
	bg.texture = Art.tex("bg_jibun_title" if K.has_art("bg_jibun_title") else "bg_title")
	bg.modulate = Color.WHITE
	var s: Control = load("res://scenes/login.gd").new()
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.connect("toast", say)
	s.connect("start", func():
		on_title = false
		_refresh(), CONNECT_DEFERRED)
	holder.add_child(s)
