extends CharacterBody2D

@export var player_id: int = 0:
	set(value):
		player_id = value
		_update_player_identity()

@export var character_data: CharacterData:
	set(value):
		character_data = value
		_apply_character_data()

@export var device_id: int = -1

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var label: Label = $PlayerLabel

func _ready() -> void:
	_update_player_identity()
	_apply_character_data()

func _update_player_identity() -> void:
	if not is_node_ready():
		await ready
		
	if label:
		label.text = "P" + str(player_id + 1)

func _apply_character_data() -> void:
	if not is_node_ready() or character_data == null:
		return
		
	# Update visual sprite texture, scale, and offset
	if sprite and character_data.texture:
		sprite.texture = character_data.texture
		sprite.scale = character_data.sprite_scale
		sprite.offset = character_data.sprite_offset

	# Update collision shape
	if collision_shape and character_data.collision_shape:
		# Duplicate the shape instance so changes don't affect other nodes
		collision_shape.shape = character_data.collision_shape.duplicate()

func set_movement_enabled(enabled: bool) -> void:
	set_physics_process(enabled)
	set_process_unhandled_input(enabled)
