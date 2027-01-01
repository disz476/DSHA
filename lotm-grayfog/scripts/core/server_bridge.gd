extends Node
## ServerBridge —— 灰雾之下（v1.2.7）统一云端/服务器接口层（Autoload 名：ServerBridge）。
##
## 给服务器对接方（人类或另一个 AI）的约定：
## 1. 全异步 HTTP（基于 HTTPRequest），不阻塞主线程；离线或服务器不可达时回调返回
##    {"ok": false, "code": "network_error" | "timeout", "message": "..."}，绝不卡游戏。
## 2. 鉴权使用请求头 Authorization: Bearer <token>；登录/注册/游客登录自动保存 token 到
##    user://server_bridge.cfg。所有响应统一为 JSON Dictionary，至少包含 ok 与 message。
## 3. 所有方法最后一个可选参数 callback: Callable 形如 func(res: Dictionary) -> void，
##    同时也会发出 request_completed(endpoint, ok, status_code, data) 信号。
## 4. 云端存档用字节级字符串 payload_json + sha256 校验完整性，revision 做乐观并发控制：
##    409 冲突返回 code="revision_conflict" 与 server_revision，不会自动覆盖别人/别的设备进度。
## 5. 专属口令只以 POST body {"phrase": ...} 发往服务端校验，绝不写日志、不落盘原文。
## 6. 默认服务地址可在 user://server_bridge.cfg、set_server_url() 或 data/meta/meta.json
##    的 authority_server_url 设置；留空则一切走离线逻辑。

signal connection_changed(online: bool, base_url: String)
signal account_changed(logged_in: bool, player_id: String, username: String)
signal request_completed(endpoint: String, ok: bool, status_code: int, data: Dictionary)
signal cloud_save_completed(slot: int, direction: String, ok: bool, message: String)
signal server_notice(text: String)

const CONFIG_PATH := "user://server_bridge.cfg"
const CLIENT_VERSION := "1.2.7"
const API_PREFIX := "/api/v1"
const MAX_CONCURRENT := 4
const DEFAULT_TIMEOUT_SEC := 10.0
const HEARTBEAT_INTERVAL_SEC := 60.0

var base_url: String = ""
var token: String = ""
var player_id: String = ""
var username: String = ""
var nickname: String = ""
var device_id: String = ""
var authority_token: String = ""
var authority_expires_at: float = 0.0

var online: bool = false
var last_rtt_ms: int = 0
var last_error: String = ""
var requests_sent: int = 0
var requests_failed: int = 0
var heartbeats_sent: int = 0
var heartbeat_enabled: bool = true

var _req_seq: int = 0
var _active: Dictionary = {}       # id -> {http, endpoint, cb, started, timed_out}
var _queue: Array = []             # [{path, method, body, use_auth, cb}]
var _hb_accum: float = 0.0
var _last_probe_ok: bool = false


func _ready() -> void:
	name = "ServerBridge"
	_load_config()
	if base_url == "" and MetaProgress != null:
		base_url = MetaProgress.authority_server_url()
	# 启动后后台探活（不阻塞首屏）
	probe_server(func(_r: Dictionary): pass)


func _process(delta: float) -> void:
	if heartbeat_enabled and token != "" and base_url != "":
		_hb_accum += delta
		if _hb_accum >= HEARTBEAT_INTERVAL_SEC:
			_hb_accum = 0.0
			send_heartbeat(func(_r: Dictionary): pass)
	# 兜底清理超过 timeout + 4s 仍悬挂的请求节点
	var now_ms := Time.get_ticks_msec()
	var dead: Array = []
	for k in _active.keys():
		var info: Dictionary = _active[k]
		if now_ms - int(info.get("started", now_ms)) > int((DEFAULT_TIMEOUT_SEC + 4.0) * 1000.0):
			dead.append(k)
	for k in dead:
		_finish_request(k, HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray(), {"ok": false, "code": "timeout", "message": "请求超时（服务器未及时响应）。"})


# ------------------------------------------------------------------ 配置与状态

func set_server_url(url: String) -> void:
	base_url = url.strip_edges().rstrip("/")
	_save_config()
	probe_server(func(_r: Dictionary): pass)


func server_url() -> String:
	if base_url != "":
		return base_url
	if MetaProgress != null:
		return MetaProgress.authority_server_url()
	return ""


