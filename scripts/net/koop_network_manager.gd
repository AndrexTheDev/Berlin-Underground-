class_name KoopNetworkManager
extends Node
## Online-Koop-Manager fuer Berlin Underground auf Basis von `ENetMultiplayerPeer`:
##   * Host (`0.0.0.0:24833`) & Join (`host:port`) fuer bis zu 4 Spieler
##   * 20-Hz-Snapshot-Sync (Position, Blickwinkel, Animation, Aktion, HP, Waffe)
##   * Welt-/Wetter-/Tageszeit-/Wanted-/Missions-Sync durch den Host
##   * Gegenseitiges Wiederbeleben ([E] am verwundeten Mitspieler), Chat & GPS-Ping
##
## Unterstuetzt sowohl die Standard-`multiplayer`-API als auch isolierte Subtree-
## Tests mit eigener `SceneMultiplayer`-Instanz.

signal coop_started(is_host: bool, port: int)
signal coop_stopped()
signal peer_joined(peer_id: int, peer_name: String)
signal peer_left(peer_id: int)
signal chat_received(sender_name: String, message: String)
signal ping_received(sender_name: String, pos: Vector3)
signal status_message(msg: String)
signal revive_received(from_peer_id: int)

const DEFAULT_PORT: int = 24833
const MAX_CLIENTS: int = 4
const SNAPSHOT_INTERVAL: float = 0.05

var local_player: Node3D = null
var avatar_root: Node3D = null
var weather_node: Node = null
var mission_node: Node = null
var local_name: String = "Kiez-Spieler"
var active: bool = false
var hosting: bool = false
var active_port: int = DEFAULT_PORT

var peers_info: Dictionary = {}   # peer_id (int) -> {"name": String}
var avatars: Dictionary = {}      # peer_id (int) -> RemotePlayerAvatar
var chat_history: Array[String] = []
var last_ping_pos: Vector3 = Vector3.INF

var _peer: ENetMultiplayerPeer = null
var _snapshot_accum: float = 0.0
var _world_sync_accum: float = 0.0
var _signals_bound: bool = false


func setup(p_player: Node3D, p_avatar_root: Node3D = null,
		p_weather: Node = null, p_missions: Node = null) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	local_player = p_player
	avatar_root = p_avatar_root if p_avatar_root != null else p_player.get_parent() as Node3D
	weather_node = p_weather
	mission_node = p_missions
	_bind_multiplayer_signals()
	if weather_node != null and weather_node.has_signal("weather_changed"):
		var cb_w := Callable(self, "_on_host_world_changed")
		if not weather_node.is_connected("weather_changed", cb_w):
			weather_node.connect("weather_changed", cb_w)
	if GameState != null and GameState.has_signal("wanted_level_changed"):
		var cb_wl := Callable(self, "_on_host_world_changed")
		if not GameState.wanted_level_changed.is_connected(cb_wl):
			GameState.wanted_level_changed.connect(cb_wl)


func _on_host_world_changed(_arg: Variant = null) -> void:
	if is_host():
		broadcast_world_state()


func _exit_tree() -> void:
	disconnect_coop()


func _bind_multiplayer_signals() -> void:
	if _signals_bound or multiplayer == null:
		return
	_signals_bound = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(port: int = DEFAULT_PORT, player_name: String = "Host",
		max_clients: int = MAX_CLIENTS) -> Error:
	disconnect_coop()
	_bind_multiplayer_signals()
	local_name = player_name.strip_edges()
	if local_name.is_empty():
		local_name = "Host"
	var enet := ENetMultiplayerPeer.new()
	enet.set_bind_ip("*")
	var err: Error = enet.create_server(port, clampi(max_clients, 1, 8))
	if err != OK:
		status_message.emit("Koop-Server fehlgeschlagen (Port %d, Code %d)" % [port, err])
		return err
	_peer = enet
	multiplayer.multiplayer_peer = enet
	active = true
	hosting = true
	active_port = port
	peers_info[1] = {"name": local_name}
	coop_started.emit(true, port)
	status_message.emit("Koop-Server aktiv auf Port %d" % port)
	return OK


func join_game(address: String = "127.0.0.1", port: int = DEFAULT_PORT,
		player_name: String = "Partner") -> Error:
	disconnect_coop()
	_bind_multiplayer_signals()
	local_name = player_name.strip_edges()
	if local_name.is_empty():
		local_name = "Partner"
	var target: String = address.strip_edges()
	if target.is_empty():
		target = "127.0.0.1"
	var enet := ENetMultiplayerPeer.new()
	var err: Error = enet.create_client(target, port)
	if err != OK:
		status_message.emit("Verbindung zu %s:%d fehlgeschlagen (%d)" % [target, port, err])
		return err
	_peer = enet
	multiplayer.multiplayer_peer = enet
	active = true
	hosting = false
	active_port = port
	coop_started.emit(false, port)
	status_message.emit("Verbinde mit %s:%d ..." % [target, port])
	return OK


