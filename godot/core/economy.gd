class_name Economy
extends RefCounted
## 골목상장 경제 상수와 순수 계산 함수.
## 모든 수치는 기획서의 초기 테스트용 가정이다. 상태를 갖지 않는다.

# 시간: 현실 4시간 = 1영업일
const REAL_SECONDS_PER_BUSINESS_DAY: int = 4 * 60 * 60
const BUSINESS_DAYS_PER_QUARTER: int = 42

# 고물 시세 (원/kg)
const PRICES: Dictionary = {"paper": 120, "scrap": 400, "copper": 2400}

# 택배 상하차
const LOADING_BASE: int = 7000
const LOADING_STREAK_STEP: int = 200
const LOADING_STREAK_MAX: int = 3000
const LOADING_BREAK_PENALTY: int = 1500

# 세금
const TRADE_TAX_BP: int = 20  # 0.2% (1bp = 0.01%)
const CORP_TAX_PCT: int = 10

# 신용 매수(레버리지)
const MARGIN_LEVERAGE: int = 2
const MARGIN_MAINT_PCT: int = 130
const MARGIN_INTEREST_BP_PER_DAY: int = 10  # 영업일당 0.1%
const MARGIN_GRACE_DAYS: int = 3

# 공매도
const SHORT_MARGIN_PCT: int = 50
const SHORT_MAINT_PCT: int = 120
const LENDING_FEE_BP_PER_DAY: int = 10  # 영업일당 0.1%

# 회사
const NEW_SHARE_LIMIT_PCT: int = 20  # 분기당 기존 주식의 20%
const ESCROW_RUNS: int = 12  # 급여 예치금: 12판분
const PRICE_LIMIT_PCT: int = 30  # 영업일당 상하한


## items = [{kind: String, kg: float}] 의 고물상 매입 금액.
## 무게가 아니라 개당 값으로 치는 물건. 선풍기는 고물 값, 카드는 감정 전 최저 값(초기 가정).
const FIXED_ITEM_VALUE: Dictionary = {"fan": 2000, "card": 300}


static func scavenge_value(items: Array) -> int:
	var total: int = 0
	for item: Variant in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var kind: String = str(d.get("kind", ""))
		var kg: float = float(d.get("kg", 0.0))
		if FIXED_ITEM_VALUE.has(kind):
			total += int(FIXED_ITEM_VALUE[kind])
			continue
		if kg <= 0.0 or not PRICES.has(kind):
			continue
		total += int(round(kg * float(PRICES[kind])))
	return total


## 상하차 한 판 수익: 기본 7,000원 + 연속 수당(최대 3,000원) - 파손 변상(기본급의 50%까지).
@warning_ignore("integer_division")
static func loading_pay(streak: int, broken: int) -> int:
	var bonus: int = mini(maxi(streak, 0) * LOADING_STREAK_STEP, LOADING_STREAK_MAX)
	var penalty: int = mini(maxi(broken, 0) * LOADING_BREAK_PENALTY, LOADING_BASE / 2)
	return LOADING_BASE + bonus - penalty


## 주식 거래세 0.2% (원 미만 버림).
@warning_ignore("integer_division")
static func trade_tax(amount: int) -> int:
	if amount <= 0:
		return 0
	return amount * TRADE_TAX_BP / 10000


## 법인세 10%.
@warning_ignore("integer_division")
static func corp_tax(operating_profit: int) -> int:
	if operating_profit <= 0:
		return 0
	return operating_profit * CORP_TAX_PCT / 100


## 전체 의결권의 과반. 10,000주면 5,001주.
@warning_ignore("integer_division")
static func majority_threshold(total_votes: int) -> int:
	return total_votes / 2 + 1


## 24340 -> "24,340원"
static func won(amount: int) -> String:
	return comma(amount) + "원"


## 24340 -> "24,340"
static func comma(amount: int) -> String:
	var negative: bool = amount < 0
	var digits: String = str(absi(amount))
	var out: String = ""
	var count: int = 0
	for i: int in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" + out) if negative else out
