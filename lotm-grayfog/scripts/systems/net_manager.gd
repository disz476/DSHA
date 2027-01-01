extends Node
## 局域网联机：ENet 主机/加入、位置同步、聊天。
## 设计为「轻联机」：共享同一张地图与种子，各自结算战斗；主机负责中继状态。
## 在手机上可通过蒲公英等虚拟局域网把两台设备放进同一网段，然后填对端 IP。

signal state_changed()
signal chat_received(from_name: String, text: String)
signal peers_changed()
signal switch_map_requested(map_id: String)

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 4

var active: bool = false
var is_host: bool = false
var status: String = "未连接"
var players: Dictionary = {}        # peer_id -> {name, pos, facing, title, map}
var local_name: String = "旅人"
var last_error: String = ""
var chat_history: Array = []
var coop_map: String = ""
var coop_session_ready: bool = false
var _pre_coop_snapshot: Dictionary = {}
var _send_timer: float = 0.0
var _peer: MultiplayerPeer = null
var transport: String = "enet"  # enet(UDP) | websocket(TCP, 虚拟局域网/中继更稳)
var last_ip: String = ""
var last_port: int = DEFAULT_PORT
var _connect_deadline: float = 0.0
const CONNECT_TIMEOUT := 12.0
const NET_CFG := "user://net_settings.cfg"


func host(port: int = DEFAULT_PORT) -> bool:
	close()
	last_port = port
	_save_net_cfg()
	var err: int
	if transport == "websocket":
		var ws := WebSocketMultiplayerPeer.new()
		err = ws.create_server(port)
		_peer = ws
	else:
		var en := ENetMultiplayerPeer.new()
		err = en.create_server(port, MAX_PLAYERS - 1)
		_peer = en
	if err != OK:
		last_error = "建立主机失败（端口 %d，错误 %d）" % [port, err]
		status = last_error
		state_changed.emit()
		return false
	multiplayer.multiplayer_peer = _peer
	_wire_signals()
	is_host = true
	active = true
	status = "主机运行中 · %s 端口 %d，把本机 IP 发给朋友" % ["WebSocket" if transport == "websocket" else "ENet", port]
	players[1] = {"name": local_name, "pos": [0, 0], "facing": [0, 1], "title": "主机", "map": ""}
	chat_history.clear()
	state_changed.emit()
	EventBus.notify("已开启局域网主机（端口 %d）。" % port, "good")
	return true


func join(ip: String, port: int = DEFAULT_PORT) -> bool:
	close()
	ip = ip.strip_edges()
	if ip == "":
		last_error = "请先填房主 IP。"
		status = last_error
		state_changed.emit()
		return false
	last_ip = ip
	last_port = port
	_save_net_cfg()
	var err: int
	if transport == "websocket":
		var ws := WebSocketMultiplayerPeer.new()
		var url := ip if ip.begins_with("ws://") or ip.begins_with("wss://") else "ws://%s:%d" % [ip, port]
		err = ws.create_client(url)
		_peer = ws
	else:
		var en := ENetMultiplayerPeer.new()
		err = en.create_client(ip, port)
		_peer = en
	if err != OK:
		last_error = "连接失败（错误 %d）。检查 IP、端口与防火墙。" % err
		status = last_error
		state_changed.emit()
		return false
	multiplayer.multiplayer_peer = _peer
	_wire_signals()
	is_host = false
	active = true
	_connect_deadline = CONNECT_TIMEOUT
	status = "正在连接 %s:%d（%s，%d 秒超时）…" % [ip, port, "WebSocket" if transport == "websocket" else "ENet", int(CONNECT_TIMEOUT)]
	state_changed.emit()
	return true


func close() -> void:
	_connect_deadline = 0.0
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	active = false
	is_host = false
	players.clear()
	status = "未连接"
	state_changed.emit()


func lan_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254"):
			continue
		out.append(a)
	return out


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(NET_CFG) == OK:
		last_ip = str(cf.get_value("net", "last_ip", ""))
		last_port = int(cf.get_value("net", "last_port", DEFAULT_PORT))
		transport = str(cf.get_value("net", "transport", "enet"))