func has_account() -> bool:
	return token != "" and player_id != ""


func has_authority_token() -> bool:
	return authority_token != "" and (authority_expires_at <= 0.0 or Time.get_unix_time_from_system() < authority_expires_at)


func status_info() -> Dictionary:
	return {
		"base_url": server_url(), "online": online, "logged_in": has_account(),
		"player_id": player_id, "username": username, "nickname": nickname,
		"last_rtt_ms": last_rtt_ms, "last_error": last_error,
		"active_requests": _active.size(), "queued_requests": _queue.size(),
		"requests_sent": requests_sent, "requests_failed": requests_failed,
		"authority_token_valid": has_authority_token(),
	}


func _load_config() -> void:
	var cf := ConfigFile.new()
	if cf.load(CONFIG_PATH) != OK:
		if device_id == "":
			device_id = "dev_" + _rand_hex(16)
			_save_config()
		return
	base_url = str(cf.get_value("server", "base_url", ""))
	token = str(cf.get_value("auth", "token", ""))
	player_id = str(cf.get_value("auth", "player_id", ""))
	username = str(cf.get_value("auth", "username", ""))
	nickname = str(cf.get_value("auth", "nickname", ""))
	device_id = str(cf.get_value("auth", "device_id", ""))
	if device_id == "":
		device_id = "dev_" + _rand_hex(16)
	authority_token = str(cf.get_value("authority", "token", ""))
	authority_expires_at = float(cf.get_value("authority", "expires_at", 0.0))


func _save_config() -> void:
	var cf := ConfigFile.new()
	cf.set_value("server", "base_url", base_url)
	cf.set_value("auth", "token", token)
	cf.set_value("auth", "player_id", player_id)
	cf.set_value("auth", "username", username)
	cf.set_value("auth", "nickname", nickname)
	cf.set_value("auth", "device_id", device_id)
	cf.set_value("authority", "token", authority_token)
	cf.set_value("authority", "expires_at", authority_expires_at)
	cf.save(CONFIG_PATH)


func _rand_hex(n: int) -> String:
	var s := ""
	for i in range(n):
		s += "%x" % (randi() % 16)
	return s


# ------------------------------------------------------------------ 底层 HTTP

