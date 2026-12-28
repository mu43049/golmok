extends Node
## 온라인 게임 상태. 오토로드 "Game". 화면은 여기 함수만 부르고, 계산은 전부 서버(server/001_core.sql)가 한다.
## 상태는 POLL 초마다 받아 온다. 시장 값은 매번, 순위와 소식과 지갑은 FULL_EVERY번에 한 번 받는다.

signal changed
signal logged_out
signal bell(note: Dictionary)

const URL := "https://llbaxqescgbwaihrirjh.supabase.co"
const KEY := "sb_publishable_TFoNeiPlDPjqu0dkXIR7hw_VkEx-uIg"
const POLL := 1.0
const FULL_EVERY := 5
const COMPANY := "saebyeok"

var token := ""
var focus := "-"  # 종목 id면 그 종목의 상세, ""면 전 종목 목록, "-"면 시장 값을 받지 않는다
var state: Dictionary = {}
var ready_state := false
var open_detail := false  # 시장 화면을 열 때 목록 대신 지금 종목의 상세부터 보여 준다
var _base := URL
var _wait := 0.0
var _busy := false
var _closes_ms := 0
var _polls := 0
var _want_full := true
var last_error := ""
var _pref := {}
var view := ""        # 지금 화면 이름(gm_sync의 p_view)
var view_arg := ""
var data: Dictionary = {}   # 그 화면의 값
var data_view := ""
var data_arg := ""


func _ready() -> void:
	if OS.has_feature("web"):
		var alt := str(JavaScriptBridge.eval("window.GM_API||''", true))
		if alt != "":
			_base = alt
		token = str(JavaScriptBridge.eval("(()=>{try{return localStorage.getItem('golmok_token')||''}catch(e){return ''}})()", true))
	elif FileAccess.file_exists("user://token"):
		token = FileAccess.get_file_as_string("user://token")


func _process(delta: float) -> void:
	if token == "" or _busy:
		return
	_wait -= delta
	if _wait <= 0.0:
		pull()


func _save_token(t: String) -> void:
	token = t
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.setItem('golmok_token',%s)}catch(e){}" % JSON.stringify(t), true)
	else:
		var f := FileAccess.open("user://token", FileAccess.WRITE)
		if f != null:
			f.store_string(t)


## 이 기기에만 남는 작은 설정(내 캐릭터 고르기)
func pref(k: String, v: String = "") -> String:
	if not _pref.has(k) and OS.has_feature("web"):
		_pref[k] = str(JavaScriptBridge.eval("(()=>{try{return localStorage.getItem('jibun_%s')||''}catch(e){return ''}})()" % k, true))
	if v != "":
		_pref[k] = v
		if OS.has_feature("web"):
			JavaScriptBridge.eval("try{localStorage.setItem('jibun_%s','%s')}catch(e){}" % [k, v], true)
	return str(_pref.get(k, ""))


## 서버 함수를 부른다. 언제나 {ok:bool, msg:String, ...}를 돌려준다.
func rpc_call(fn: String, args: Dictionary) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = 12.0
	h.accept_gzip = false  # 브라우저가 이미 압축을 풀어 준다. 켜 두면 큰 응답을 한 번 더 풀다가 실패한다
	add_child(h)
	var bad := {"ok": false, "msg": "연결이 잠시 끊겼어요. 다시 해 주세요."}
	if h.request(_base + "/rest/v1/rpc/" + fn, ["Content-Type: application/json", "apikey: " + KEY], HTTPClient.METHOD_POST, JSON.stringify(args)) != OK:
		h.queue_free()
		return bad
	var r: Array = await h.request_completed
	h.queue_free()
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS or int(r[1]) != 200:
		bad["msg"] += " (%d-%d)" % [int(r[0]), int(r[1])]
		return bad
	var d: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not d is Dictionary:
		bad["msg"] += " (내용 %d)" % (r[3] as PackedByteArray).size()
		return bad
	if d.get("auth", true) == false:
		logout()
	return d


func _act(fn: String, args: Dictionary) -> Dictionary:
	args["p_token"] = token
	var d: Dictionary = await rpc_call(fn, args)
	_want_full = true
	await pull()
	return d


## 자세히 볼 종목을 바꾸고 바로 받아 온다.
func set_focus(id: String) -> void:
	if id == focus:
		return
	focus = id
	state.erase("focus")
	changed.emit()
	if id != "-":
		await pull()


func pull() -> void:
	while _busy:
		await get_tree().process_frame
	if token == "":
		return
	_busy = true
	var used := token
	var asked := focus
	var full := _want_full or _polls % FULL_EVERY == 0
	_polls += 1
	var d: Dictionary = await rpc_call("gm_sync", {"p_token": token, "p_focus": focus, "p_full": full, "p_view": view, "p_arg": view_arg})
	_busy = false
	_wait = POLL
	if used != token or not bool(d.get("ok", false)):
		last_error = str(d.get("msg", ""))
		return
	last_error = ""
	if full:
		_want_full = false
	# 키별로 합친다. 짧은 응답에 없는 순위, 소식, 지갑, 안건은 직전 값을 그대로 둔다.
	for k: String in d.keys():
		if k == "focus" and asked != focus:
			continue  # 그 사이 다른 종목으로 바꿨으면 옛 종목 값은 버린다
		if k == "view" or k == "arg" or k == "data":
			continue
		state[k] = d[k]
	if d.has("vote") and d["vote"] is Dictionary:
		_closes_ms = Time.get_ticks_msec() + int(d["vote"].get("closes_in", 0)) * 1000
	if d.get("data") is Dictionary and str(d.get("view")) == view and str(d.get("arg")) == view_arg:
		data = d["data"]
		data_view = view
		data_arg = view_arg
	ready_state = true
	changed.emit()


