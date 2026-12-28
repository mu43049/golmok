extends Control
## 주주총회 화면: 전광판(찬성·미투표·반대, 가결 기준), 내 의결권, 찬성·반대·기권.

const UI = preload("res://ui/ui.gd")

const COMPANY := "saebyeok"
const BAR_POS := Vector2(130, 500)
const BAR_SIZE := Vector2(820, 40)

var g: Node
var title_label: Label
var yes_label: Label
var pending_label: Label
var no_label: Label
var threshold_label: Label
var bar: Control
var my_label: Label
var msg_label: Label
var buttons: Array = []


func _ready() -> void:
	g = UI.game(self)
	UI.background(self, "bg_meeting_hall")

	title_label = UI.pill(self, "ic_tab_vote", "주주총회", Vector2(240, 190), Vector2(600, 96), 44)

	# 전광판
	UI.panel(self, "ui_board_vote", Vector2(70, 300), Vector2(940, 340), 56)
	UI.label(self, "찬성", Vector2(110, 334), Vector2(280, 60), 44, UI.RED)
	UI.label(self, "미투표", Vector2(400, 334), Vector2(280, 60), 44, UI.YELLOW)
	UI.label(self, "반대", Vector2(690, 334), Vector2(280, 60), 44, UI.BLUE)
	yes_label = UI.label(self, "0", Vector2(110, 390), Vector2(280, 100), 84, UI.RED)
	pending_label = UI.label(self, "0", Vector2(400, 390), Vector2(280, 100), 84, UI.YELLOW)
	no_label = UI.label(self, "0", Vector2(690, 390), Vector2(280, 100), 84, UI.BLUE)
	bar = Control.new()
	bar.position = BAR_POS
	bar.size = BAR_SIZE
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	threshold_label = UI.label(self, "", Vector2(110, 548), Vector2(860, 56), 36, UI.CREAM)

	# 단상 위 세 사람: 창업자, 표를 쥔 직원, 공격자
	UI.image(self, "ch_founder_angry", Vector2(60, 760), Vector2(330, 330))
	UI.image(self, "ch_clerk_worried", Vector2(375, 760), Vector2(330, 330))
	UI.image(self, "ch_player_point", Vector2(690, 760), Vector2(330, 330))

	UI.panel(self, "ui_panel_cream", Vector2(290, 1240), Vector2(500, 100), 40)
	my_label = UI.label(self, "내 의결권 0주", Vector2(290, 1240), Vector2(500, 100), 46, UI.NAVY)

	msg_label = UI.label(self, "", Vector2(60, 1350), Vector2(960, 90), 40, UI.CREAM, HORIZONTAL_ALIGNMENT_CENTER, 10)

	var y := 1450.0
	_vote_button("ui_btn_red", "찬성", Vector2(40, y), "yes")
	_vote_button("ui_btn_blue", "반대", Vector2(380, y), "no")
	_vote_button("ui_btn_gray", "기권", Vector2(720, y), "abstain")

	UI.panel(self, "ui_panel_dark", Vector2(140, 1622), Vector2(800, 84), 36)
	UI.label(self, "기권은 반대와 같은 결과입니다", Vector2(140, 1622), Vector2(800, 84), 36, UI.CREAM)

	if g != null and g.has_signal("changed"):
		g.changed.connect(_refresh)
	_refresh()


func _vote_button(art_name: String, text: String, pos: Vector2, choice: String) -> void:
	var b := UI.button(self, art_name, text, pos, Vector2(320, 150), 60)
	b.pressed.connect(_vote.bind(choice))
	buttons.append(b)


func _refresh() -> void:
	if g == null:
		msg_label.text = "서버에 연결되지 않았습니다"
		return
	var v: Dictionary = g.vote_state(COMPANY)
	var yes := int(v.get("yes", 0))
	var no := int(v.get("no", 0))
	var pending := int(v.get("pending", 0))
	var total := maxi(1, int(v.get("total", yes + no + pending)))
	var threshold := int(v.get("threshold", int(total / 2.0) + 1))
	var closed := bool(v.get("closed", false))

	title_label.text = str(v.get("title", "주주총회"))
	yes_label.text = UI.comma(yes)
	pending_label.text = UI.comma(pending)
	no_label.text = UI.comma(no)
	threshold_label.text = "가결 기준 %s주, %s" % [UI.comma(threshold),
			"찬성이 %s주 더 필요" % UI.comma(threshold - yes) if yes < threshold else "기준을 넘었어요"]
	my_label.text = "내 의결권 %s주" % UI.comma(int(v.get("my_votes", 0)))

	# 막대: 버튼용 색 그림을 길게 늘여 비율만큼 놓는다(찬성 | 미투표 | 반대).
	UI.clear(bar)
	var wy := BAR_SIZE.x * yes / float(total)
	var wp := BAR_SIZE.x * pending / float(total)
	var wn := BAR_SIZE.x * no / float(total)
	if wy >= 2.0:
		UI.panel(bar, "ui_bar_yes", Vector2(0, 0), Vector2(wy, BAR_SIZE.y))
	if wp >= 2.0:
		UI.panel(bar, "ui_bar_pending", Vector2(wy, 0), Vector2(wp, BAR_SIZE.y), 12)
	if wn >= 2.0:
		UI.panel(bar, "ui_bar_no", Vector2(wy + wp, 0), Vector2(wn, BAR_SIZE.y), 12)
	# 가결 기준선 표시
	var tx := BAR_SIZE.x * threshold / float(total)
	UI.panel(bar, "ui_bar_mark", Vector2(tx - 3, -10), Vector2(6, BAR_SIZE.y + 20))

	for b in buttons:
		(b as TextureButton).disabled = closed
		(b as TextureButton).modulate = Color(0.6, 0.6, 0.6) if closed else Color.WHITE
	if closed:
		msg_label.text = "가결: 대표가 해임되었습니다" if bool(v.get("passed", false)) else "부결: 대표가 자리를 지켰습니다"


func _vote(choice: String) -> void:
	if g == null:
		return
	var me: Dictionary = g.me()
	var res: Dictionary = g.cast_vote(me.get("id", ""), COMPANY, choice)
	var text := str(res.get("msg", ""))
	if text == "":
		var word := {"yes": "찬성", "no": "반대", "abstain": "기권"}
		text = ("%s으로 투표했습니다" % word.get(choice, "")) if bool(res.get("ok", false)) else "투표하지 못했습니다"
	msg_label.text = text
	_refresh()
