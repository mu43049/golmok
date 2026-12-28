extends Control
## 주주총회 화면. 진행 중인 안건이 있으면 투표, 없으면 안건 내기.

const UI = preload("res://ui/ui.gd")

const COMPANY := "saebyeok"
const BAR_POS := Vector2(130, 500)
const BAR_SIZE := Vector2(820, 40)

var g: Node
var layer: Control
var time_label: Label
var note := ""
var busy := false


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_meeting_hall")
	UI.image(self, "ch_hangyeol_angry", Vector2(60, 760), Vector2(330, 330))
	UI.image(self, "ch_seoa_worried", Vector2(375, 760), Vector2(330, 330))
	UI.image(self, "ch_player_point", Vector2(690, 760), Vector2(330, 330))
	layer = Control.new()
	layer.size = Vector2(1080, 1920)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	g.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if time_label != null:
		var s: int = g.vote_seconds()
		time_label.text = "마감까지 %d:%02d" % [int(s / 60.0), s % 60] if s > 0 else "표를 세는 중"


func _refresh() -> void:
	UI.clear(layer)
	time_label = null
	var v: Dictionary = g.vote_state(COMPANY)
	var live := not v.is_empty() and not bool(v.get("closed", true))
	var ceo: Variant = g.company().get("ceo")
	UI.pill(layer, "ic_tab_vote", "대표  " + (str(ceo) if ceo != null else "공석"), Vector2(240, 190), Vector2(600, 96), 44)
	UI.panel(layer, "ui_board_vote", Vector2(70, 300), Vector2(940, 340))
	if v.is_empty():
		UI.label(layer, "아직 나온 안건이 없어요", Vector2(110, 340), Vector2(860, 130), 60, UI.YELLOW)
		UI.label(layer, "대표를 바꾸고 싶으면 안건을 내 보세요", Vector2(110, 480), Vector2(860, 90), 40, UI.CREAM)
	else:
		_board(v)
	if live:
		UI.panel(layer, "ui_panel_cream", Vector2(240, 1235), Vector2(600, 100))
		UI.label(layer, "내 의결권 %s주" % UI.comma(int(v.get("my_votes", 0))), Vector2(240, 1235), Vector2(600, 94), 46, UI.NAVY)
		var word: String = {"yes": "찬성", "no": "반대", "abstain": "기권"}.get(str(v.get("my_choice", "")), "")
		_note(note if note != "" else ("내 선택은 %s. 마감 전에는 바꿀 수 있어요" % word if word != "" else "표를 던져 주세요"))
		_vote_button("ui_btn_red", "찬성", 40, "yes")
		_vote_button("ui_btn_blue", "반대", 380, "no")
		_vote_button("ui_btn_gray", "기권", 720, "abstain")
		_foot("일반 주주는 유저 표가 많은 쪽을 따라가요")
	else:
		_note(note if note != "" else ("" if v.is_empty() else ("가결됐어요. 대표가 바뀌었어요" if bool(v.get("passed")) else "부결됐어요. 대표가 자리를 지켰어요")))
		UI.button(layer, "ui_btn_orange", "대표 해임안 내기", Vector2(240, 1450), Vector2(600, 150), 56).pressed.connect(_propose, CONNECT_DEFERRED)
		_foot("새벽상회 100주부터 낼 수 있어요. 가결되면 낸 사람이 대표")


func _note(t: String) -> void:
	UI.label(layer, t, Vector2(60, 1345), Vector2(960, 90), 40, UI.CREAM, HORIZONTAL_ALIGNMENT_CENTER, 12)


func _foot(t: String) -> void:
	UI.panel(layer, "ui_panel_dark", Vector2(70, 1622), Vector2(940, 84))
	UI.label(layer, t, Vector2(80, 1622), Vector2(920, 80), 34, UI.CREAM)


func _board(v: Dictionary) -> void:
	var yes := int(v.get("yes", 0))
	var no := int(v.get("no", 0))
	var abstain := int(v.get("abstain", 0))
	var pending := int(v.get("pending", 0))
	var total := maxi(1, int(v.get("total", 1)))
	var need := int(v.get("threshold", 0))
	var closed := bool(v.get("closed", false))
	UI.label(layer, "찬성", Vector2(110, 334), Vector2(280, 60), 44, UI.RED)
	UI.label(layer, "남은 표", Vector2(400, 334), Vector2(280, 60), 44, UI.YELLOW)
	UI.label(layer, "반대", Vector2(690, 334), Vector2(280, 60), 44, UI.BLUE)
	UI.label(layer, UI.comma(yes), Vector2(110, 390), Vector2(280, 100), 84, UI.RED)
	UI.label(layer, UI.comma(pending), Vector2(400, 390), Vector2(280, 100), 84, UI.YELLOW)
	UI.label(layer, UI.comma(no), Vector2(690, 390), Vector2(280, 100), 84, UI.BLUE)
	var x := BAR_POS.x
	for part in [["ui_bar_yes", yes], ["ui_bar_pending", pending], ["ui_btn_gray", abstain], ["ui_bar_no", no]]:
		var w := BAR_SIZE.x * int(part[1]) / float(total)
		if w >= 2.0:
			UI.panel(layer, part[0] if part[0] != "ui_btn_gray" else "ui_tabbar", Vector2(x, BAR_POS.y), Vector2(w, BAR_SIZE.y))
		x += w
	UI.panel(layer, "ui_bar_mark", Vector2(BAR_POS.x + BAR_SIZE.x * need / float(total) - 3, BAR_POS.y - 10), Vector2(6, BAR_SIZE.y + 20))
	UI.label(layer, "%s주부터 가결" % UI.comma(need) + ("   기권 %s주" % UI.comma(abstain) if abstain > 0 else ""), Vector2(110, 548), Vector2(860, 56), 36, UI.CREAM)
	if closed:
		UI.image(layer, "fx_stamp_pass" if bool(v.get("passed")) else "fx_stamp_fail", Vector2(290, 600), Vector2(500, 250))
	else:
		time_label = UI.label(layer, "", Vector2(140, 655), Vector2(800, 70), 52, UI.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 12)


func _vote_button(art_name: String, text: String, x: float, choice: String) -> void:
	UI.button(layer, art_name, text, Vector2(x, 1450), Vector2(320, 150), 60).pressed.connect(_send.bind(choice), CONNECT_DEFERRED)


func _send(choice: String) -> void:
	if busy:
		return
	busy = true
	var d: Dictionary = await g.cast_vote(COMPANY, choice)
	_done(d)


func _propose() -> void:
	if busy:
		return
	busy = true
	var d: Dictionary = await g.propose(COMPANY)
	_done(d)


func _done(d: Dictionary) -> void:
	busy = false
	if not is_inside_tree():
		return
	note = "" if bool(d.get("ok", false)) else str(d.get("msg", ""))
	_refresh()
	note = ""
