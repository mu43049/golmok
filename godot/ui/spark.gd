extends Control
## 목록에 들어가는 작은 선 차트
var _p: PackedVector2Array = []
var _c := Color.WHITE
var _sig := ""


func set_points(v: Array, c: Color) -> void:
	var s := str(v) + str(c)
	if s == _sig or v.size() < 2:
		return
	_sig = s
	_c = c
	var lo := INF
	var hi := -INF
	for x in v:
		lo = minf(lo, float(x))
		hi = maxf(hi, float(x))
	var h := custom_minimum_size.y - 8.0
	_p = PackedVector2Array()
	for i in v.size():
		_p.append(Vector2(i * custom_minimum_size.x / (v.size() - 1), 4.0 + (h * (hi - float(v[i])) / (hi - lo) if hi > lo else h / 2.0)))
	queue_redraw()


func _draw() -> void:
	if _p.size() > 1:
		draw_polyline(_p, _c, 3.5, true)
