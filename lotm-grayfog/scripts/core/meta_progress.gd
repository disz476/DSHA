extends Node
## 元进度：难度解锁、金手指、单人升级模式、跨存档记录。
## 与 GameState 分开存放：这些内容属于“玩家账号”，不随单个存档回滚。

const PROFILE_PATH := "user://meta_profile.json"

var data: Dictionary = {}
var profile: Dictionary = {
	"cleared": {},          # difficulty_id -> true
	"unlocked": {},         # 额外解锁（金手指等）
	"cheat_used": false,
	"runs": 0,
	"best_depth": 0,
	"version": 2,
}


func _ready() -> void:
	_load_data()
	_load_profile()


func _load_data() -> void:
	var f := FileAccess.open("res://data/meta/meta.json", FileAccess.READ)
	if f == null:
		push_warning("[Meta] 缺少 data/meta/meta.json")
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		data = parsed


func _load_profile() -> void:
	if not FileAccess.file_exists(PROFILE_PATH):
		return
	var f := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		for k in parsed.keys():
			profile[k] = parsed[k]


func save_profile() -> void:
	var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(profile, "\t"))
	f.close()


func tool_name() -> String:
	return str(data.get("tool_name", "灰雾织机"))


func author() -> String:
	return str(data.get("author", "JF"))


func statement() -> String:
	return str(data.get("statement", ""))


## 专属口令只保存加盐摘要，绝不把原文写进任何脚本、数据或界面。
## 服务器接入后：把 meta.json 的 authority_server_url 设为服务器地址（如 https://your.server），
## 验证请求走 POST {phrase, device}，由服务端保管摘要与限流，客户端不存最终密钥。
func authority_configured() -> bool:
	return str(data.get("authority_phrase_sha256", "")).length() == 64


func authority_server_url() -> String:
	return str(data.get("authority_server_url", "")).strip_edges()


func _normalize_phrase(input: String) -> String:
	return input.strip_edges().replace(" ", "").replace("　", "").replace("\t", "").replace("\n", "")


func authority_digest(input: String) -> String:
	var salt := str(data.get("authority_salt", "GreyLoom.FS.Sovereign.v1:"))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((salt + _normalize_phrase(input)).to_utf8_buffer())
	return ctx.finish().hex_encode()


func _matches_authority(input: String) -> bool:
	var expected := str(data.get("authority_phrase_sha256", "")).to_lower()
	if expected.length() != 64:
		return false
	var got := authority_digest(input)
	if got.length() != expected.length():
		return false
	var diff := 0
	for i in range(expected.length()):
		diff |= got.unicode_at(i) ^ expected.unicode_at(i)
	return diff == 0


# ------------------------------------------------------------------ 难度

func difficulties() -> Array:
	return data.get("difficulties", [])


func difficulty(id: String) -> Dictionary:
	for d in difficulties():
		if str(d.get("id", "")) == id:
			return d
	return difficulties()[0] if not difficulties().is_empty() else {}


func difficulty_index(id: String) -> int:
	var ds := difficulties()
	for i in range(ds.size()):
		if str(ds[i].get("id", "")) == id:
			return i
	return 0


func is_unlocked(id: String) -> bool:
	var d := difficulty(id)
	if d.is_empty():
		return false
	var req := str(d.get("unlock", ""))
	if req == "":
		return true
	if bool(profile.get("cheat_used", false)):
		return true
	return bool(profile.get("cleared", {}).get(req, false))


func is_cleared(id: String) -> bool:
	return bool(profile.get("cleared", {}).get(id, false))


func record_clear(id: String) -> void:
	var d := difficulty(id)
	if d.is_empty() or not bool(d.get("counts_clear", true)):
		return
	var cleared: Dictionary = profile.get("cleared", {})
	if not cleared.has(id):
		cleared[id] = true
		profile["cleared"] = cleared
		profile["runs"] = int(profile.get("runs", 0)) + 1
		save_profile()
		EventBus.notify("难度「%s」已通关，新的模式可能已解锁。" % str(d.get("name", id)), "good")


