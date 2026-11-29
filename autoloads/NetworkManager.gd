## NetworkManager.gd
## ============================================================
## Multiplayer network layer stub (Autoload: "NetworkManager")
##
## Wraps Godot's ENetMultiplayerPeer / WebSocketMultiplayerPeer.
## Actual implementation belongs to the Multiplayer Engineer.
##
## Public interface (do not change signatures without team sync):
##   host_game(port)  → starts an ENet server
##   join_game(ip, port) → connects as client
##   disconnect_all()    → clean shutdown
##
## Owner: Multiplayer Engineer
## ============================================================
extends Node

const DEFAULT_PORT: int = 7777
const MAX_PEERS: int    = 4

# ------------------------------------------------------------------
# Internal
# ------------------------------------------------------------------
var _peer: ENetMultiplayerPeer = null

# ------------------------------------------------------------------
# Godot callbacks
# ------------------------------------------------------------------
func _ready() -> void:
	# Wire up Godot's built-in multiplayer signals.
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

# ------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------

## Start an ENet server on [param port].
func host_game(port: int = DEFAULT_PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_PEERS)
	if err != OK:
		push_error("NetworkManager: failed to create server on port %d (err %d)" % [port, err])
		return err
	multiplayer.multiplayer_peer = _peer
	print("NetworkManager: hosting on port ", port)
	return OK

## Connect to an ENet server at [param ip]:[param port].
func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip, port)
	if err != OK:
		push_error("NetworkManager: failed to connect to %s:%d (err %d)" % [ip, port, err])
		return err
	multiplayer.multiplayer_peer = _peer
	print("NetworkManager: connecting to %s:%d" % [ip, port])
	return OK

## Cleanly shut down any active connection.
func disconnect_all() -> void:
	if _peer:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_peer = null

# ------------------------------------------------------------------
# Signal handlers (forward to EventBus)
# ------------------------------------------------------------------
func _on_peer_connected(id: int) -> void:
	print("NetworkManager: peer connected → ", id)
	# TODO: exchange player name via RPC, then emit:
	# EventBus.peer_joined.emit(id, player_name)

func _on_peer_disconnected(id: int) -> void:
	print("NetworkManager: peer disconnected → ", id)
	EventBus.peer_left.emit(id)

func _on_connected_to_server() -> void:
	print("NetworkManager: connected to server as peer ", multiplayer.get_unique_id())

func _on_connection_failed() -> void:
	push_error("NetworkManager: connection failed")

func _on_server_disconnected() -> void:
	push_error("NetworkManager: server disconnected")
	disconnect_all()
