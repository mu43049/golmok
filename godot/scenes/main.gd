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
}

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
	if g.token == "":
		_show_login()
	else:
		_dark()
		nav.visible = false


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
	if g.me().get("path") == null:
		if current != "setup":
			current = ""
			open("setup")
		return
	if current == "" or current == "setup":
		current = ""
		open("home")
	# 새 알림은 어느 화면에 있든 위에 띄운다
	if g.data_view == "home":
		var top := 0
		for n in g.data.get("notes", []):
			top = maxi(top, int(n.get("id", 0)))
			if _note_seen >= 0 and int(n.get("id", 0)) > _note_seen and int(n.get("ago", 99)) < 60:
				say(str(n.get("body", "")), true, str(n.get("link", "")))
		_note_seen = maxi(_note_seen, top)


func _show_login() -> void:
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
	holder.add_child(s)
