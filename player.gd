extends CharacterBody3D

# Movement Constants
const GRAVITY = 15
const SPEED = 3.5
const SLIDE_SPEED = 10.0
const JUMP_VELOCITY = 4
const SERVER_REACH = 4.5

# Building Tracker
var building_registry = {} # Stores Vector3: String (type)

# Settings
var sens = 0.1
var particle_scene = preload("res://HitParticles.tscn")
var floor_scene = preload("res://floor.tscn")
var ramp_scene = preload("res://ramp.tscn")

# Sliding State
var is_sliding = false
var slide_timer = 0.0
var slide_max_time = 0.5
var slide_vector = Vector3.ZERO

# Networking Variables (Synced via MultiplayerSynchronizer)
@export var sync_position: Vector3
@export var sync_velocity: Vector3
@export var sync_rotation: float

@onready var camera = $Camera3D
@onready var bodyMesh = $MeshInstance3D
@onready var arm = $arm
@onready var synchronizer = $MultiplayerSynchronizer
@onready var reach_ray = $Camera3D/RayCast3D
@onready var hud = $HUD
@onready var ground_cast = $GroundCast

func _ready():
	add_to_group("players")
	reach_ray.add_exception(self) # Ignore own body
	
	# Set authority based on node name (assigned in Main.gd)
	synchronizer.set_multiplayer_authority(str(name).to_int())
	camera.current = synchronizer.is_multiplayer_authority()
	
	if synchronizer.is_multiplayer_authority():
		bodyMesh.visible = false
		arm.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.show()
	else:
		hud.hide()

func _physics_process(delta: float) -> void:
	if synchronizer.is_multiplayer_authority():
		_handle_authority_physics(delta)
	else:
		_handle_remote_interpolation(delta)

func _handle_authority_physics(delta: float):
	# 1. Get Input
	var direction = Vector3.ZERO
	if Input.is_key_pressed(KEY_W): direction -= global_transform.basis.z
	elif Input.is_key_pressed(KEY_S): direction += global_transform.basis.z
	if Input.is_key_pressed(KEY_A): direction -= global_transform.basis.x
	elif Input.is_key_pressed(KEY_D): direction += global_transform.basis.x
	var move_dir = direction.normalized()

	# 2. Handle Sliding Logic
	if Input.is_key_pressed(KEY_CTRL) and is_on_floor() and not is_sliding and move_dir != Vector3.ZERO:
		is_sliding = true
		slide_timer = slide_max_time
		slide_vector = move_dir
		velocity.x = slide_vector.x * SLIDE_SPEED
		velocity.z = slide_vector.z * SLIDE_SPEED

	var target_vel_x = move_dir.x * SPEED
	var target_vel_z = move_dir.z * SPEED
	var weight = 25.0 * delta 
	
	if is_sliding:
		slide_timer -= delta
		target_vel_x = slide_vector.x * SLIDE_SPEED
		target_vel_z = slide_vector.z * SLIDE_SPEED
		weight = 3.0 * delta # Lower friction while sliding
		if slide_timer <= 0 or not is_on_floor():
			is_sliding = false
	elif is_on_floor():
		weight = 75.0 * delta # High friction on floor

	# 3. Apply Velocity
	velocity.x = lerp(velocity.x, target_vel_x, weight)
	velocity.z = lerp(velocity.z, target_vel_z, weight)
	
	if Input.is_action_pressed("ui_accept") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		is_sliding = false
	
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	move_and_slide()
	
	# 4. Update Sync Vars for others
	sync_position = global_position
	sync_velocity = velocity
	sync_rotation = rotation.y

func _handle_remote_interpolation(delta: float):
	# Dead Reckoning: Keep moving in last known velocity
	global_position += sync_velocity * delta
	# Interpolate to actual server position
	global_position = global_position.lerp(sync_position, 15.0 * delta)
	rotation.y = lerp_angle(rotation.y, sync_rotation, 15.0 * delta)

func _input(event):
	if not synchronizer.is_multiplayer_authority(): return

	if event is InputEventKey and event.is_pressed() and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
	
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-deg_to_rad(event.relative.x) * sens)
		var change = -deg_to_rad(event.relative.y) * sens
		camera.rotation.x = clamp(camera.rotation.x + change, deg_to_rad(-89.9), deg_to_rad(89.9))

	if event.is_action_pressed("attack"):
		perform_attack_attempt()
		
	if event.is_action_pressed("floor"):
		attempt_floor()
	if event.is_action_pressed("ramp"):
		attempt_ramp()