func _save_net_cfg() -> void:
	var cf := ConfigFile.new()
	cf.set_value("net", "last_ip", last_ip)
	cf.set_value("net", "last_port", last_port)
	cf.set_value("net", "transport", transport)
	cf.save(NET_CFG)


func _wire_signals() -> void:
	# 重复开房/加入时信号只连一次，避免 already connected 报错与重复回调
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
	if not multiplayer.connection_failed.is_connected(_on_failed):
		multiplayer.connection_failed.connect(_on_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if _connect_deadline > 0.0:
		_connect_deadline -= delta
		if _connect_deadline <= 0.0 and active and not is_host \
				and multiplayer.multiplayer_peer != null \
				and multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			_on_failed()


func host_address_text() -> String:
	var ips := lan_addresses()
	var ip := str(ips[0]) if ips.size() > 0 else "本机IP"
	return "%s:%d（%s）" % [ip, last_port, "WebSocket" if transport == "websocket" else "ENet"]


func refresh_timer(delta: float) -> void:
	if not active:
		return
	_send_timer -= delta
	if _send_timer > 0.0:
		return
	_send_timer = 0.1
	var scene = Engine.get_main_loop().current_scene
	if scene == null or not ("world" in scene) or scene.world == null:
		return
	var p = scene.world.player
	if p == null:
		return
	if is_host:
		players[1] = {"name": local_name, "pos": [p.position.x, p.position.y],
			"facing": [p.facing.x, p.facing.y], "title": GameState.sequence_title(),
			"map": str(GameState.active_zone)}
		_broadcast_remote.rpc(1, local_name, p.position, p.facing, GameState.sequence_title(), str(GameState.active_zone))
	else:
		_send_state.rpc_id(1, local_name, p.position, p.facing, GameState.sequence_title(), str(GameState.active_zone))


func send_chat(text: String) -> void:
	text = text.strip_edges()
	if text == "" or not active:
		return
	if is_host:
		_receive_chat.rpc(0, local_name, text)
		_receive_chat_local(local_name, text)
	else:
		_chat_to_server.rpc_id(1, text)


# ------------------------------------------------------------------ RPC

@rpc("any_peer", "unreliable_ordered", "call_remote")
func _send_state(pname: String, pos: Vector2, facing: Vector2, title: String, map_id: String) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	players[sender] = {"name": pname, "pos": [pos.x, pos.y], "facing": [facing.x, facing.y],
		"title": title, "map": map_id}
	_broadcast_remote.rpc(sender, pname, pos, facing, title, map_id)
	peers_changed.emit()


@rpc("authority", "unreliable_ordered", "call_remote")
func _broadcast_remote(pid: int, pname: String, pos: Vector2, facing: Vector2, title: String, map_id: String) -> void:
	if pid == multiplayer.get_unique_id():
		return
	players[pid] = {"name": pname, "pos": [pos.x, pos.y], "facing": [facing.x, facing.y],
		"title": title, "map": map_id}
	peers_changed.emit()


@rpc("any_peer", "reliable", "call_remote")
func _chat_to_server(text: String) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var nm := str(players.get(sender, {}).get("name", "旅人"))
	_receive_chat.rpc(0, nm, text)
	_receive_chat_local(nm, text)


@rpc("authority", "reliable", "call_remote")
func _receive_chat(pid: int, from_name: String, text: String) -> void:
	_receive_chat_local(from_name, text)


func _receive_chat_local(from_name: String, text: String) -> void:
	chat_history.append({"from": from_name, "text": text})
	while chat_history.size() > 40:
		chat_history.pop_front()
	EventBus.notify("[联机] %s：%s" % [from_name, text], "info")
	chat_received.emit(from_name, text)


# ------------------------------------------------------------------ 回调

func _on_peer_connected(id: int) -> void:
	if is_host:
		EventBus.notify("有旅人接入了雾中（peer %d）。" % id, "world")
		_rpc_room_info.rpc_id(id, str(GameState.active_zone), local_name)
	peers_changed.emit()


func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	EventBus.notify("一位旅人离开了（peer %d）。" % id, "info")
	peers_changed.emit()


func _on_connected() -> void:
	_connect_deadline = 0.0
	active = true
	status = "已连接（本机 id %d）" % multiplayer.get_unique_id()
	state_changed.emit()
	EventBus.notify("已接入局域网世界。", "good")


func _on_failed() -> void:
	_connect_deadline = 0.0
	active = false
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	status = "连接失败/超时：确认房主已开房、双方传输方式一致（ENet/WebSocket）、IP 是房主在同一 Wi-Fi 或虚拟局域网里的地址。"
	last_error = status
	state_changed.emit()
	EventBus.notify(status, "danger")


func _on_server_disconnected() -> void:
	active = false
	status = "与主机断开连接。"
	players.clear()
	state_changed.emit()
	EventBus.notify(status, "warn")


# ------------------------------------------------------------------ 联机同步 RPC（房间/掉落/Roll分配）

@rpc("authority", "reliable", "call_remote")
func _rpc_room_info(map_id: String, host_name: String) -> void:
	coop_map = map_id
	state_changed.emit()
	if map_id != "" and map_id != str(GameState.active_zone):
		switch_map_requested.emit(map_id)
		EventBus.notify("已与房主 %s 汇合到同一片区域。" % host_name, "good")


@rpc("authority", "reliable", "call_remote")
func net_offer_loot(uid: String, item_id: String, count: int, source_name: String) -> void:
	LootRollSystem.on_net_loot_offer(uid, item_id, count, source_name)


@rpc("any_peer", "reliable", "call_remote")
func rpc_request_loot_offer(json_items: String, source_name: String) -> void:
	if is_host:
		LootRollSystem.on_host_receive_offer_request(json_items, source_name)


@rpc("any_peer", "reliable", "call_remote")
func rpc_submit_loot_choice(uid: String, mode: String) -> void:
	if is_host:
		LootRollSystem.on_host_net_choice(multiplayer.get_remote_sender_id(), uid, mode)


@rpc("authority", "reliable", "call_remote")
func net_loot_result(uid: String, item_id: String, count: int, winner_peer: int, winner_name: String, detail: String) -> void:
	LootRollSystem.on_net_loot_result(uid, item_id, count, winner_peer, winner_name, detail)


# ------------------------------------------------------------------ 联机独立存档与单机导入（单机槽位零污染）

func begin_isolated_coop(world, mode: String = "from_current", single_slot: int = 1) -> Dictionary:
	# 首次切入联机会话前，拍下当前单机内存快照（绝不覆盖玩家手动槽位 1~5）
	if not coop_session_ready:
		_pre_coop_snapshot = SaveManager.capture_memory_snapshot()
		var f := FileAccess.open("user://saves/pre_coop_snapshot.json", FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_pre_coop_snapshot))
			f.close()
		coop_session_ready = true

	if mode == "resume" and SaveManager.has_coop_session():
		SaveManager.load_coop_session()
	elif mode == "import_slot":
		var ir := SaveManager.import_single_slot_into_current_world(single_slot)
		if not bool(ir.get("ok", false)):
			return ir
	else:
		# from_current：把当前角色复制一份进联机档
		GameState.flags["in_coop_save"] = true
	GameState.flags["in_coop_save"] = true
	SaveManager.save_coop_session(true)
	if world != null and is_instance_valid(world.player):
		world.player.sync_from_state()
		world.player.refresh_abilities()
		local_name = GameState.player_name
	state_changed.emit()
	return {"ok": true, "message": "已切入联机独立存档（单机槽位完全不动）。"}


func leave_coop_and_restore(world) -> void:
	if active and coop_session_ready:
		SaveManager.save_coop_session(true)
	close()
	if coop_session_ready and not _pre_coop_snapshot.is_empty():
		var snap := _pre_coop_snapshot
		_pre_coop_snapshot = {}
		coop_session_ready = false
		SaveManager.restore_memory_snapshot(snap)
		if world != null and is_instance_valid(world):
			var z := str(snap.get("zone", "tingen"))
			if z != "" and GameData.fixed_maps.has(z) and str(world.mode) != "interior":
				world.enter_fixed(z)
			if is_instance_valid(world.player):
				world.player.sync_from_state()
				world.player.refresh_abilities()
		EventBus.notify("已退出联机并还原进入联机前的单机角色与位置；联机进度已独立保存在联机专用档案里。", "good")
		state_changed.emit()
	else:
		coop_session_ready = false
		_pre_coop_snapshot = {}
		state_changed.emit()
