extends RefCounted
## 그림 찾기. res://assets/art/<name>.png 가 있으면 그 그림을, 없으면 회색 자리표시를 돌려준다.
## 사용: const Art = preload("res://ui/art.gd")  →  Art.tex("ui_btn_orange")

static var _cache: Dictionary = {}


static func path_of(art_name: String) -> String:
	return "res://assets/art/%s.png" % art_name


static func has(art_name: String) -> bool:
	var p := path_of(art_name)
	return ResourceLoader.exists(p) or FileAccess.file_exists(p)


static func tex(art_name: String) -> Texture2D:
	if _cache.has(art_name):
		return _cache[art_name]
	var p := path_of(art_name)
	var t: Texture2D = null
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	if t == null and FileAccess.file_exists(p):
		# 아직 임포트되지 않은 PNG도 읽는다.
		var img := Image.load_from_file(p)
		if img != null:
			t = ImageTexture.create_from_image(img)
	if t == null:
		# 그림이 아직 없을 때의 자리표시(회색 단색). 실제 그림을 넣으면 사라진다.
		var ph := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		ph.fill(Color(0.52, 0.54, 0.62, 0.9))
		t = ImageTexture.create_from_image(ph)
	_cache[art_name] = t
	return t
