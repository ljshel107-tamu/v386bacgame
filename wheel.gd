extends Node2D

signal spin_completed(prize_index: int)

@export var total_slices: int = 7
@onready var wheel_sprite: Sprite2D = $WheelSprite

var is_spinning: bool = false

func spin() -> void:
	if is_spinning:
		return
	is_spinning = true
	
	# Pick random winning slice (0 through 6)
	var winning_index: int = randi() % total_slices
	
	# Calculate slice angle step in radians
	var slice_angle: float = (2.0 * PI) / float(total_slices)
	
	# Add 5 full rotations (10 * PI) + slice angle offset
	var target_rotation: float = rotation + (10.0 * PI) + (winning_index + randf_range(0,1)) * slice_angle
	
	# Smoothly animate spin with deceleration
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "rotation", PI, 0.4)
	tween.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "rotation", target_rotation, 6.0)
	
	await tween.finished
	is_spinning = false
	
	# Announce completion and slice outcome
	spin_completed.emit(winning_index)
	
