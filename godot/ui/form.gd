extends RefCounted
## 글자 입력 창. 웹 페이지(index.html)의 입력 창을 띄운다. 폰 자판과 한글 입력이 그대로 된다.
## 돌려주는 값: 적은 글자 배열, 그만두면 빈 배열.

static func ask(from: Node, kind: String) -> PackedStringArray:
	if not OS.has_feature("web"):
		return PackedStringArray()
	JavaScriptBridge.eval("window.gmAsk(%s)" % JSON.stringify(kind), true)
	while from.is_inside_tree():
		await from.get_tree().create_timer(0.1).timeout
		var r := str(JavaScriptBridge.eval("window.gmTake()", true))
		if r != "":
			var v: Variant = JSON.parse_string(r)
			return PackedStringArray(v) if v is Array else PackedStringArray()
	return PackedStringArray()
