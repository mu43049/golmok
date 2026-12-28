extends Control
## 골목 화면: 배경, 주인공, 오늘 시세, "수색 시작" 버튼.

signal start_scavenge
signal open_stock

const UI = preload("res://ui/ui.gd")

var g: Node
var price_label: Label


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_street_night")
	# 주인공은 가게 앞 도로 위에 선다(배경 그림의 빈 도로 구간).
	UI.image(self, "ch_player_walk_cart", Vector2(290, 1010), Vector2(480, 480))
	# 오늘 고물 시세
	var top := 190.0 - floorf(global_position.y * 0.7)  # 긴 화면에서는 위쪽 정보 줄을 따라 올라간다
	UI.panel(self, "ui_panel_dark", Vector2(40, top), Vector2(1000, 96), 40)
	price_label = UI.label(self, "", Vector2(60, top), Vector2(960, 96), 38, UI.CREAM)
	# 가게를 누르면 그 회사의 증권 화면이 열린다(거리에서 종목으로).
	var shop := TextureButton.new()
	shop.position = Vector2(170, 330)
	shop.size = Vector2(740, 520)
	shop.ignore_texture_size = true
	add_child(shop)
	shop.pressed.connect(func(): open_stock.emit())
	var b := UI.button(self, "ui_btn_orange", "수색 시작", Vector2(230, 1530), Vector2(620, 165), 72, "ic_search")
	b.pressed.connect(func(): start_scavenge.emit())
	if g != null and g.has_signal("changed"):
		g.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if g == null:
		price_label.text = "시세 정보를 불러올 수 없음"
		return
	var p: Dictionary = g.prices()
	price_label.text = "오늘 시세(kg)  폐지 %s  고철 %s  구리선 %s" % [
		UI.won(int(p.get("paper", 0))), UI.won(int(p.get("scrap", 0))), UI.won(int(p.get("copper", 0)))]