func attempt_floor():
	if not is_on_floor():
		return
	var spawn_pos
	if reach_ray.is_colliding():
		var target = reach_ray.get_collider()
		var hit_pos = reach_ray.get_collision_point()
		if target is Ramp:
			print(target.rotation.y)
			spawn_pos = target.global_position + target.get_pointing()
			#if abs(diff.y) <= 0.5:
				# build on top
			
		if target is Floor:
			var diff = hit_pos - target.global_position
			print(diff)
			if abs(diff.x) + abs(diff.z) >= 1:
				#z pos or x pos
				if abs(diff.x) >= abs(diff.z):
					# x pos
					print("xpos")
					spawn_pos = target.global_position + Vector3(1,0,0)
				else:
					# z neg
					print("zneg")
					spawn_pos = target.global_position + Vector3(0,0,-1)
			else:
				if abs(diff.x) >= abs(diff.z):
					# z pos
					print("zpos")
					spawn_pos = target.global_position + Vector3(0,0,1)
				else:
					print("xneg")
					spawn_pos = target.global_position + Vector3(-1,0,0)
	else:
		var ground = get_last_slide_collision().get_collider()
		if ground_cast.is_colliding():
			ground = ground_cast.get_collider()
		if ground is Floor:
			var ray_direction = (reach_ray.to_global(reach_ray.target_position) - reach_ray.global_position).normalized()
			ray_direction.y = 0
			if abs(ray_direction.x) > abs(ray_direction.z):
				ray_direction.z = 0
			else: 
				ray_direction.x = 0
			ray_direction = ray_direction.normalized()
			spawn_pos = ground.global_position + ray_direction
	
	if spawn_pos and not is_buildable_at_location(spawn_pos):
		request_build.rpc_id(1, spawn_pos, "floor")
	else:
		print("preventing dup build")

func attempt_ramp():
	if reach_ray.is_colliding():
		var target = reach_ray.get_collider()
		if target.get_tree().current_scene:
			var ray_direction = (reach_ray.to_global(reach_ray.target_position) - reach_ray.global_position).normalized()
			ray_direction.y = 0
			if abs(ray_direction.x) > abs(ray_direction.z):
				ray_direction.z = 0
			else: 
				ray_direction.x = 0
			ray_direction = ray_direction.normalized()
			var spawn_pos = target.global_position + Vector3(0,1,0)
			if not is_buildable_at_location(spawn_pos):
				request_build.rpc_id(1, spawn_pos, "ramp")

func is_buildable_at_location(target_pos: Vector3) -> bool:
	# Check registry for any building at the snapped coordinate
	print(building_registry)
	for existing_pos in building_registry.keys():
		if existing_pos.distance_to(target_pos) < 0.1:
			return true
	return false

func perform_attack_attempt():
	if reach_ray.is_colliding():
		var target = reach_ray.get_collider()
		if target.is_in_group("buildable"):
			request_deletion.rpc_id(1, target.get_path())
			print("ok he was hitting a shit")
			return
		if target is CharacterBody3D and target.has_method("receive_knockback_rpc"):
			var knockback_strength = 20
			var dir = (target.global_position - global_position).normalized()
			var knockback_vector = (dir + Vector3(0, 0.5, 0)).normalized() * knockback_strength
			handle_hit.rpc_id(1, target.get_path(), knockback_vector)

@rpc("any_peer", "call_local")
func handle_hit(target_path, knockback_vector):
	if not multiplayer.is_server(): return
	var target_node = get_node(target_path)
	if target_node and global_position.distance_to(target_node.global_position) <= SERVER_REACH:
		target_node.receive_knockback_rpc.rpc_id(target_node.get_multiplayer_authority(), knockback_vector)
		play_hit_effects.rpc(target_node.global_position)

@rpc("authority", "call_local", "reliable")
func receive_knockback_rpc(strength_vector: Vector3):
	velocity += strength_vector

@rpc("authority", "call_local", "unreliable")
func play_hit_effects(pos: Vector3):
	var p = particle_scene.instantiate()
	get_tree().root.add_child(p)
	p.global_position = pos

@rpc("any_peer", "call_local")
func request_build(pos: Vector3, type: String):
	if not multiplayer.is_server(): return
	var dist = global_position.distance_to(pos)
	if dist <= SERVER_REACH + 2.0:
		if type == "floor":
			spawn_floor.rpc(pos)
		else:
			spawn_ramp.rpc(pos)

@rpc("authority", "call_local", "reliable")
func spawn_floor(pos: Vector3):
	var f = floor_scene.instantiate()
	get_tree().root.add_child(f)
	f.global_position = pos
	f.add_to_group("buildable")
	building_registry[pos] = "floor" # Registry Update

@rpc("authority", "call_local", "reliable")
func spawn_ramp(pos: Vector3):
	var f = ramp_scene.instantiate()
	get_tree().root.add_child(f)
	f.global_position = pos
	f.add_to_group("buildable")
	building_registry[pos] = "ramp" # Registry Update

@rpc("any_peer", "call_local")
func request_deletion(target_path: NodePath):
	if not multiplayer.is_server(): return
	var target_node = get_node_or_null(target_path)
	if target_node and global_position.distance_to(target_node.global_position) <= SERVER_REACH + 2.0:
		delete_node.rpc(target_path)

@rpc("authority", "call_local", "reliable")
func delete_node(target_path: NodePath):
	var target_node = get_node_or_null(target_path)
	if target_node:
		# Remove from registry before deletion
		building_registry.erase(target_node.global_position)
		play_hit_effects(target_node.global_position)
		target_node.queue_free()