static func sha256_hex(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode()


func call_api(path: String, method: int = HTTPClient.METHOD_GET, body: Dictionary = {}, use_auth: bool = true, callback: Callable = Callable()) -> int:
	_req_seq += 1
	var item := {"id": _req_seq, "path": path, "method": method, "body": body, "use_auth": use_auth, "cb": callback}
	if _active.size() >= MAX_CONCURRENT:
		_queue.append(item)
	else:
		_dispatch(item)
	return _req_seq


func _dispatch(item: Dictionary) -> void:
	var base := server_url()
	var rid := int(item["id"])
	var ep := str(item["path"])
	if base == "":
		_local_cbs[rid] = item["cb"]
		_queue_call(Callable(self, "_deliver_local_error").bind(rid, ep, "offline", "未配置服务器地址（离线模式）。"))
		return
	var http := HTTPRequest.new()
	http.timeout = DEFAULT_TIMEOUT_SEC
	add_child(http)
	_active[rid] = {"http": http, "endpoint": ep, "cb": item["cb"], "started": Time.get_ticks_msec()}
	http.request_completed.connect(_on_request_done.bind(rid))
	var headers := PackedStringArray(["Content-Type: application/json", "X-Device-Id: " + device_id, "X-Client-Version: " + CLIENT_VERSION])
	if bool(item["use_auth"]) and token != "":
		headers.append("Authorization: Bearer " + token)
	var payload := ""
	if int(item["method"]) != HTTPClient.METHOD_GET and int(item["method"]) != HTTPClient.METHOD_HEAD:
		payload = JSON.stringify(item["body"])
	requests_sent += 1
	var err := http.request(base + ep, headers, int(item["method"]), payload)
	if err != OK:
		_active.erase(rid)
		http.queue_free()
		_deliver(rid, ep, {"ok": false, "code": "network_error", "message": "请求发起失败（HTTPRequest 错误码 %d）。" % err}, false, 0, item["cb"])


func _deliver_local_error(rid: int, ep: String, code: String, msg: String) -> void:
	var cb: Callable = Callable()
	# 从队列暂存中尽力匹配（本地错误时 _active 尚无记录，直接通过 _pending_local_cb 或传入）
	for k in _local_cbs.keys():
		if int(k) == rid:
			cb = _local_cbs[k]
			_local_cbs.erase(k)
			break
	requests_failed += 1
	_deliver(rid, ep, {"ok": false, "code": code, "message": msg}, false, 0, cb)


var _local_cbs: Dictionary = {}


func _on_request_done(result: int, response_code: int, _headers: PackedStringArray, raw: PackedByteArray, rid: int) -> void:
	_finish_request(rid, result, response_code, raw)


func _finish_request(rid: int, result: int, response_code: int, raw: PackedByteArray, override_data: Dictionary = {}) -> void:
	if not _active.has(rid):
		return
	var info: Dictionary = _active[rid]
	_active.erase(rid)
	var http: HTTPRequest = info["http"]
	var cb: Callable = info["cb"]
	if is_instance_valid(http):
		http.queue_free()
	var ep := str(info["endpoint"])
	var data: Dictionary = {}
	if not override_data.is_empty():
		data = override_data
	elif result != HTTPRequest.RESULT_SUCCESS:
		last_error = "网络请求未成功（结果码 %d）" % result
		requests_failed += 1
		data = {"ok": false, "code": "network_error" if result != HTTPRequest.RESULT_TIMEOUT else "timeout",
			"message": "无法连接服务器，请检查网络或服务器地址。" if result != HTTPRequest.RESULT_TIMEOUT else "服务器响应超时。"}
	else:
		last_rtt_ms = maxi(0, Time.get_ticks_msec() - int(info.get("started", Time.get_ticks_msec())))
		_set_online(true)
		var parsed = JSON.parse_string(raw.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			data = parsed
		else:
			data = {"ok": false, "code": "bad_json", "message": "服务器响应不是合法 JSON。"}
		data["http_status"] = response_code
		if response_code >= 400 and not data.has("ok"):
			data["ok"] = false
		if response_code == 401:
			data["auth_expired"] = true
		if not data.has("ok"):
			data["ok"] = response_code >= 200 and response_code < 300
		if not data.has("message"):
			data["message"] = "ok" if bool(data["ok"]) else ("请求失败（HTTP %d）" % response_code)
		if not bool(data["ok"]):
			requests_failed += 1
			last_error = str(data.get("message", ""))
	_deliver(rid, ep, data, bool(data.get("ok", false)), response_code, cb)
	_pump_queue()


func _deliver(rid: int, ep: String, data: Dictionary, ok: bool, status_code: int, cb: Callable) -> void:
	if cb.is_valid():
		cb.call(data)
	request_completed.emit(ep, ok, status_code, data)


func _queue_call(c: Callable) -> void:
	# 延迟到下一帧回调，避免在调用栈内同步触发重入
	get_tree().process_frame.connect(c, CONNECT_ONE_SHOT)


func _pump_queue() -> void:
	while _queue.size() > 0 and _active.size() < MAX_CONCURRENT:
		var next_item: Dictionary = _queue.pop_front()
		_dispatch(next_item)


func _set_online(v: bool) -> void:
	if online != v:
		online = v
		connection_changed.emit(online, server_url())
	elif v != _last_probe_ok:
		connection_changed.emit(online, server_url())
	_last_probe_ok = v


# ------------------------------------------------------------------ 探活 / 认证

func probe_server(callback: Callable = Callable()) -> void:
	call_api("/healthz", HTTPClient.METHOD_GET, {}, false, func(res: Dictionary):
		_set_online(bool(res.get("ok", false)))
		if callback.is_valid():
			callback.call(res)
	)


func register_account(user_name: String, password: String, nick: String = "", callback: Callable = Callable()) -> void:
	call_api(API_PREFIX + "/auth/register", HTTPClient.METHOD_POST, {
		"username": user_name, "password": password, "nickname": nick if nick != "" else user_name,
		"device_id": device_id, "client_version": CLIENT_VERSION,
	}, false, _auth_cb(callback))


func login(user_name: String, password: String, callback: Callable = Callable()) -> void:
	call_api(API_PREFIX + "/auth/login", HTTPClient.METHOD_POST, {
		"username": user_name, "password": password, "device_id": device_id,
	}, false, _auth_cb(callback))


func guest_login(nick: String = "", callback: Callable = Callable()) -> void:
	call_api(API_PREFIX + "/auth/guest", HTTPClient.METHOD_POST, {
		"nickname": nick, "device_id": device_id, "client_version": CLIENT_VERSION,
	}, false, _auth_cb(callback))


func _auth_cb(callback: Callable) -> Callable:
	return func(res: Dictionary):
		if bool(res.get("ok", false)) and str(res.get("token", "")) != "":
			token = str(res.get("token", ""))
			var prof: Dictionary = res.get("player", {}) if typeof(res.get("player", {})) == TYPE_DICTIONARY else {}
			player_id = str(prof.get("player_id", res.get("player_id", "")))
			username = str(prof.get("username", res.get("username", "")))
			nickname = str(prof.get("nickname", res.get("nickname", "")))
			_save_config()
			account_changed.emit(true, player_id, username)
		if callback.is_valid():
			callback.call(res)


func logout(callback: Callable = Callable()) -> void:
	if token != "" and server_url() != "":
		call_api(API_PREFIX + "/auth/logout", HTTPClient.METHOD_POST, {}, true, func(_r: Dictionary):
			if callback.is_valid():
				callback.call({"ok": true}))
	else:
		if callback.is_valid():
			_queue_call(func(): callback.call({"ok": true}))
	token = ""
	player_id = ""
	username = ""
	nickname = ""
	authority_token = ""
	authority_expires_at = 0.0
	_save_config()
	account_changed.emit(false, "", "")


func fetch_me(callback: Callable = Callable()) -> void:
	call_api(API_PREFIX + "/auth/me", HTTPClient.METHOD_GET, {}, true, callback)


# ------------------------------------------------------------------ 专属口令（服务端裁决）

func verify_authority(phrase: String, callback: Callable = Callable()) -> void:
	## 只发送 normalized phrase 到服务器，不在本地比对摘要、不打印原文。
	var clean := phrase.strip_edges().replace(" ", "").replace("　", "").replace("\t", "").replace("\n", "")
	if clean == "":
		if callback.is_valid():
			_queue_call(func(): callback.call({"ok": false, "message": "灰雾一片寂静。"}))
		return
	var body := {"phrase": clean, "device_id": device_id, "client_version": CLIENT_VERSION}
	call_api("/authority/verify", HTTPClient.METHOD_POST, body, false, func(res: Dictionary):
		if bool(res.get("ok", false)):
			authority_token = str(res.get("authority_token", ""))
			var exp_raw = res.get("expires_at", 0)
			authority_expires_at = float(exp_raw) if str(exp_raw) != "" else 0.0
			_save_config()
		if callback.is_valid():
			callback.call(res)
	)


# ------------------------------------------------------------------ 云端多槽存档

func build_local_save_payload(slot: int) -> Dictionary:
	return {
		"version": SaveManager.SAVE_VERSION,
		"meta": {
			"name": GameState.player_name,
			"sequence": GameState.sequence_title(),
			"date": WorldClock.date_string() + " " + WorldClock.time_string(),
			"playtime": GameState.playtime,
			"zone": GameState.active_zone,
			"saved_at": Time.get_datetime_string_from_system(),
		},
		"state": GameState.to_dict(),
		"world": WorldSim.export_state() if WorldSim.has_method("export_state") else {},
	}


static func local_cloud_revision(slot: int) -> int:
	return int(GameState.flags.get("cloud_rev_%d" % slot, 0))


func cloud_list(callback: Callable = Callable()) -> void:
	call_api(API_PREFIX + "/saves", HTTPClient.METHOD_GET, {}, true, func(res: Dictionary):
		if callback.is_valid():
			callback.call(res)
	)


func cloud_upload(slot: int, callback: Callable = Callable(), force: bool = false) -> void:
	## 上传当前内存中的角色状态到云端槽位（不覆盖本地文件存档）。
	## base_revision = -1 表示强制覆盖（force=true 或首次无冲突覆盖）。
	if bool(GameState.flags.get("in_transit", false)):
		if callback.is_valid():
			_queue_call(func(): callback.call({"ok": false, "code": "in_transit", "message": "车厢旅途中暂不能上传云端档案。"}))
		return
	var payload := build_local_save_payload(slot)
	var text := JSON.stringify(payload)
	var digest := sha256_hex(text)
	var local_rev := local_cloud_revision(slot)
	var base_rev := -1 if force else local_rev
	call_api(API_PREFIX + "/saves/%d" % slot, HTTPClient.METHOD_POST, {
		"slot": slot,
		"base_revision": base_rev,
		"sha256": digest,
		"size_bytes": text.to_utf8_buffer().size(),
		"payload_json": text,
		"meta": payload["meta"],
	}, true, func(res: Dictionary):
		var ok := bool(res.get("ok", false))
		if ok:
			var rev := int(res.get("revision", local_rev + 1))
			GameState.flags["cloud_rev_%d" % slot] = rev
		cloud_save_completed.emit(slot, "upload", ok, str(res.get("message", "")))
		if callback.is_valid():
			callback.call(res)
	)


func cloud_download(slot: int, callback: Callable = Callable(), apply_to_game: bool = true) -> void:
	call_api(API_PREFIX + "/saves/%d" % slot, HTTPClient.METHOD_GET, {}, true, func(res: Dictionary):
		if not bool(res.get("ok", false)):
			cloud_save_completed.emit(slot, "download", false, str(res.get("message", "云端没有该存档")))
			if callback.is_valid():
				callback.call(res)
			return
		var text := str(res.get("payload_json", ""))
		if text == "" and typeof(res.get("payload", null)) == TYPE_DICTIONARY:
			text = JSON.stringify(res["payload"])
		var expected_sha := str(res.get("sha256", ""))
		if expected_sha != "" and sha256_hex(text) != expected_sha:
			res["ok"] = false
			res["code"] = "sha256_mismatch"
			res["message"] = "云端存档校验失败（SHA256 不一致），已拒绝读取。"
			cloud_save_completed.emit(slot, "download", false, str(res["message"]))
			if callback.is_valid():
				callback.call(res)
			return
		var payload = JSON.parse_string(text)
		if typeof(payload) != TYPE_DICTIONARY or typeof(payload.get("state", null)) != TYPE_DICTIONARY:
			res["ok"] = false
			res["code"] = "bad_payload"
			res["message"] = "云端存档结构不完整，已拒绝读取。"
			if callback.is_valid():
				callback.call(res)
			return
		GameState.flags["cloud_rev_%d" % slot] = int(res.get("revision", 1))
		if apply_to_game:
			apply_save_payload(payload, slot)
		cloud_save_completed.emit(slot, "download", true, "云端档案已取回")
		if callback.is_valid():
			callback.call(res)
	)


func apply_save_payload(payload: Dictionary, slot: int) -> void:
	## 将一份 SaveManager 同构存档应用到当前游戏（云端下载或跨设备继承）。
	GameState.from_dict(payload.get("state", {}))
	if WorldSim.has_method("import_state"):
		WorldSim.import_state(payload.get("world", {}))
	GameState.flags["loaded_slot"] = slot
	EventBus.game_loaded.emit(slot)


# ------------------------------------------------------------------ 心跳、公告、排行榜

func send_heartbeat(callback: Callable = Callable()) -> void:
	heartbeats_sent += 1
	call_api(API_PREFIX + "/heartbeat", HTTPClient.METHOD_POST, {
		"device_id": device_id,
		"client_version": CLIENT_VERSION,
		"player_name": GameState.player_name,
		"sequence": GameState.sequence_title(),
		"sequence_rank": 10 - GameState.sequence,
		"zone": GameState.active_zone,
		"playtime": GameState.playtime,
	}, true, func(res: Dictionary):
		if bool(res.get("ok", false)):
			var notice := str(res.get("notice", "")).strip_edges()
			if notice != "" and notice != str(GameState.flags.get("last_server_notice", "")):
				GameState.flags["last_server_notice"] = notice
				server_notice.emit(notice)
		if callback.is_valid():
			callback.call(res)
	)


func leaderboard(category: String = "sequence", limit: int = 20, callback: Callable = Callable()) -> void:
	call_api(API_PREFIX + "/leaderboard?category=%s&limit=%d" % [category.uri_encode(), limit], HTTPClient.METHOD_GET, {}, false, callback)


func submit_score(category: String, score: float, extra: Dictionary = {}, callback: Callable = Callable()) -> void:
	var body := {"category": category, "score": score, "sequence": GameState.sequence_title(), "extra": extra}
	call_api(API_PREFIX + "/leaderboard", HTTPClient.METHOD_POST, body, true, callback)