# ------------------------------------------------------------------ 金手指

func try_cheat(input: String) -> Dictionary:
	## 本地离线校验（不返回任何口令提示，失败不泄露长度/接近程度）。
	if _normalize_phrase(input) == "":
		return {"ok": false, "message": "灰雾一片寂静。"}
	if not _matches_authority(input):
		profile["authority_failures"] = int(profile.get("authority_failures", 0)) + 1
		save_profile()
		return {"ok": false, "message": "灰雾没有回应。"}
	_grant_authority()
	return {"ok": true, "message": "灰雾认出了你。专属权柄已开启。"}


func is_offline_authority_enabled() -> bool:
	return bool(profile.get("offline_authority_enabled", true))


func set_offline_authority_enabled(enabled: bool) -> void:
	profile["offline_authority_enabled"] = enabled
	save_profile()


func try_cheat_server(input: String, on_done: Callable) -> void:
	## 服务器校验入口：优先交给 ServerBridge 统一发请求并接收 authority_token；
	## 配置了服务器地址且关闭离线回退时，网络失败也绝不退回本地摘要校验。
	## 未配置服务器时，若 offline_authority_enabled 为 true 则回退本地加盐摘要。
	var bridge = get_node_or_null("/root/ServerBridge")
	if bridge != null and bridge.has_method("server_url") and str(bridge.server_url()) != "":
		bridge.set_server_url(str(bridge.server_url()))
		bridge.verify_authority(input, func(res: Dictionary):
			if bool(res.get("ok", false)):
				_grant_authority()
			on_done.call({"ok": bool(res.get("ok", false)), "message": str(res.get("message", "灰雾已回应。")),
				"authority_token": str(res.get("authority_token", "")), "expires_at": res.get("expires_at", 0)})
		)
		return
	var url := authority_server_url()
	if url == "":
		if is_offline_authority_enabled():
			on_done.call(try_cheat(input))
		else:
			on_done.call({"ok": false, "message": "离线口令校验已被关闭，请先连接权威服务器。"})
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result, _code, _headers, body):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			on_done.call({"ok": false, "message": "无法连接灰雾（服务器无响应）。"})
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			on_done.call({"ok": false, "message": "灰雾的回应无法解读。"})
			return
		var ok := bool(parsed.get("ok", false))
		if ok:
			_grant_authority()
		on_done.call({"ok": ok, "message": str(parsed.get("message", "灰雾已回应。"))}))
	http.request(url.rstrip("/") + "/authority/verify",
		["Content-Type: application/json"], HTTPClient.METHOD_POST,
		JSON.stringify({"phrase": _normalize_phrase(input)}))


func authenticate_authority(input: String, on_done: Callable) -> void:
	try_cheat_server(input, on_done)


func _grant_authority() -> void:
	profile["cheat_used"] = true
	var flags: Dictionary = profile.get("unlocked", {})
	flags["transmigrator"] = true
	flags["solo"] = true
	profile["unlocked"] = flags
	save_profile()


func cheat_active() -> bool:
	return bool(profile.get("cheat_used", false))


func solo_unlocked() -> bool:
	if cheat_active() or bool(profile.get("unlocked", {}).get("solo", false)):
		return true
	for id in profile.get("cleared", {}).keys():
		if str(id) != "casual":
			return true
	return false


# ------------------------------------------------------------------ 天赋与出身

func talents() -> Array:
	return data.get("talents", [])


func talent(id: String) -> Dictionary:
	for t in talents():
		if str(t.get("id", "")) == id:
			return t
	return {}


func backgrounds() -> Array:
	return data.get("backgrounds", [])


func background(id: String) -> Dictionary:
	for b in backgrounds():
		if str(b.get("id", "")) == id:
			return b
	return backgrounds()[0] if not backgrounds().is_empty() else {}


func portraits() -> Array:
	return data.get("portraits", [])


func stocks() -> Array:
	return data.get("stocks", [])


func banks() -> Array:
	return data.get("banks", [])


func auction_lots() -> Array:
	return data.get("auction_lots", [])
