class_name Margin
extends RefCounted
## 신용 매수(레버리지)와 공매도의 계산. 상태 없음.
## 기획서 검산표:
##   신용: 자기 돈 400,000 + 대출 400,000 으로 400주(2,000원) -> 반대매매 선 1,300원
##   공매도: 300주를 600,000원에 매도, 증거금 300,000원 -> 강제 환매 선 2,500원

const EconomyScript = preload("res://core/economy.gd")


## 자기 돈으로 빌릴 수 있는 최대 금액 (자기 돈의 2배까지 매수 = 같은 금액만큼 대출).
static func max_loan(own_cash: int) -> int:
	return maxi(own_cash, 0) * (EconomyScript.MARGIN_LEVERAGE - 1)


## 담보 비율(%) = 평가액 / 대출. 대출이 없으면 -1.
@warning_ignore("integer_division")
static func collateral_ratio_pct(qty: int, price: int, loan: int) -> int:
	if loan <= 0:
		return -1
	return qty * price * 100 / loan


## 반대매매 선: 평가액이 대출의 130%가 되는 주가(올림). 이 가격 "미만"이면 반대매매 대상.
@warning_ignore("integer_division")
static func margin_call_price(qty: int, loan: int) -> int:
	if qty <= 0 or loan <= 0:
		return 0
	var denom: int = 100 * qty
	return (loan * EconomyScript.MARGIN_MAINT_PCT + denom - 1) / denom


## 담보 비율이 130% 미만인가.
static func is_margin_call(qty: int, price: int, loan: int) -> bool:
	if loan <= 0:
		return false
	return qty * price * 100 < loan * EconomyScript.MARGIN_MAINT_PCT


## 신용 계좌에 남는 내 돈 = 평가액 - 대출.
static func margin_equity(qty: int, price: int, loan: int) -> int:
	return qty * price - loan


## 영업일 이자 (대출의 0.1% × 일수).
@warning_ignore("integer_division")
static func margin_interest(loan: int, business_days: int) -> int:
	if loan <= 0 or business_days <= 0:
		return 0
	return loan * EconomyScript.MARGIN_INTEREST_BP_PER_DAY * business_days / 10000


## 공매도 증거금: 매도 금액의 50%.
@warning_ignore("integer_division")
static func short_required_margin(amount: int) -> int:
	if amount <= 0:
		return 0
	return amount * EconomyScript.SHORT_MARGIN_PCT / 100


## 강제 환매 선: (매도 대금 + 증거금) / (1.2 × 수량) (버림). 이 가격을 "초과"하면 강제 환매 대상.
@warning_ignore("integer_division")
static func short_force_price(qty: int, proceeds: int, margin: int) -> int:
	if qty <= 0:
		return 0
	return (proceeds + margin) * 100 / (EconomyScript.SHORT_MAINT_PCT * qty)


## 담보 비율이 120% 미만인가.
static func is_short_forced(qty: int, price: int, proceeds: int, margin: int) -> bool:
	if qty <= 0:
		return false
	return (proceeds + margin) * 100 < EconomyScript.SHORT_MAINT_PCT * qty * price


## 주식 대여료 (빌린 금액의 0.1% × 일수).
@warning_ignore("integer_division")
static func lending_fee(amount: int, business_days: int) -> int:
	if amount <= 0 or business_days <= 0:
		return 0
	return amount * EconomyScript.LENDING_FEE_BP_PER_DAY * business_days / 10000


## 공매도 손익 = 수량 × (매도가 - 환매가) - 대여료.
static func short_pnl(qty: int, sell_price: int, cover_price: int, fee: int) -> int:
	return qty * (sell_price - cover_price) - fee
