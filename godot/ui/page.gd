extends Control
## 모든 화면의 바탕. 이 파일을 extends 하고 build(d)만 쓰면 된다.
## - view_name / view_arg: 서버 gm_sync에 물어볼 화면 이름과 값. 1초마다 새 값 d가 온다.
## - build(d): root(세로 칸)에 K.* 로 내용을 쌓는다. d가 바뀔 때마다 비우고 다시 부른다. 스크롤 자리는 지켜진다.
## - redraw(): 내 화면 안의 상태(탭, 입력값)를 바꾼 뒤 부르면 마지막 d로 다시 그린다.
## - await act("bid", {...}): 서버에 행동을 보내고 알림 띠로 결과를 보여 준다. 돌려주는 것은 {ok, msg, ...}
## - go("stock:saebyeok"): 다른 화면으로 간다. go("back")은 뒤로.
## - await ask("제목", [{label, value, type}], "확인"): 입력 창. 그만두면 빈 배열.

const K = preload("res://ui/kit.gd")

signal navigate(link: String)
signal toast(msg: String, good: bool)

var g: Node
var view_name := ""
var view_arg := ""
var root: VBoxContainer
var scroll: ScrollContainer
var foot: VBoxContainer  # 아래에 붙어 있는 칸(주문 버튼 등). 안 쓰면 비어 있다
var last: Dictionary = {}
var _sig := ""
var _dirty := false
var _acting := false


func _ready() -> void:
	g = get_node("/root/Game")
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 40
	v.offset_right = -40
	v.offset_top = 0
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	root = K.col(scroll, 14)
	foot = K.col(v, 10)
	g.changed.connect(_on_data)
	g.set_view(view_name, view_arg)
	if view_name == "":
		_on_data()
	else:
		K.gap(root, 30)
		K.text(root, "불러오는 중", 32, K.DIM)


func build(_d: Dictionary) -> void:
	pass


func _on_data() -> void:
	if view_name != "":
		if g.data_view != view_name or g.data_arg != view_arg:
			return
		last = g.data
	var s := str(last) + _extra_sig()
	if s != _sig:
		_sig = s
		_dirty = true


## 서버 값 말고도 다시 그려야 하는 값이 있으면 문자열로 돌려준다
func _extra_sig() -> String:
	return ""


func redraw() -> void:
	_dirty = true


func _process(_dt: float) -> void:
	if _dirty and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and (view_name == "" or not last.is_empty()):
		_dirty = false
		var y := scroll.scroll_vertical
		K.clear(root)
		K.clear(foot)
		K.gap(root, 26)
		build(last)
		K.gap(root, 40)
		_keep.call_deferred(y)
	var now := Time.get_ticks_msec()
	for l in get_tree().get_nodes_in_group("jb_timer"):
		var t: String = str(l.get_meta("fmt")) % K.clock(int(ceil((int(l.get_meta("until")) - now) / 1000.0)))
		if l.text != t:
			l.text = t
	for l in get_tree().get_nodes_in_group("jb_ticker"):
		l.text = str(l.get_meta("fmt")) % K.won(float(l.get_meta("v0")) + float(l.get_meta("rate")) * (now - int(l.get_meta("t0"))) / 1000.0)


func _keep(y: int) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = y


## 다른 화면으로 가는 그림 단추 묶음. items = [[이름, 링크, 그림], ...]
func menu(items: Array, cols: int = 4) -> void:
	var gr := K.grid(root, cols, 10)
	for it in items:
		var c := K.card_btn(gr, go.bind(str(it[1])), "jb_card", 2, Vector4(6, 12, 6, 14))
		K.icon(c, str(it[2]), 74).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.cut(c, str(it[0]), 28, K.WHITE, "b", HORIZONTAL_ALIGNMENT_CENTER)


func go(link: String) -> void:
	navigate.emit(link)


func act(fn: String, p: Dictionary = {}, quiet: bool = false) -> Dictionary:
	if _acting:
		return {"ok": false, "msg": ""}
	_acting = true
	var d: Dictionary = await g.act(fn, p)
	_acting = false
	var m := str(d.get("msg", ""))
	if m != "" and not (quiet and bool(d.get("ok", false))):
		toast.emit(m, bool(d.get("ok", false)))
	return d


## fields: [{label:"금액", value:"10000", type:"num"|"text", max:20}]. 숫자는 콤마 없이 돌려준다.
func ask(head: String, fields: Array, ok_text: String = "확인", note: String = "") -> PackedStringArray:
	if not OS.has_feature("web"):
		return PackedStringArray()
	JavaScriptBridge.eval("window.gmAsk(%s)" % JSON.stringify({"title": head, "note": note, "ok": ok_text, "fields": fields}), true)
	while is_inside_tree():
		await get_tree().create_timer(0.1).timeout
		var r := str(JavaScriptBridge.eval("window.gmTake()", true))
		if r != "":
			var v: Variant = JSON.parse_string(r)
			return PackedStringArray(v) if v is Array else PackedStringArray()
	return PackedStringArray()


## 환생: 전부 지우는 일이라 "환생"이라고 직접 적어야 한다
func reborn() -> void:
	var a := await ask("환생", [{"label": "정말 하려면 '환생'이라고 적으세요", "value": "", "max": 4}], "환생하기", "돈, 주식, 건물, 회사, 직장, 능력치가 모두 사라지고 능력치 고르기부터 다시 시작해요. 이름과 대화만 남아요. 되돌릴 수 없어요.")
	if a.size() != 1:
		return
	if a[0] != "환생":
		toast.emit("'환생'이라고 적어야 해요.", false)
		return
	await act("reborn")


## 되돌릴 수 없는 일을 누르기 전에 묻는다. 두 번 눌러야 실행된다.
func confirm(head: String, note: String, ok_text: String) -> bool:
	return (await ask(head, [], ok_text, note)).size() > 0
