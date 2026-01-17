extends GPUParticles3D

func _ready():
	# Start emitting immediately when spawned
	emitting = true
	
	# Wait for the lifetime of the particles plus a small buffer
	# so the fade-out finishes before the node is deleted
	await get_tree().create_timer(lifetime + 0.5).timeout
	queue_free()
