extends Node2D

enum State { WAITING_FOR_INPUT, SPINNING, MOVING_PLAYER, GAME_OVER }
var current_state: State = State.WAITING_FOR_INPUT

var players: Array[Node2D] = []
var current_player_index: int = 0
var current_player: Node2D = null

@onready var wheel: Node2D = $Wheel
@onready var spin_button_sprite: Sprite2D = $Buttons/Spin
@onready var skip_button_sprite: Sprite2D = $Buttons/Skip

@export var spin_normal_tex: Texture2D
@export var spin_pressed_tex: Texture2D
@export var skip_normal_tex: Texture2D
@export var skip_pressed_tex: Texture2D

@export var player_scene: PackedScene = preload("res://Player.tscn")
@export var character_list: Array[CharacterData] = [] # Assign your 4 character resources in Inspector
@export var num_players: int = 4

@onready var waiting_stage: Marker2D = $Positions/Waiting
@onready var active_stage: Marker2D = $Positions/Active
@onready var done_stage: Marker2D = $Positions/Done

func _ready() -> void:
	wheel.spin_completed.connect(_on_wheel_spin_completed)
	
	# Spawn 4 players
	spawn_players()
	
	if players.size() > 0:
		start_next_player_turn()

func spawn_players() -> void:
	for child in $Players.get_children():
		child.queue_free()
	players.clear()

	for i in range(4):
		var p = player_scene.instantiate()
		p.player_id = i
		p.device_id = i
		
		# Assign unique character data if available in the array
		if i < character_list.size() and character_list[i] != null:
			p.character_data = character_list[i]
			
		p.set_movement_enabled(false)
		
		$Players.add_child(p)
		players.append(p)
		
		p.global_position = waiting_stage.global_position + Vector2(i * 35, 0)

func start_next_player_turn() -> void:
	if current_player_index >= players.size():
		current_state = State.GAME_OVER
		print("All players finished!")
		return
		
	current_player = players[current_player_index]
	current_state = State.MOVING_PLAYER
	
	# Animate active player from Left Stage to Center Stage
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(current_player, "global_position", active_stage.global_position, 1.0)
	await tween.finished
	
	current_state = State.WAITING_FOR_INPUT

func _unhandled_input(event: InputEvent) -> void:
	if current_state != State.WAITING_FOR_INPUT or current_player == null:
		return
		
	if event.is_action_pressed("action1"):
		handle_spin_choice()
	elif event.is_action_pressed("action2"):
		handle_skip_choice()

func handle_spin_choice() -> void:
	current_state = State.SPINNING
	if spin_pressed_tex: spin_button_sprite.texture = spin_pressed_tex
	wheel.spin()
	await Engine.get_main_loop().create_timer(1.0).timeout
	spin_button_sprite.texture = spin_normal_tex

func handle_skip_choice() -> void:
	current_state = State.SPINNING
	if skip_pressed_tex: skip_button_sprite.texture = skip_pressed_tex
	await Engine.get_main_loop().create_timer(1.0).timeout
	skip_button_sprite.texture = skip_normal_tex
	
	print("Player ", current_player_index + 1, " skipped their turn! Penalty applied.")
	await get_tree().create_timer(1.0).timeout
	finish_turn()

func _on_wheel_spin_completed(winning_slice_index: int) -> void:
	print("Wheel stopped on slice index ", winning_slice_index, " for Player ", current_player_index + 1)
	await get_tree().create_timer(1.0).timeout
	finish_turn()

func finish_turn() -> void:
	current_state = State.MOVING_PLAYER
	
	# Offset finished players on Right Stage so they line up neatly
	var destination: Vector2 = done_stage.global_position + Vector2(current_player_index * 35, 0)
	
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(current_player, "global_position", destination, 1.0)
	await tween.finished
	
	current_player_index += 1
	start_next_player_turn()
