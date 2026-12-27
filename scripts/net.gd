extends Node
# Autoload "Net". The same project is both the game and the server.
# The server runs the whole match; clients send buttons and draw what comes back.

const ACTIONS = ["left", "right", "up", "jump", "down", "light", "heavy", "special"]

var is_server = false
var online = false      # true on a client that is connecting or in a match
var slot = -1           # 0 = player 1, 1 = player 2
var notice = ""         # message for the menu after a disconnect
var players = [0, 0]    # server only: peer id in each slot
var game = null         # the running main.gd


func _ready():
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(_lost.bind("Could not connect. If the server was asleep, wait a minute and try again."))
	multiplayer.server_disconnected.connect(_lost.bind("Lost connection to the server."))
	# A copy running without a screen is the server.
	var headless = DisplayServer.get_name() == "headless"
	if headless or "--server" in OS.get_cmdline_user_args():
		print("Net: starting the server...")
		_start_server()


func _start_server():
	is_server = true
	Engine.max_fps = 60
	var port = OS.get_environment("PORT").to_int()
	if port == 0:
		port = 10000
	var peer = WebSocketMultiplayerPeer.new()
	var error = peer.create_server(port)
	if error != OK:
		push_error("Could not listen on port %d (error %d)" % [port, error])
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.server_relay = false
	print("Blackcore server listening on port ", port)


func join(url):
	leave()
	url = url.strip_edges()
	if url == "":
		url = "ws://127.0.0.1:10000"
	url = url.replace("https://", "wss://").replace("http://", "ws://")
	if not url.contains("://"):
		var local = url.begins_with("127.") or url.begins_with("localhost") or url.begins_with("192.168.")
		url = ("ws://" if local else "wss://") + url
	var peer = WebSocketMultiplayerPeer.new()
	peer.handshake_timeout = 90.0   # a sleeping free server is slow to answer
	if peer.create_client(url) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	return true


func leave():
	if is_server:
		return
	online = false
	slot = -1
	if multiplayer.multiplayer_peer is WebSocketMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _lost(reason):
	notice = reason
	leave.call_deferred()
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


# --- Server ---
func _on_peer_connected(id):
	if not is_server:
		return
	var free = players.find(0)
	if free == -1:
		rejected.rpc_id(id)
		return
	players[free] = id
	print("Player %d joined" % (free + 1))
	welcome.rpc_id(id, free)
	if game != null:
		game.restart_online()


func _on_peer_disconnected(id):
	var index = players.find(id)
	if not is_server or index == -1:
		return
	players[index] = 0
	print("Player %d left" % (index + 1))
	if game != null:
		game.restart_online()


func is_full():
	return not players.has(0)


@rpc("any_peer", "call_remote", "reliable")
func send_input(mask: int):
	var index = players.find(multiplayer.get_remote_sender_id())
	if is_server and index != -1 and game != null:
		game.receive_input(index, mask)


@rpc("any_peer", "call_remote", "reliable")
func pick_character(id: int):
	var index = players.find(multiplayer.get_remote_sender_id())
	if is_server and index != -1 and game != null:
		game.receive_pick(index, id)


@rpc("any_peer", "call_remote", "reliable")
func request_restart():
	if is_server and players.has(multiplayer.get_remote_sender_id()) and game != null and game.game_over:
		game.restart_online()


# --- Client ---
@rpc("authority", "call_remote", "reliable")
func welcome(your_slot: int):
	slot = your_slot
	get_tree().change_scene_to_file("res://main.tscn")


@rpc("authority", "call_remote", "reliable")
func rejected():
	_lost("That server already has two players.")


@rpc("authority", "call_remote", "reliable")
func snapshot(data: Array):
	if game != null:
		game.apply_snapshot(data)