## 화면을 바꾸면 부른다. 새 화면의 값을 바로 받아 온다.
func set_view(v: String, arg: String = "") -> void:
	view = v
	view_arg = arg
	data_view = "?"
	if token != "" and v != "":
		pull()


## 서버에 행동을 보낸다. 끝나면 화면 값을 새로 받는다.
func act(fn: String, p: Dictionary = {}) -> Dictionary:
	var d: Dictionary = await rpc_call("gm_do", {"p_token": token, "p_fn": fn, "p": p})
	_want_full = true
	await pull()
	return d


func enter(is_new: bool, nm: String, pw: String) -> Dictionary:
	var d: Dictionary = await rpc_call("gm_join" if is_new else "gm_login", {"p_name": nm, "p_pw": pw})
	if bool(d.get("ok", false)):
		state = {}
		_want_full = true
		_save_token(str(d["token"]))
		await pull()
		if not ready_state:  # 들어왔는데 첫 상태를 못 받았다. 멈춘 화면으로 두지 않고 이유를 보여 준다
			return {"ok": false, "msg": last_error if last_error != "" else "소식을 받지 못했어요. 다시 해 주세요."}
	return d


func logout() -> void:
	_save_token("")
	state = {}
	ready_state = false
	logged_out.emit()


# ---------------------------------------------------------------- 조회

func me() -> Dictionary:
	return state.get("me", {"name": "", "cash": 0, "free": 0, "net_worth": 0})


## 전 종목 한 줄씩: [{id, name, kind:"stock"|"coin", last, ref, tick}]
func market() -> Array:
	return state.get("market", [])


## 고물 시세: [{id, name, unit, price, ref}]
func goods() -> Array:
	return state.get("goods", [])


## 고물 시세를 {id: price}로
func prices() -> Dictionary:
	var out := {}
	for e in goods():
		out[str(e.get("id"))] = int(e.get("price", 0))
	return out


## 지금 보는 종목의 자세한 값. 아직 못 받았으면 빈 Dictionary.
func focus_data() -> Dictionary:
	var f: Variant = state.get("focus")
	return f if f is Dictionary else {}


## 주총 화면이 새벽상회 대표 이름을 읽는다.
func company(_id: String = COMPANY) -> Dictionary:
	return {"ceo": state.get("saebyeok_ceo")}


## 지금 보는 종목의 내 계좌: {qty, loan, short_qty, called}
func pos() -> Dictionary:
	var p: Variant = focus_data().get("pos")
	return p if p is Dictionary else {}


## 지금 보는 종목에 걸어 둔 내 주문
func orders() -> Array:
	var o: Variant = focus_data().get("orders")
	return o if o is Array else []


func order_book(_id: String = COMPANY) -> Dictionary:
	var f := focus_data()
	return {"asks": f.get("asks", []), "bids": f.get("bids", []), "last": int(f.get("last", 0))}


## 종목별 보유: [{id, name, kind, qty, loan, short_qty, last}]
func holdings() -> Array:
	return state.get("holdings", [])


## 안건이 한 번도 없었으면 빈 Dictionary
func vote_state(_id: String = COMPANY) -> Dictionary:
	var v: Variant = state.get("vote")
	return v if v is Dictionary else {}


func vote_seconds() -> int:
	return maxi(0, int(ceil((_closes_ms - Time.get_ticks_msec()) / 1000.0)))


## {list:[{rank,name,net_worth,online,me}], mine, count, online}
func ranking() -> Dictionary:
	return state.get("ranking", {})


func chats() -> Array:
	return state.get("chat", [])


func feed() -> Array:
	return state.get("feed", [])


# ---------------------------------------------------------------- 행동

func scavenge_start() -> Dictionary:
	return await rpc_call("gm_scavenge_start", {"p_token": token})


func scavenge_finish(run: String, placed: Array) -> Dictionary:
	return await _act("gm_scavenge_finish", {"p_run": run, "p_placed": placed})


func place_order(company_id: String, side: String, price: int, qty: int, mode: String) -> Dictionary:
	return await _act("gm_order", {"p_company": company_id, "p_side": side, "p_price": price, "p_qty": qty, "p_mode": mode})


func cancel_orders(company_id: String) -> Dictionary:
	return await _act("gm_cancel", {"p_company": company_id})


func propose(company_id: String) -> Dictionary:
	return await _act("gm_propose", {"p_company": company_id})


func cast_vote(company_id: String, choice: String) -> Dictionary:
	return await _act("gm_vote", {"p_company": company_id, "p_choice": choice})


func chat(text: String) -> Dictionary:
	return await _act("gm_chat", {"p_body": text})
