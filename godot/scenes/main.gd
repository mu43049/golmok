extends Control
## 뼈대 화면: 위쪽 정보 줄(현금, 친구 순위) + 가운데 화면 + 아래 탭 5개.

const UI = preload("res://ui/ui.gd")
const Street = preload("res://scenes/street.gd")
const Scavenge = preload("res://scenes/scavenge.gd")
const Stock = preload("res://scenes/stock.gd")
const Meeting = preload("res://scenes/meeting.gd")
const Info = preload("res://scenes/info.gd")
const News = preload("res://scenes/news.gd")
const Login = preload("res://scenes/login.gd")

const TAB_H := 180.0
const TABS := [
	{"id": "street", "label": "골목", "icon": "ic_tab_street"},
	{"id": "news", "label": "소식", "icon": "ic_app_news"},
	{"id": "stock", "label": "증권", "icon": "ic_tab_stock"},
	{"id": "vote", "label": "주총", "icon": "ic_tab_vote"},
	{"id": "wallet", "label": "지갑", "icon": "ic_tab_wallet"},
]

var g: Node
var content: Control
var hud: Control
var tabbar: Control
var tab_back: Control
var cash_label: Label
var rank_label: Label
var tab_marks: Array = []
var tab_glows: Array = []
var current := ""


func _ready() -> void:
	theme = UI.font_theme()
	g = UI.game(self)
	content = Control.new()
	content.size = Vector2(1080, 1920)
	add_child(content)
	_build_hud()
	_build_tabbar()
	get_viewport().size_changed.connect(_layout)
	_layout()
	g.changed.connect(_refresh)
	g.logged_out.connect(_show_login, CONNECT_DEFERRED)
	if g.token == "":
		_show_login()
	else:
		hud.visible = false
		tabbar.visible = false
		UI.background(content, "bg_street_night")
		UI.label(content, "골목으로 가는 중", Vector2(0, 1500), Vector2(1080, 100), 56, UI.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 12)


## 1080×1920 칸을 화면 가운데에 두고, 탭은 화면 맨 아래에 붙인다.
func _layout() -> void:
	var v := get_viewport_rect().size
	var o := ((v - Vector2(1080, 1920)) / 2.0).max(Vector2.ZERO).floor()
	content.position = o
	hud.position = Vector2(o.x, floorf(o.y * 0.3))
	tabbar.position = Vector2(o.x, v.y - TAB_H)
	tab_back.position = Vector2(-o.x, 0)
	tab_back.size = Vector2(v.x, TAB_H) / tab_back.scale
	for r in get_tree().get_nodes_in_group("full_bg"):
		UI.fit_background(r, r.get_parent())


func _build_hud() -> void:
	hud = Control.new()
	hud.size = Vector2(1080, 200)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	cash_label = UI.pill(hud, "ic_coin", "0원", Vector2(40, 56), Vector2(430, 100), 50)
	rank_label = UI.pill(hud, "ic_trophy", "-위", Vector2(610, 56), Vector2(430, 100), 46)


func _build_tabbar() -> void:
	tabbar = Control.new()
	tabbar.position = Vector2(0, 1920 - TAB_H)
	tabbar.size = Vector2(1080, TAB_H)
	add_child(tabbar)
	tab_back = UI.panel(tabbar, "ui_tabbar", Vector2.ZERO, Vector2(1080, TAB_H), 24)
	var w := 1080.0 / TABS.size()
	for i in TABS.size():
		var t: Dictionary = TABS[i]
		var b := TextureButton.new()
		b.position = Vector2(w * i, 0)
		b.size = Vector2(w, TAB_H)
		b.ignore_texture_size = true
		tabbar.add_child(b)
		tab_glows.append(UI.panel(b, "ui_tab_selected", Vector2.ZERO, Vector2(w, TAB_H)))
		UI.image(b, t["icon"], Vector2((w - 96) / 2.0, 14), Vector2(96, 96))
		var l := UI.label(b, t["label"], Vector2(0, 112), Vector2(w, 54), 36, UI.CREAM)
		tab_marks.append(l)
		b.pressed.connect(show_tab.bind(t["id"]), CONNECT_DEFERRED)


func show_tab(id: String) -> void:
	if id == current:
		return
	current = id
	UI.clear(content)
	hud.visible = true
	tabbar.visible = true
	if id != "stock":
		g.set_focus("-")
	var screen  # 화면마다 스크립트가 달라 형을 고정하지 않는다
	match id:
		"street":
			screen = Street.new()
			screen.start_scavenge.connect(_open_scavenge, CONNECT_DEFERRED)
			screen.open_news.connect(show_tab.bind("news"), CONNECT_DEFERRED)
			screen.open_stock.connect(show_tab.bind("stock"), CONNECT_DEFERRED)
		"stock":
			screen = Stock.new()
		"vote":
			screen = Meeting.new()
		"news":
			screen = News.new()
		_:
			screen = Info.new()
	screen.size = Vector2(1080, 1920)
	content.add_child(screen)
	for i in TABS.size():
		var on: bool = TABS[i]["id"] == id
		(tab_glows[i] as Control).visible = on
		(tab_marks[i] as Label).add_theme_color_override("font_color", UI.YELLOW if on else UI.CREAM)


func _open_scavenge() -> void:
	current = "scavenge"
	g.set_focus("-")
	UI.clear(content)
	tabbar.visible = false
	hud.visible = false
	var s := Scavenge.new()
	s.size = Vector2(1080, 1920)
	s.finished.connect(show_tab.bind("street"), CONNECT_DEFERRED)
	content.add_child(s)


func _refresh() -> void:
	cash_label.text = UI.won(int(g.me().get("cash", 0)))
	var r: Dictionary = g.ranking()
	rank_label.text = "%d명 중 %d위" % [int(r.get("count", 0)), int(r.get("mine", 0))]
	if current == "":
		show_tab("street")


## 로그인 전에는 첫 화면만 보여 준다.
func _show_login() -> void:
	current = ""
	UI.clear(content)
	hud.visible = false
	tabbar.visible = false
	var s := Login.new()
	s.size = Vector2(1080, 1920)
	content.add_child(s)