func disconnect_coop() -> void:
	var was_active: bool = active
	active = false
	hosting = false
	if multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_peer = null
	peers_info.clear()
	for pid: Variant in avatars.keys():
		var av: Node = avatars[pid] as Node
		if av != null and is_instance_valid(av):
			av.queue_free()
	avatars.clear()
	if was_active:
		coop_stopped.emit()
		status_message.emit("Koop-Sitzung beendet")


func is_coop_active() -> bool:
	return active and multiplayer != null and multiplayer.has_multiplayer_peer()


func is_host() -> bool:
	return is_coop_active() and hosting


func peer_count() -> int:
	if not is_coop_active():
		return 1
	return maxi(peers_info.size(), 1)


func connected_peers() -> Array[int]:
	var out: Array[int] = []
	for pid: Variant in peers_info.keys():
		out.append(int(pid))
	out.sort()
	return out


func _process(delta: float) -> void:
	if not is_coop_active():
		return
	var mp_peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if mp_peer == null:
		return
	multiplayer.poll()
	if mp_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if peers_info.size() <= 1:
		return
	_snapshot_accum += delta
	if _snapshot_accum >= SNAPSHOT_INTERVAL:
		_snapshot_accum = 0.0
		_broadcast_local_snapshot()
	if is_host():
		_world_sync_accum += delta
		if _world_sync_accum >= 2.0:
			_world_sync_accum = 0.0
			broadcast_world_state()


func _is_connected_ready() -> bool:
	return is_coop_active() and multiplayer.multiplayer_peer != null \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _broadcast_local_snapshot() -> void:
	if local_player == null or not is_instance_valid(local_player):
		return
	if not _is_connected_ready() or peers_info.size() <= 1:
		return
	var wid: String = String(GameState.current_weapon().get("id", "fists")) if GameState != null else "fists"
	var spd: float = 0.0
	if local_player is CharacterBody3D:
		var vel: Vector3 = (local_player as CharacterBody3D).velocity
		spd = Vector2(vel.x, vel.z).length()
	var anim: String = "idle"
	if local_player.get("current_vehicle") != null:
		anim = "drive"
	elif spd > 7.5:
		anim = "sprint"
	elif spd > 4.2:
		anim = "run"
	elif spd > 0.4:
		anim = "walk"
	var hp: float = float(local_player.get("health")) if local_player.get("health") != null else 100.0
	var max_hp: float = float(local_player.get("max_health")) if local_player.get("max_health") != null else 100.0
	var act: String = String(local_player.get("_player_action")) if local_player.get("_player_action") != null else ""
	var payload: Dictionary = {
		"pos": local_player.global_position,
		"yaw": local_player.rotation.y,
		"anim": anim,
		"action": act,
		"hp": hp,
		"max_hp": max_hp,
		"downed": hp <= 5.0,
		"in_vehicle": local_player.get("current_vehicle") != null,
		"weapon": wid,
	}
	_rpc_snapshot.rpc(payload)


func broadcast_world_state() -> void:
	if not is_host() or not _is_connected_ready() or peers_info.size() <= 1:
		return
	var state_dict: Dictionary = _collect_world_state()
	_rpc_world_state.rpc(state_dict)


func _collect_world_state() -> Dictionary:
	var w_kind: String = String(weather_node.get("kind")) if weather_node != null and is_instance_valid(weather_node) else "clear"
	var w_seed: int = int(weather_node.get("seed_value")) if weather_node != null and is_instance_valid(weather_node) else 2026
	var gt: float = float(GameState.game_time) if GameState != null else 14.0
	var wl: int = int(GameState.wanted_level) if GameState != null else 0
	var stage: Dictionary = GameState.active_mission_stage.duplicate(true) if GameState != null else {}
	return {
		"game_time": gt,
		"wanted_level": wl,
		"weather_kind": w_kind,
		"weather_seed": w_seed,
		"mission_stage": stage,
	}


func send_chat(msg: String) -> void:
	var clean: String = msg.strip_edges()
	if clean.is_empty():
		return
	if _is_connected_ready() and peers_info.size() > 1:
		_rpc_chat.rpc(local_name, clean)
	else:
		_append_chat(local_name, clean)


