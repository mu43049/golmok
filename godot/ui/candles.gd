extends Control
## 봉 차트: 봉, 이동평균선 5와 20, 거래량, 현재가 선, 내 평균 단가 선
const K = preload("res://ui/kit.gd")
const UP := Color("f04452")
const DN := Color("3182f6")
var cs: Array = []   # [[t, o, h, l, c, v], ...]
var last := 0.0
var mark := 0.0      # 0보다 크면 이 가격에 금색 선
var mark_text := ""
var group := 1       # 몇 분을 한 봉으로 묶을지
var shown := 60


func set_data(a: Array, now_price: float) -> void:
	last = now_price
	cs = []
	if group <= 1:
		cs = a.duplicate()
	else:
		for x in a:
			var t := int(x[0]) / (60 * group)
			if cs.is_empty() or int(cs[-1][0]) != t:
				cs.append([t, x[1], x[2], x[3], x[4], x[5]])
			else:
				var y: Array = cs[-1]
				y[2] = maxf(y[2], x[2])
				y[3] = minf(y[3], x[3])
				y[4] = x[4]
				y[5] = float(y[5]) + float(x[5])
	queue_redraw()


func _ma(n: int, i: int) -> float:
	var s := 0.0
	var k := 0
	for j in range(maxi(0, i - n + 1), i + 1):
		s += float(cs[j][4])
		k += 1
	return s / k


func _draw() -> void:
	var n := mini(shown, cs.size())
	if n < 2:
		draw_string(K.font("r"), Vector2(20, size.y / 2), "차트를 모으는 중이에요", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, K.DIM)
		return
	var from := cs.size() - n
	var lo := last
	var hi := last
	var vm := 1.0
	for i in range(from, cs.size()):
		lo = minf(lo, float(cs[i][3]))
		hi = maxf(hi, float(cs[i][2]))
		vm = maxf(vm, float(cs[i][5]))
	if mark > 0.0 and mark > lo * 0.97 and mark < hi * 1.03:
		lo = minf(lo, mark)
		hi = maxf(hi, mark)
	if hi <= lo:
		hi = lo + 1.0
	var w := size.x - 130.0
	var ph := size.y * 0.76
	var vh := size.y * 0.18
	var y := func(p: float) -> float: return 24.0 + (ph - 40.0) * (hi - p) / (hi - lo)
	var f := K.font("r")
	for i in 4:
		var p := hi - (hi - lo) * i / 3.0
		var yy: float = y.call(p)
		draw_line(Vector2(0, yy), Vector2(w, yy), Color(1, 1, 1, 0.07), 1.5)
		draw_string(f, Vector2(w + 12, yy + 9), K.comma(p), HORIZONTAL_ALIGNMENT_LEFT, 118, 25, K.DIM)
	var st := w / n
	for i in n:
		var c: Array = cs[from + i]
		var x := st * (i + 0.5)
		var col := UP if float(c[4]) >= float(c[1]) else DN
		draw_line(Vector2(x, y.call(float(c[2]))), Vector2(x, y.call(float(c[3]))), col, 2.0)
		var a: float = y.call(maxf(c[1], c[4]))
		var b: float = y.call(minf(c[1], c[4]))
		draw_rect(Rect2(x - st * 0.36, a, st * 0.72, maxf(2.0, b - a)), col)
		var v := vh * float(c[5]) / vm
		draw_rect(Rect2(x - st * 0.36, size.y - 6.0 - v, st * 0.72, v), Color(col, 0.55))
	for m in [[5, K.GOLD], [20, K.PURPLE]]:
		var pts := PackedVector2Array()
		for i in n:
			if from + i >= mini(m[0], cs.size()) - 1:
				pts.append(Vector2(st * (i + 0.5), y.call(_ma(m[0], from + i))))
		if pts.size() > 1:
			draw_polyline(pts, m[1], 2.5, true)
	if mark > 0.0 and mark >= lo and mark <= hi:
		var my: float = y.call(mark)
		draw_dashed_line(Vector2(0, my), Vector2(w, my), K.GOLD, 2.0, 10.0)
		draw_string(f, Vector2(8, my - 8), mark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, K.GOLD)
	var ly: float = y.call(last)
	var lc := UP if float(cs[-1][4]) >= float(cs[-1][1]) else DN
	draw_dashed_line(Vector2(0, ly), Vector2(w, ly), lc, 2.0, 8.0)
	draw_rect(Rect2(w + 4, ly - 19, 126, 38), lc)
	draw_string(K.font("b"), Vector2(w + 12, ly + 9), K.comma(last), HORIZONTAL_ALIGNMENT_LEFT, 114, 25, Color.WHITE)
