extends SceneTree
## 双实例联机实测：godot --headless --path . --script tests/net_dual_test.gd -- --net-host
##                 godot --headless --path . --script tests/net_dual_test.gd -- --net-client
var mode := ""
var t := 0.0
var sent := false
var got_chat := false
var got_state := false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	mode = "host" if "--net-host" in args else "client"
	await process_frame
	var net = root.get_node("Net")
	net.transport = "websocket"
	net.local_name = "主机甲" if mode == "host" else "客人乙"
	net.chat_received.connect(func(f, txt):
		print("[NETTEST] ", mode, " chat from=", f, " text=", txt)
		if txt == "雾中问候":
			got_chat = true)
	net.peers_changed.connect(func():
		print("[NETTEST] ", mode, " peers=", net.players)
		if net.players.size() >= 2:
			got_state = true)
	if mode == "host":
		print("[NETTEST] host start ok=", net.host(7777))
	else:
		print("[NETTEST] client join ok=", net.join("127.0.0.1", 7777))

func _process(delta: float) -> bool:
	t += delta
	var net = root.get_node_or_null("Net")
	if net == null:
		return false
	if mode == "client" and not sent and t > 2.0:
		sent = true
		net._send_state.rpc_id(1, net.local_name, Vector2(123, 456), Vector2(1, 0), "占卜家", "tingen")
		net.send_chat("雾中问候")
		print("[NETTEST] client sent state+chat")
	if mode == "host" and t > 3.0 and not sent:
		sent = true
		net._broadcast_remote.rpc(1, net.local_name, Vector2(10, 20), Vector2(0, 1), "主机", "tingen")
	if t > (16.0 if mode == "host" else 8.0):
		print("[NETTEST] RESULT mode=", mode, " active=", net.active, " players=", net.players,
			" got_chat=", got_chat, " got_state=", got_state, " history=", net.chat_history)
		quit(0 if (net.active and (got_chat or mode == "client")) else 1)
		return true
	return false
