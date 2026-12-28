extends Control
## 골목 화면: 배경, 주인공, 최근 소식, "수색 시작" 버튼.

signal start_scavenge
signal open_stock
signal open_news

const UI = preload("res://ui/ui.gd")

var g: Node
var price_label: Label
var goods_labels: Array = []


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_street_night")
	UI.image(self, "prop_sign_saebyeok", Vector2(242, 321), Vector2(598, 224))  # 빈 간판 위에 회사 간판을 건다
	# 주인공은 가게 앞 도로 위에 선다(배경 그림의 빈 도로 구간).
	UI.image(self, "ch_player_walk_cart", Vector2(270, 960), Vector2(540, 540))
	# 골목 소식 한 줄
	var top := 190.0 - floorf(global_position.y * 0.7)  # 긴 화면에서는 위쪽 정보 줄을 따라 올라간다
	UI.panel(self, "ui_panel_dark", Vector2(40, top), Vector2(1000, 96), 40)
	price_label = UI.label(self, "", Vector2(60, top), Vector2(960, 92), 38, UI.CREAM)
	price_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var strip := TextureButton.new()
	strip.position = Vector2(40, top)
	strip.size = Vector2(1000, 96)
	strip.ignore_texture_size = true
	add_child(strip)
	strip.pressed.connect(func(): open_news.emit())
	# 고물 시세 줄(kg당). 매초 바뀐다.
	UI.panel(self, "ui_panel_dark", Vector2(40, top + 104), Vector2(1000, 84), 40)
	goods_labels = UI.goods_strip(self, Vector2(60, top + 104), Vector2(960, 80), 36)
	# 가게를 누르면 그 회사의 증권 화면이 열린다(거리에서 종목으로).
	var shop := TextureButton.new()
	shop.position = Vector2(170, 330)
	shop.size = Vector2(740, 620)
	shop.ignore_texture_size = true
	add_child(shop)
	shop.pressed.connect(_open_shop)
	var b := UI.button(self, "ui_btn_orange", "수색 시작", Vector2(230, 1530), Vector2(620, 165), 72, "ic_search")
	b.pressed.connect(func(): start_scavenge.emit())
	if g != null and g.has_signal("changed"):
		g.changed.connect(_refresh)
	_refresh()


func _open_shop() -> void:
	g.open_detail = true
	g.set_focus("saebyeok")
	open_stock.emit()


## 가장 최근 소식이나 대화 한 줄. 누르면 소식 화면으로 간다.
func _refresh() -> void:
	UI.goods_update(goods_labels, g.goods())
	var f: Array = g.feed()
	if f.is_empty():
		price_label.text = "아직 조용한 골목"
		return
	var e: Dictionary = f[f.size() - 1]
	var t := ("속보  " if e.get("kind") == "news" else str(e.get("who")) + "  ") + str(e.get("body"))
	price_label.text = t if t.length() <= 27 else t.substr(0, 26) + "..."
