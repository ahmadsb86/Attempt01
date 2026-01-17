extends Node3D

var multiplayer_peer = ENetMultiplayerPeer.new()

@onready var menu = $Menu


func _on_join_pressed():
	var port = str($Menu/Port.text).to_int()
	multiplayer_peer.create_client("localhost", port)
	multiplayer.multiplayer_peer = multiplayer_peer
	menu.visible = false


func _on_host_pressed():
	var port = str($Menu/Port.text).to_int()
	multiplayer_peer.create_server(port)
	multiplayer.multiplayer_peer = multiplayer_peer
	multiplayer_peer.peer_connected.connect(func(id): add_player_character(id))
	menu.visible = false
	add_player_character()
	#  Start the debug loop
	#start_debug_knockback_timer()

func start_debug_knockback_timer():
	while true:
		await get_tree().create_timer(2.0).timeout
		# Loop through all nodes in the 'players' group
		for player in get_tree().get_nodes_in_group("players"):
			# Target the specific peer that owns this player
			var knockback = Vector3(0, 3, 20) # 10 strength in Z
			player.receive_knockback_rpc.rpc_id(player.get_multiplayer_authority(), knockback)


func add_player_character(id=1):
	var character = preload("res://player.tscn").instantiate()
	character.name = str(id)
	#var spawn_node = $SpawnPoints/Spawn1
	#if spawn_node.is_inside_tree():
		#character.global_position = spawn_node.global_position
	#else:
		## Fallback if tree isn't ready
		#character.global_position = Vector3(0, 5, 0)
	add_child(character, true)
