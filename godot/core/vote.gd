class_name Vote
extends RefCounted
## 주주총회 안건 하나. 기준일 명부를 고정하고 전체 의결권의 과반으로 판정한다.
## 기권과 미투표는 찬성에 들어가지 않으므로 결과는 반대와 같다.

const EconomyScript = preload("res://core/economy.gd")

const YES: String = "yes"
const NO: String = "no"
const ABSTAIN: String = "abstain"

var title: String = ""
var company_id: String = ""
var total: int = 0
var record: Dictionary = {}  # 기준일 명부: 주주 id -> 의결권(int). 이후 매매와 무관하다.
var choices: Dictionary = {}  # 주주 id -> "yes"/"no"/"abstain"
var closed: bool = false
var passed: bool = false


## 안건을 연다. holders는 기준일 시점의 주주별 보유이며 사본으로 고정한다.
func open(p_title: String, p_company_id: String, holders: Dictionary, p_total: int) -> void:
	title = p_title
	company_id = p_company_id
	record = {}
	for key: Variant in holders.keys():
		var qty: int = int(holders[key])
		if qty > 0:
			record[str(key)] = qty
	total = p_total
	choices = {}
	closed = false
	passed = false


## 한 주주의 의결권 수.
func votes_of(holder_id: String) -> int:
	return int(record.get(holder_id, 0))


## 투표한다. 마감 전에는 바꿀 수 있다.
func cast(holder_id: String, choice: String) -> Dictionary:
	if closed:
		return {"ok": false, "msg": "이미 마감된 표결이에요."}
	if choice != YES and choice != NO and choice != ABSTAIN:
		return {"ok": false, "msg": "찬성, 반대, 기권 중에서 골라 주세요."}
	if votes_of(holder_id) <= 0:
		return {"ok": false, "msg": "기준일 주주 명부에 없어 이번 표결권이 없어요."}
	choices[holder_id] = choice
	return {"ok": true, "msg": "투표했어요."}


func _tally(choice: String) -> int:
	var sum: int = 0
	for key: Variant in choices.keys():
		if str(choices[key]) == choice:
			sum += votes_of(str(key))
	return sum


func yes_count() -> int:
	return _tally(YES)


func no_count() -> int:
	return _tally(NO)


func abstain_count() -> int:
	return _tally(ABSTAIN)


## 아직 투표하지 않은 의결권.
func pending_count() -> int:
	var cast_sum: int = 0
	for key: Variant in choices.keys():
		cast_sum += votes_of(str(key))
	var listed: int = 0
	for key2: Variant in record.keys():
		listed += int(record[key2])
	return listed - cast_sum


## 가결 기준: 전체 의결권의 과반. 10,000주면 5,001주.
func threshold() -> int:
	return EconomyScript.majority_threshold(total)


## 지금 마감하면 가결인가.
func would_pass() -> bool:
	return yes_count() >= threshold()


## 마감하고 가결 여부를 돌려준다.
func close() -> bool:
	if not closed:
		passed = would_pass()
		closed = true
	return passed


func choice_of(holder_id: String) -> String:
	return str(choices.get(holder_id, ""))
