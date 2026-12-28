extends "res://ui/page.gd"
## 아직 만들지 않은 화면


func build(_d: Dictionary) -> void:
	K.title(root, "준비 중")
	K.text(root, "이 화면은 아직 만들고 있어요.", 34, K.DIM)
	K.btn(root, "뒤로", go.bind("back"), "dark")
