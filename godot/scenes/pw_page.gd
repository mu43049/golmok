extends "res://ui/page.gd"
## 회사와 경영권 화면 여덟 개가 같이 쓰는 도우미

const FACES := ["ch_boss_m_sit", "ch_boss_f_sit", "ch_staff_sales", "ch_worker_happy", "ch_staff_num", "ch_boss_m_happy", "ch_staff_craft", "ch_boss_f_happy"]


## 한 줄로 이어 붙인 막대. parts = [[비율, 색]], mark는 세로 선 자리(0~1)
class Bar extends Control:
	var parts: Array = []
	var mark := -1.0

	func _draw() -> void:
		draw_style_box(K.box("jb_bar_bg"), Rect2(Vector2.ZERO, size))
		var x := 0.0
		for p in parts:
			var w := size.x * float(p[0])
			if w > 0.0:
				draw_rect(Rect2(x, 4, maxf(2.0, w - 3.0), size.y - 8), p[1])
			x += w
		if mark >= 0.0:
			draw_rect(Rect2(size.x * mark - 3, -6, 6, size.y + 12), K.WHITE)


func bar(parent: Node, parts: Array, h: float = 44, mark: float = -1.0) -> void:
	var b := Bar.new()
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.parts = parts
	b.mark = mark
	parent.add_child(b)


## 막대 조각 이름표 한 줄
func legend(parent: Node, col: Color, s: String, right: String, rcol: Color = K.WHITE) -> void:
	var r := K.row(parent)
	var dot := ColorRect.new()
	dot.color = col
	dot.custom_minimum_size = Vector2(22, 22)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(dot)
	K.cut(r, s, 31, K.SOFT)
	K.text(r, right, 31, rcol, "b")


func head(s: String, art: String, note: String, right: String = "", back: String = "company", back_name: String = "회사") -> void:
	var top := K.row(root)
	K.btn(top, "← " + back_name, go.bind(back), "dark", false, 31, 92)
	K.push(top)
	K.text(top, right, 32, K.GREEN, "b")
	K.title(root, s, "", K.SOFT, art)
	if note != "":
		K.text(root, note, 30, K.SOFT, "r", true)


func face_of(nm: String, npc: bool = false) -> String:
	if npc:
		return "ch_npc_banker" if nm.contains("펀드") else "ch_npc_scout"
	return FACES[absi(hash(nm)) % FACES.size()]


## 사람 얼굴과 이름 두 줄. 돌려주는 가로 줄에 버튼이나 시계를 더 붙인다
func person(parent: Node, nm: String, sub: String, npc: bool = false, scol: Color = K.DIM, size: float = 104) -> HBoxContainer:
	var r := K.row(parent)
	K.portrait(r, face_of(nm, npc), size)
	var v := K.col(r, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	K.cut(v, nm, 38, K.WHITE, "b")
	K.cut(v, sub, 28, scol)
	return r


func num(s: Variant) -> int:
	return int(str(s).replace(",", "").strip_edges())


func n(d: Dictionary, k: String) -> float:
	return float(d[k]) if d.get(k) != null else 0.0


func yes(d: Dictionary, k: String) -> bool:
	return d.get(k) == true


func empty(s: String, sub: String = "") -> void:
	var c := K.card(root, "jb_card", 8)
	K.text(c, s, 36, K.WHITE, "b", true)
	if sub != "":
		K.text(c, sub, 30, K.SOFT, "r", true)


## 유저 이름을 한 번에 고르는 줄. cb(이름)
func people(parent: Node, list: Array, cb: Callable) -> void:
	var gr := K.grid(parent, 4, 10)
	for p in list:
		var c := K.card_btn(gr, cb.bind(str(p["name"])), "jb_inset", 0, Vector4(8, 10, 8, 12))
		K.portrait(c, face_of(str(p["name"])), 96).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		K.cut(c, p["name"], 29, K.WHITE, "b", HORIZONTAL_ALIGNMENT_CENTER)
		K.text(c, "접속 중" if yes(p, "online") else "자리 비움", 26, K.GREEN if yes(p, "online") else K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
