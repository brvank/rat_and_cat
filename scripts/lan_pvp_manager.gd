class_name LanPvPManager
extends Node

## Manages ENet host/client connections and zero-config UDP LAN discovery
## for 2-device Wi-Fi and Android Mobile Hotspot PvP play.

signal host_started(local_ips: Array[String], port: int)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal client_connected
signal client_disconnected(reason: String)
signal rooms_discovered(rooms: Array[Dictionary])
signal status_changed(message: String)

const GAME_PORT := 42420
const DISCOVERY_PROBE_PORT := 42421
const DISCOVERY_BCAST_PORT := 42422
const MAGIC_PROBE := "RAT_CAT_PROBE_V1"
const MAGIC_ANNOUNCE := "RAT_CAT_HOST_V1"

var is_pvp_active: bool = false
var is_host: bool = false
var opponent_peer_id: int = 0
var lobby_map_id: String = "kitchen"
var lobby_host_role: String = "rat"

var _peer: ENetMultiplayerPeer = null
var _udp_host: PacketPeerUDP = null
var _udp_client: PacketPeerUDP = null
var _hosting_discovery: bool = false
var _scanning_discovery: bool = false
var _bcast_timer: float = 0.0
var _probe_timer: float = 0.0
var _discovered_rooms: Dictionary = {} # ip -> {ip, port, map_id, host_role, last_seen}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_mp_peer_connected)
	multiplayer.peer_disconnected.connect(_on_mp_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_mp_connected_to_server)
	multiplayer.connection_failed.connect(_on_mp_connection_failed)
	multiplayer.server_disconnected.connect(_on_mp_server_disconnected)


func _process(delta: float) -> void:
	if _hosting_discovery and _udp_host != null:
		_poll_host_discovery(delta)
	if _scanning_discovery and _udp_client != null:
		_poll_client_discovery(delta)


func start_host(map_id: String, host_role: String) -> Error:
	stop_all()
	lobby_map_id = map_id
	lobby_host_role = host_role

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(GAME_PORT, 1)
	if err != OK:
		_peer = null
		status_changed.emit("Failed to open server on port %d (err %d)" % [GAME_PORT, err])
		return err

	multiplayer.multiplayer_peer = _peer
	is_pvp_active = true
	is_host = true
	opponent_peer_id = 0

	_start_host_discovery()
	var ips := get_private_ipv4_addresses()
	host_started.emit(ips, GAME_PORT)
	status_changed.emit("Hosting on Wi-Fi / Hotspot. Waiting for Player 2...")
	return OK


func update_host_room_info(map_id: String, host_role: String) -> void:
	lobby_map_id = map_id
	lobby_host_role = host_role


func start_scan() -> void:
	stop_all()
	_scanning_discovery = true
	_discovered_rooms.clear()
	_probe_timer = 0.0

	_udp_client = PacketPeerUDP.new()
	_udp_client.set_broadcast_enabled(true)
	var err := _udp_client.bind(DISCOVERY_BCAST_PORT)
	if err != OK:
		# Fallback to ephemeral port (handles running multiple clients on same OS)
		_udp_client.close()
		err = _udp_client.bind(0)
	if err != OK:
		_udp_client = null
		_scanning_discovery = false
		status_changed.emit("UDP scan unavailable; enter Host IP directly.")
		return

	_send_client_probes()
	status_changed.emit("Scanning Wi-Fi / Hotspot for nearby hosts...")


func join_ip(ip_address: String) -> Error:
	var clean_ip := ip_address.strip_edges()
	if clean_ip.is_empty():
		status_changed.emit("Enter a valid Host IP address.")
		return ERR_INVALID_PARAMETER

	stop_all()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(clean_ip, GAME_PORT)
	if err != OK:
		_peer = null
		status_changed.emit("Could not start client to %s (err %d)" % [clean_ip, err])
		return err

	multiplayer.multiplayer_peer = _peer
	is_pvp_active = true
	is_host = false
	opponent_peer_id = 1
	status_changed.emit("Connecting to %s:%d..." % [clean_ip, GAME_PORT])
	return OK


func stop_all() -> void:
	_hosting_discovery = false
	_scanning_discovery = false
	if _udp_host != null:
		_udp_host.close()
		_udp_host = null
	if _udp_client != null:
		_udp_client.close()
		_udp_client = null

	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_peer = null
	is_pvp_active = false
	is_host = false
	opponent_peer_id = 0
	_discovered_rooms.clear()


func has_opponent() -> bool:
	return is_pvp_active and opponent_peer_id != 0


func get_private_ipv4_addresses() -> Array[String]:
	var preferred: Array[String] = []
	var others: Array[String] = []
	for addr in IP.get_local_addresses():
		if addr.find(":") != -1 or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10.") or _is_172_private(addr):
			if not preferred.has(addr):
				preferred.append(addr)
		elif addr.find(".") != -1:
			if not others.has(addr):
				others.append(addr)
	for o in others:
		preferred.append(o)
	if preferred.is_empty():
		preferred.append("127.0.0.1")
	return preferred


func get_suggested_gateway_ip() -> String:
	for ip in get_private_ipv4_addresses():
		var parts := ip.split(".")
		if parts.size() == 4 and ip != "127.0.0.1":
			return "%s.%s.%s.1" % [parts[0], parts[1], parts[2]]
	return "192.168.43.1"


