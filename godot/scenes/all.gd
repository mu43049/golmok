extends "res://ui/page.gd"
## 전체 메뉴. [이름, 링크, 유저끼리 실시간인가]. 링크가 비면 준비 중이다.

const GROUPS := [
	["생활", [["자기계발", "life"], ["내 집", "life"], ["이사", "life"], ["은행", "bank"], ["송금", "messenger:people", true], ["중고장터", ""]]],
	["직장·부업", [["내 자리", "jobs"], ["연봉 협상", "messenger:offer", true], ["이직", "jobs", true], ["밑바닥 일", "street"], ["배달 콜", ""], ["리셀", ""]]],
	["투자", [["주식", "invest", true], ["코인", "invest", true], ["선물", "futures", true], ["공모주 청약", "ipo", true], ["예금", "bank"], ["신용·공매도", "bank"], ["채굴기", ""], ["지수 상품", ""]]],
	["부동산", [["법원 경매", "estate", true], ["폐창고 입찰", "estate", true], ["내 건물 임대", "estate:mine", true], ["상권 지도", ""]]],
	["회사", [["내 사무실", "company"], ["수주 입찰", "bids", true], ["직원 고용", "company", true], ["설비", "company"], ["NPC 채용", "company"], ["상장", "company"], ["공급·운송 계약", ""], ["노조", ""]]],
	["회사 키우기", [["사무실 이전", "company"], ["업종 바꾸기", "company"], ["배당", "company"], ["개인회생", "bank"], ["지점", ""], ["특허", ""], ["자사주·증자", ""]]],
	["경영권", [["주주총회", "meeting", true], ["공약", "meeting", true], ["표 위임", "meeting", true], ["공개매수", ""], ["합병", ""]]],
	["사람", [["메신저", "messenger", true], ["포장마차", "messenger:pub", true], ["순위 9종", "rank", true], ["내 프로필", "profile:", true], ["스카우트", "messenger:people", true], ["소문 게시판", "news:rumor", true], ["관전 채팅", "meeting", true]]],
	["기록과 놀이", [["소식", "news"], ["실적 발표", "news"], ["업종 수요", "news:ind"], ["복권", ""], ["경기 예측", ""], ["신도시 시즌", ""]]],
]


func _init() -> void:
	view_name = ""


func _extra_sig() -> String:
	return str(g.me().get("name", ""))


func build(_d: Dictionary) -> void:
	var live := K.has_art("ji_live")
	K.title(root, "전체 메뉴", "" if live else "초록 글자는 유저끼리 실시간", K.GREEN)
	if live:
		var h := K.row(root, 8)
		K.icon(h, "ji_live", 32)
		K.text(h, "유저끼리 실시간", 28, K.DIM)
	for gp in GROUPS:
		K.section(root, gp[0])
		var gr := K.grid(root, 4, 10)
		for it in gp[1]:
			var link := str(it[1])
			if link == "profile:":
				link += str(g.me().get("name", ""))
			var on: bool = it.size() > 2 and it[2]
			var pad := Vector4(8, 10, 8, 14)
			var c: VBoxContainer
			if link == "":
				c = K.card(gr, "jb_inset", 0, pad)
			else:
				c = K.card_btn(gr, go.bind(link), "jb_card", 0, pad)
			c.custom_minimum_size = Vector2(0, 88)
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			if on and live:
				K.icon(c, "ji_live", 26).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			K.cut(c, it[0], 30, K.DIM if link == "" else (K.GREEN if on and not live else K.WHITE), "r" if link == "" else "b", HORIZONTAL_ALIGNMENT_CENTER)
			if link == "":
				K.text(c, "준비 중", 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
				(c.get_parent() as Control).modulate.a = 0.6
