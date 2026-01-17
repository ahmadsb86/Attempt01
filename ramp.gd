extends Node3D
class_name Ramp

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

func get_pointing() -> Vector3:
	var r = int(rad_to_deg(rotation.y)) % 360
	if r < 0:
		r += 360
	if bw(r, -45,45):
		print("x neg")
		return Vector3(-1,0,0)
	if bw(r, 45,135):
		print("z pos")
		return Vector3(0,0,1)
	if bw(r, 135, 225):
		print("x pos")
		return Vector3(1,0,0)
	if bw(r, 225, 405):
		print("z neg")
		return Vector3(0,0,-1)
	return Vector3(0,1,0)

func get_top_floor_pos_delta() -> Vector3:
	var r = int(rad_to_deg(rotation.y)) % 360
	if r < 0:
		r += 360
	if bw(r, -45,45):
		print("x neg")
		return Vector3(-1,0,0)
	if bw(r, 45,135):
		print("z pos")
		return Vector3(-1,0,1)
	if bw(r, 135, 225):
		print("x pos")
		return Vector3(0,0,1)
	if bw(r, 225, 405):
		print("z neg")
		return Vector3(0,0,0)
	return Vector3(0,1,0)
	
func bw(a,b,c) -> bool:
	if a >= b and a <= c:
		return true
	return false

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