func _is_172_private(addr: String) -> bool:
	if not addr.begins_with("172."):
		return false
	var parts := addr.split(".")
	if parts.size() != 4:
		return false
	var second := int(parts[1])
	return second >= 16 and second <= 31


func _start_host_discovery() -> void:
	_udp_host = PacketPeerUDP.new()
	_udp_host.set_broadcast_enabled(true)
	var err := _udp_host.bind(DISCOVERY_PROBE_PORT)
	if err != OK:
		_udp_host.close()
		_udp_host = null
		_hosting_discovery = false
		return
	_hosting_discovery = true
	_bcast_timer = 0.0
	_broadcast_host_announcement()


func _poll_host_discovery(delta: float) -> void:
	while _udp_host.get_available_packet_count() > 0:
		var pkt := _udp_host.get_packet()
		var sender_ip := _udp_host.get_packet_ip()
		var sender_port := _udp_host.get_packet_port()
		var msg := pkt.get_string_from_utf8()
		if msg == MAGIC_PROBE:
			_send_announce_to(sender_ip, sender_port)

	_bcast_timer += delta
	if _bcast_timer >= 1.0:
		_bcast_timer = 0.0
		_broadcast_host_announcement()


func _broadcast_host_announcement() -> void:
	if _udp_host == null:
		return
	var targets := _collect_broadcast_targets()
	for t in targets:
		_send_announce_to(t, DISCOVERY_BCAST_PORT)


func _send_announce_to(dest_ip: String, dest_port: int) -> void:
	if _udp_host == null or dest_ip.is_empty():
		return
	var payload := "%s|%s|%s|%d" % [MAGIC_ANNOUNCE, lobby_map_id, lobby_host_role, GAME_PORT]
	_udp_host.set_dest_address(dest_ip, dest_port)
	_udp_host.put_packet(payload.to_utf8_buffer())


func _poll_client_discovery(delta: float) -> void:
	var changed := false
	while _udp_client.get_available_packet_count() > 0:
		var pkt := _udp_client.get_packet()
		var sender_ip := _udp_client.get_packet_ip()
		var msg := pkt.get_string_from_utf8()
		if msg.begins_with(MAGIC_ANNOUNCE + "|"):
			var parts := msg.split("|")
			if parts.size() >= 4:
				_discovered_rooms[sender_ip] = {
					"ip": sender_ip,
					"map_id": parts[1],
					"host_role": parts[2],
					"port": int(parts[3]),
					"last_seen": Time.get_ticks_msec() * 0.001,
				}
				changed = true

	# Prune stale hosts (> 4.5s without response)
	var now_sec := Time.get_ticks_msec() * 0.001
	var stale: Array[String] = []
	for ip_key in _discovered_rooms.keys():
		if now_sec - float(_discovered_rooms[ip_key]["last_seen"]) > 4.5:
			stale.append(ip_key)
	for ip_key in stale:
		_discovered_rooms.erase(ip_key)
		changed = true

	_probe_timer += delta
	if _probe_timer >= 0.9:
		_probe_timer = 0.0
		_send_client_probes()

	if changed:
		var list: Array[Dictionary] = []
		for r in _discovered_rooms.values():
			list.append(r)
		rooms_discovered.emit(list)


func _send_client_probes() -> void:
	if _udp_client == null:
		return
	var buf := MAGIC_PROBE.to_utf8_buffer()
	var targets := _collect_broadcast_targets()
	# Also probe common Android & Windows Hotspot host gateways directly
	for extra in ["192.168.43.1", "192.168.49.1", "192.168.137.1", "127.0.0.1"]:
		if not targets.has(extra):
			targets.append(extra)
	for t in targets:
		_udp_client.set_dest_address(t, DISCOVERY_PROBE_PORT)
		_udp_client.put_packet(buf)


func _collect_broadcast_targets() -> Array[String]:
	var targets: Array[String] = ["255.255.255.255"]
	for ip in get_private_ipv4_addresses():
		var parts := ip.split(".")
		if parts.size() == 4 and ip != "127.0.0.1":
			var bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			var gw := "%s.%s.%s.1" % [parts[0], parts[1], parts[2]]
			if not targets.has(bcast):
				targets.append(bcast)
			if not targets.has(gw):
				targets.append(gw)
	return targets


func _on_mp_peer_connected(id: int) -> void:
	if is_host:
		opponent_peer_id = id
		status_changed.emit("Opponent connected! Ready to start.")
		peer_joined.emit(id)


func _on_mp_peer_disconnected(id: int) -> void:
	if is_host and id == opponent_peer_id:
		opponent_peer_id = 0
		status_changed.emit("Opponent disconnected.")
		peer_left.emit(id)


func _on_mp_connected_to_server() -> void:
	_scanning_discovery = false
	if _udp_client != null:
		_udp_client.close()
		_udp_client = null
	opponent_peer_id = 1
	status_changed.emit("Connected to Host! Waiting for match start...")
	client_connected.emit()


func _on_mp_connection_failed() -> void:
	stop_all()
	status_changed.emit("Connection failed. Check Wi-Fi / Hotspot & IP.")
	client_disconnected.emit("Connection failed.")


func _on_mp_server_disconnected() -> void:
	stop_all()
	status_changed.emit("Host ended the session.")
	client_disconnected.emit("Host disconnected.")