func send_map_ping(pos: Vector3) -> void:
	if not _is_connected_ready() or peers_info.size() <= 1:
		return
	_rpc_ping.rpc(local_name, pos)


func request_revive(target_peer_id: int) -> void:
	if not _is_connected_ready() or target_peer_id <= 0:
		return
	_rpc_revive.rpc_id(target_peer_id)
	status_message.emit("Mitspieler wird aufgeholfen ...")


func _on_peer_connected(id: int) -> void:
	if is_host():
		_rpc_world_state.rpc_id(id, _collect_world_state())
	_rpc_hello.rpc_id(id, local_name)


func _on_peer_disconnected(id: int) -> void:
	var pname: String = String((peers_info.get(id, {}) as Dictionary).get("name", "Spieler_%d" % id))
	peers_info.erase(id)
	var av: Node = avatars.get(id, null) as Node
	if av != null and is_instance_valid(av):
		av.queue_free()
	avatars.erase(id)
	peer_left.emit(id)
	status_message.emit("%s hat die Sitzung verlassen" % pname)


func _on_connected_to_server() -> void:
	var my_id: int = multiplayer.get_unique_id()
	peers_info[my_id] = {"name": local_name}
	_rpc_hello.rpc(local_name)
	status_message.emit("Verbunden als #%d (%s)" % [my_id, local_name])


func _on_connection_failed() -> void:
	status_message.emit("Koop-Verbindung fehlgeschlagen")
	disconnect_coop()


func _on_server_disconnected() -> void:
	status_message.emit("Host hat die Sitzung beendet")
	disconnect_coop()


@rpc("any_peer", "reliable")
func _rpc_hello(peer_name: String) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	var first_time: bool = not peers_info.has(sender)
	peers_info[sender] = {"name": peer_name}
	_ensure_avatar(sender, peer_name)
	if first_time:
		peer_joined.emit(sender, peer_name)
		status_message.emit("%s ist beigetreten (#%d)" % [peer_name, sender])


@rpc("any_peer", "unreliable_ordered")
func _rpc_snapshot(data: Dictionary) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	var av: RemotePlayerAvatar = _ensure_avatar(sender, String((peers_info.get(sender, {}) as Dictionary).get("name", "Spieler_%d" % sender)))
	if av != null:
		av.push_snapshot(data)


@rpc("authority", "reliable")
func _rpc_world_state(state_dict: Dictionary) -> void:
	if is_host():
		return
	if GameState != null:
		GameState.game_time = float(state_dict.get("game_time", GameState.game_time))
		GameState.set_wanted(int(state_dict.get("wanted_level", GameState.wanted_level)))
	if weather_node != null and is_instance_valid(weather_node):
		var wk: String = String(state_dict.get("weather_kind", "clear"))
		if String(weather_node.get("kind")) != wk and weather_node.has_method("apply_from_save"):
			weather_node.call("apply_from_save", wk, int(state_dict.get("weather_seed", 2026)))


@rpc("any_peer", "call_local", "reliable")
func _rpc_chat(sender_name: String, message: String) -> void:
	_append_chat(sender_name, message)


@rpc("any_peer", "reliable")
func _rpc_ping(sender_name: String, pos: Vector3) -> void:
	last_ping_pos = pos
	ping_received.emit(sender_name, pos)
	status_message.emit("%s markiert Position auf der Karte" % sender_name)


@rpc("any_peer", "reliable")
func _rpc_revive() -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if local_player != null and is_instance_valid(local_player) and local_player.has_method("heal"):
		local_player.call("heal", 50.0)
	revive_received.emit(sender)
	status_message.emit("Du wurdest vom Koop-Partner aufgeholfen (+50 HP)!")


func _append_chat(sender_name: String, message: String) -> void:
	var line: String = "%s: %s" % [sender_name, message]
	chat_history.append(line)
	if chat_history.size() > 24:
		chat_history.remove_at(0)
	chat_received.emit(sender_name, message)


func _ensure_avatar(sender_id: int, peer_name: String) -> RemotePlayerAvatar:
	if avatars.has(sender_id) and is_instance_valid(avatars[sender_id]):
		return avatars[sender_id] as RemotePlayerAvatar
	if avatar_root == null or not is_instance_valid(avatar_root):
		return null
	var av := RemotePlayerAvatar.new()
	var spawn_p: Vector3 = local_player.global_position + Vector3(2.0, 0.0, 0.0) if local_player != null and is_instance_valid(local_player) else Vector3.ZERO
	avatar_root.add_child(av)
	av.setup(sender_id, peer_name, spawn_p)
	av.revive_interacted.connect(func(pid: int) -> void:
		request_revive(pid))
	avatars[sender_id] = av
	return av
