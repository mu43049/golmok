extends "res://ui/page.gd"
## 전체 메뉴. [이름, 링크, 유저끼리 실시간인가]. 링크가 비면 준비 중이다.

const Main = preload("res://scenes/main.gd")
const GROUPS := [
	["생활", [["자기계발", "life"], ["내 집", "life"], ["이사", "life"], ["은행", "bank"], ["송금", "messenger:people", true], ["중고장터", "flea", true]]],
	["직장·부업", [["내 책상", "work", true], ["연봉 협상", "messenger:offer", true], ["이직", "jobs", true], ["밑바닥 일", "street"], ["배달 콜", "delivery", true], ["알바", "alba"], ["리셀", "resell", true]]],
	["투자", [["주식", "invest", true], ["코인", "invest", true], ["선물", "futures", true], ["공모주 청약", "ipo", true], ["예금", "bank"], ["신용·공매도", "bank"], ["유저 대출", "loans", true], ["주식 대여", "lend", true], ["채굴기", "miner"], ["지수 상품", "index", true]]],
	["부동산", [["법원 경매", "estate", true], ["폐창고 입찰", "estate", true], ["내 건물 임대", "estate:mine", true], ["상권 지도", "map", true]]],
	["회사", [["내 사무실", "company"], ["수주 입찰", "bids", true], ["직원 고용", "company", true], ["설비", "company"], ["NPC 채용", "company"], ["상장", "company"], ["공급·운송 계약", "supply", true], ["노조", "union", true]]],
	["회사 키우기", [["사무실 이전", "company"], ["업종 바꾸기", "company"], ["배당", "company"], ["개인회생", "bank"], ["환생", "!reborn"], ["지점", "branch"], ["특허", "patent", true], ["자사주·증자", "capital", true]]],
	["경영권", [["주주총회", "meeting", true], ["공약", "meeting", true], ["표 위임", "meeting", true], ["스톡옵션", "option", true], ["공개매수", "tender", true], ["합병", "merge", true]]],
	["사람", [["메신저", "messenger", true], ["포장마차", "messenger:pub", true], ["순위 9종", "rank", true], ["내 프로필", "profile:", true], ["스카우트", "messenger:people", true], ["소문 게시판", "news:rumor", true], ["관전 채팅", "meeting", true]]],
	["기록과 놀이", [["소식", "news"], ["실적 발표", "news"], ["업종 수요", "news:ind"], ["복권", "lotto", true], ["경기 예측", "predict", true], ["신도시 시즌", "season", true], ["도시 사건", "city"]]],
]

const IC := {"자기계발": "ji_ac_study", "내 집": "ji_estate", "이사": "ji_home", "은행": "ji_bank", "송금": "ji_cash", "중고장터": "ind_shop", "내 책상": "ji_staff", "알바": "ind_retail", "유저 대출": "ji_loan", "주식 대여": "ji_cash", "도시 사건": "ji_alert", "스톡옵션": "ji_contract", "연봉 협상": "ji_contract", "이직": "ji_scout", "밑바닥 일": "ji_ac_street", "배달 콜": "ind_logistics", "리셀": "ind_fashion", "주식": "ji_invest", "코인": "ji_coin", "선물": "ji_time", "공모주 청약": "ji_star", "예금": "ji_ps_saver", "신용·공매도": "ji_loan", "채굴기": "ind_it", "지수 상품": "ind_finance", "법원 경매": "ji_gavel", "폐창고 입찰": "ji_lock", "내 건물 임대": "ind_realtor", "상권 지도": "ind_retail", "내 사무실": "ji_company", "수주 입찰": "ji_bid", "직원 고용": "ji_staff", "설비": "ji_equip", "NPC 채용": "ji_ps_network", "상장": "ji_invest", "공급·운송 계약": "ind_logistics", "노조": "ji_st_sales", "사무실 이전": "ji_estate", "업종 바꾸기": "ji_demand", "배당": "ji_cash", "환생": "ji_time", "개인회생": "ji_ps_heart", "지점": "ind_retail", "특허": "ji_ac_license", "자사주·증자": "ind_finance", "주주총회": "ji_vote", "공약": "ji_st_talk", "표 위임": "ji_st_sales", "공개매수": "ji_cash", "합병": "ji_st_sales", "메신저": "ji_messenger", "포장마차": "ind_cafe", "순위 9종": "ji_rank", "내 프로필": "ji_ps_worker", "스카우트": "ji_scout", "소문 게시판": "ji_rumor", "관전 채팅": "ji_ps_sense", "소식": "ji_news", "실적 발표": "ji_st_num", "업종 수요": "ji_demand", "복권": "ji_star", "경기 예측": "ji_ps_sense", "신도시 시즌": "ind_build"}


func _init() -> void:
	view_name = ""


func _extra_sig() -> String:
	return str(g.me().get("name", ""))


func build(_d: Dictionary) -> void:
	var live := K.has_art("ji_live")
	K.title(root, "전체 메뉴", "" if live else "초록 글자는 유저끼리 실시간", K.GREEN, "ji_all")
	if live:
		var h := K.row(root, 8)
		K.icon(h, "ji_live", 32)
		K.text(h, "유저끼리 실시간", 28, K.DIM)
	for gp in GROUPS:
		K.section(root, gp[0])
		var gr := K.grid(root, 4, 10)
		for it in gp[1]:
			var link := str(it[1])
			var spec: Array = Main.PAGES.get(link.get_slice(":", 0), [""])
			if link != "" and link[0] != "!" and not FileAccess.file_exists("res://scenes/%s.gd" % spec[0]):
				link = ""
			if link == "profile:":
				link += str(g.me().get("name", ""))
			var on: bool = it.size() > 2 and it[2]
			var pad := Vector4(8, 10, 8, 14)
			var c: VBoxContainer
			if link == "":
				c = K.card(gr, "jb_inset", 0, pad)
			else:
				c = K.card_btn(gr, reborn if link == "!reborn" else go.bind(link), "jb_card", 0, pad)
			c.custom_minimum_size = Vector2(0, 168)
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			K.icon(c, IC.get(it[0], ""), 84).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			if on and live:
				var lv := K.icon(c.get_parent(), "ji_live", 38)
				lv.size_flags_horizontal = Control.SIZE_SHRINK_END
				lv.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			K.cut(c, it[0], 30, K.DIM if link == "" else (K.GREEN if on and not live else K.WHITE), "r" if link == "" else "b", HORIZONTAL_ALIGNMENT_CENTER)
			if link == "":
				K.text(c, "준비 중", 26, K.DIM, "r", false, HORIZONTAL_ALIGNMENT_CENTER)
				(c.get_parent() as Control).modulate.a = 0.6
