extends Node2D

signal minigame_finished(results: Array[Dictionary])

@export_group("Scene & Player Setup")
@export var player_scene: PackedScene = preload("res://Player.tscn")
@export var qte_prompt_scene: PackedScene = preload("res://QTEPrompt.tscn")
@export var character_list: Array[CharacterData] = []
@export var player_count: int = 4
@export var filter_by_device_id: bool = true
@export var start_x_ratio: float = 0.45 ## 0.0 = EatThreshold, 1.0 = MaxEdgeThreshold
@export var prompt_offset: Vector2 = Vector2(0.0, -85.0)
@export var draw_placeholder_visuals: bool = true

@export_group("Difficulty Ramp (No Time Limit)")
@export var difficulty_ramp_duration: float = 45.0 ## Seconds until difficulty hits max intensity
@export var shrink_duration_start: float = 1.65
@export var shrink_duration_end: float = 0.72
@export var qte_buffer_start: float = 1.40
@export var qte_buffer_end: float = 0.0 ## Shrinks to zero buffer
@export_range(0.0, 1.0) var two_button_threshold: float = 0.25
@export_range(0.0, 1.0) var three_button_threshold: float = 0.60

@export_group("Scroll Speed & Proportional Physics")
@export var base_scroll_speed: float = 400.0
@export var end_scroll_speed_multiplier: float = 1.35
## All accelerations & penalties below are multiplied by current_scroll_speed
@export var drag_accel_ratio_start: float = 0.18
@export var drag_accel_ratio_end: float = 0.30
@export var boost_accel_ratio_start: float = 0.95
@export var boost_accel_ratio_end: float = 0.48
@export var boost_decay_ratio_start: float = 0.85
@export var boost_decay_ratio_end: float = 1.85
@export var miss_penalty_ratio_start: float = 0.25
@export var miss_penalty_ratio_end: float = 0.48
@export var max_rel_speed_ratio: float = 1.40

@export_group("Scoring & Max-Edge Multiplier")
@export var base_points_per_sec: float = 10.0
@export var max_edge_tolerance: float = 2.0
@export var max_edge_multiplier_rate: float = 0.25

@onready var scrolling_bg: Node2D = $ScrollingBackground
@onready var creature: Node2D = $Creature
@onready var tracks_node: Node2D = $Tracks
@onready var eat_threshold: Marker2D = $Boundaries/EatThreshold
@onready var max_edge_threshold: Marker2D = $Boundaries/MaxEdgeThreshold
@onready var players_container: Node2D = $Players
@onready var qte_container: Node2D = $QTEContainer

var _elapsed_time: float = 0.0
var _is_running: bool = false
var _player_states: Array[Dictionary] = []
var _creature_home_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	if creature != null:
		_creature_home_pos = creature.global_position
	_spawn_players()
	_is_running = true
	queue_redraw()


func _spawn_players() -> void:
	for child: Node in players_container.get_children():
		child.queue_free()
	for child: Node in qte_container.get_children():
		child.queue_free()
	_player_states.clear()

	var lanes: Array[Marker2D] = []
	for child: Node in tracks_node.get_children():
		if child is Marker2D:
			lanes.append(child)

	var min_x: float = eat_threshold.global_position.x
	var max_x: float = max_edge_threshold.global_position.x
	var start_x: float = lerpf(min_x, max_x, start_x_ratio)

	var count: int = mini(player_count, lanes.size())
	for i: int in range(count):
		var p: CharacterBody2D = player_scene.instantiate() as CharacterBody2D
		p.player_id = i
		p.device_id = i
		if i < character_list.size() and character_list[i] != null:
			p.character_data = character_list[i]
		p.set_movement_enabled(false)

		players_container.add_child(p)
		p.global_position = Vector2(start_x, lanes[i].global_position.y)

		var prompt: QTEPrompt = qte_prompt_scene.instantiate() as QTEPrompt
		qte_container.add_child(prompt)
		prompt.global_position = p.global_position + prompt_offset
		prompt.button_resolved.connect(_on_qte_button_resolved)
		prompt.sequence_completed.connect(_on_qte_sequence_completed)

		_player_states.append({
			"player_id": i,
			"device_id": i,
			"node": p,
			"prompt": prompt,
			"alive": true,
			"rel_vx": 0.0,
			"boost_accel": 0.0,
			"score": 0.0,
			"multiplier": 1.0,
			"qte_buffer": 0.5,
			"waiting_for_qte": false,
			"survival_time": 0.0
		})


func _process(delta: float) -> void:
	if not _is_running:
		return

	_elapsed_time += delta
	var progress: float = clampf(_elapsed_time / maxf(difficulty_ramp_duration, 0.1), 0.0, 1.0)

	var current_scroll_speed: float = base_scroll_speed * lerpf(1.0, end_scroll_speed_multiplier, progress)
	if scrolling_bg != null and "scroll_speed" in scrolling_bg:
		scrolling_bg.scroll_speed = current_scroll_speed

	var drag_accel: float = current_scroll_speed * lerpf(drag_accel_ratio_start, drag_accel_ratio_end, progress)
	var boost_decay: float = current_scroll_speed * lerpf(boost_decay_ratio_start, boost_decay_ratio_end, progress)
	var max_rel_vx: float = current_scroll_speed * max_rel_speed_ratio

	var min_x: float = eat_threshold.global_position.x
	var max_x: float = max_edge_threshold.global_position.x
	var alive_count: int = 0

	for state: Dictionary in _player_states:
		if not bool(state["alive"]):
			continue

		alive_count += 1
		state["survival_time"] = float(state["survival_time"]) + delta

		var p_node: Node2D = state["node"]
		var prompt: QTEPrompt = state["prompt"]

		# Net acceleration: decaying positive QTE boost minus constant drag
		var rel_vx: float = state["rel_vx"]
		var boost_accel: float = state["boost_accel"]
		var net_accel: float = boost_accel - drag_accel

		rel_vx = clampf(rel_vx + net_accel * delta, -max_rel_vx, max_rel_vx)
		boost_accel = move_toward(boost_accel, 0.0, boost_decay * delta)

		state["rel_vx"] = rel_vx
		state["boost_accel"] = boost_accel

		var next_x: float = p_node.global_position.x + rel_vx * delta

		# Right screen boundary clamp & absolute max-edge multiplier
		if next_x >= max_x - max_edge_tolerance:
			next_x = minf(next_x, max_x)
			if rel_vx > 0.0:
				state["rel_vx"] = 0.0
			state["multiplier"] = float(state["multiplier"]) + max_edge_multiplier_rate * delta

		p_node.global_position.x = next_x

		# Keep QTE prompt anchored above the player, clamped horizontally on screen
		prompt.global_position = Vector2(
			clampf(p_node.global_position.x + prompt_offset.x, min_x + 70.0, max_x - 70.0),
			p_node.global_position.y + prompt_offset.y
		)

		# Accumulate points using personal multiplier
		state["score"] = float(state["score"]) + base_points_per_sec * float(state["multiplier"]) * delta

		# Creature elimination check
		if p_node.global_position.x <= min_x:
			_eliminate_player(state)
			alive_count -= 1
			continue

		# Spawn next QTE sequence once buffer expires (buffer shrinks to 0 over time)
		if not bool(state["waiting_for_qte"]):
			var buf: float = float(state["qte_buffer"]) - delta
			state["qte_buffer"] = buf
			if buf <= 0.0:
				_trigger_player_qte(state, progress)

	if draw_placeholder_visuals:
		queue_redraw()

	# Only win condition: 1 survivor remains (creature is satisfied)
	if alive_count <= 1:
		_end_minigame()


func _draw() -> void:
	if not draw_placeholder_visuals:
		return

	var min_x: float = eat_threshold.global_position.x
	var max_x: float = max_edge_threshold.global_position.x

	# Draw horizontal track guides
	for child: Node in tracks_node.get_children():
		if child is Marker2D:
			var y: float = (child as Marker2D).global_position.y
			draw_line(Vector2(min_x, y), Vector2(max_x, y), Color(1.0, 1.0, 1.0, 0.15), 2.0)

	# Draw EatThreshold (red) and MaxEdgeThreshold (gold) lines
	draw_line(Vector2(min_x, 80.0), Vector2(min_x, 640.0), Color(1.0, 0.25, 0.25, 0.5), 2.0)
	draw_line(Vector2(max_x, 80.0), Vector2(max_x, 640.0), Color(1.0, 0.85, 0.2, 0.4), 2.0)

	# Draw placeholder creature if $Creature has no child sprites yet
	if creature != null and creature.get_child_count() == 0:
		var c_pos: Vector2 = creature.global_position
		draw_rect(Rect2(c_pos - Vector2(70.0, 180.0), Vector2(140.0, 360.0)), Color(0.55, 0.12, 0.22, 0.9), true)
		draw_circle(c_pos + Vector2(35.0, -50.0), 12.0, Color(1.0, 0.9, 0.2, 1.0))
		draw_circle(c_pos + Vector2(35.0, 50.0), 12.0, Color(1.0, 0.9, 0.2, 1.0))


func _get_current_combo_length(progress: float) -> int:
	if progress >= three_button_threshold:
		return 3
	if progress >= two_button_threshold:
		return 2
	return 1


func _trigger_player_qte(state: Dictionary, progress: float) -> void:
	state["waiting_for_qte"] = true

	var combo_length: int = _get_current_combo_length(progress)
	var shrink_time: float = lerpf(shrink_duration_start, shrink_duration_end, progress)
	var current_id: int = state["player_id"]

	var other_sequences: Array = []
	for other: Dictionary in _player_states:
		if bool(other["alive"]) and int(other["player_id"]) != current_id:
			var other_prompt: QTEPrompt = other["prompt"]
			if not other_prompt.active_actions.is_empty():
				other_sequences.append(other_prompt.active_actions)

	var prompt: QTEPrompt = state["prompt"]
	prompt.start_sequence(
		current_id,
		int(state["device_id"]),
		combo_length,
		shrink_time,
		filter_by_device_id,
		other_sequences
	)


func _on_qte_button_resolved(player_id: int, is_hit: bool) -> void:
	if not _is_running or player_id < 0 or player_id >= _player_states.size():
		return

	var state: Dictionary = _player_states[player_id]
	if not bool(state["alive"]):
		return

	var progress: float = clampf(_elapsed_time / maxf(difficulty_ramp_duration, 0.1), 0.0, 1.0)
	var current_scroll_speed: float = base_scroll_speed * lerpf(1.0, end_scroll_speed_multiplier, progress)

	if is_hit:
		var boost_gain: float = current_scroll_speed * lerpf(boost_accel_ratio_start, boost_accel_ratio_end, progress)
		state["boost_accel"] = float(state["boost_accel"]) + boost_gain
	else:
		var speed_penalty: float = current_scroll_speed * lerpf(miss_penalty_ratio_start, miss_penalty_ratio_end, progress)
		state["rel_vx"] = float(state["rel_vx"]) - speed_penalty
		state["boost_accel"] = float(state["boost_accel"]) * 0.5


func _on_qte_sequence_completed(player_id: int, _hits: int, _misses: int) -> void:
	if player_id < 0 or player_id >= _player_states.size():
		return

	var state: Dictionary = _player_states[player_id]
	var progress: float = clampf(_elapsed_time / maxf(difficulty_ramp_duration, 0.1), 0.0, 1.0)
	state["waiting_for_qte"] = false
	state["qte_buffer"] = lerpf(qte_buffer_start, qte_buffer_end, progress)


func _eliminate_player(state: Dictionary) -> void:
	state["alive"] = false
	state["multiplier"] = 1.0
	state["rel_vx"] = 0.0
	state["boost_accel"] = 0.0

	var prompt: QTEPrompt = state["prompt"]
	prompt.cancel_sequence()

	var p_node: Node2D = state["node"]
	if creature != null:
		var lunge_target := Vector2(p_node.global_position.x, creature.global_position.y)
		var tween := create_tween()
		tween.tween_property(creature, "global_position", lunge_target, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(creature, "global_position", _creature_home_pos, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	p_node.visible = false
	print("Player ", int(state["player_id"]) + 1, " was eaten!")


func _end_minigame() -> void:
	if not _is_running:
		return
	_is_running = false

	for state: Dictionary in _player_states:
		var prompt: QTEPrompt = state["prompt"]
		prompt.cancel_sequence()

	var ranked: Array[Dictionary] = _player_states.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_alive: bool = a["alive"]
		var b_alive: bool = b["alive"]
		if a_alive != b_alive:
			return a_alive
		var a_score: float = a["score"]
		var b_score: float = b["score"]
		if not is_equal_approx(a_score, b_score):
			return a_score > b_score
		return float(a["survival_time"]) > float(b["survival_time"])
	)

	var results: Array[Dictionary] = []
	for rank_idx: int in range(ranked.size()):
		var s: Dictionary = ranked[rank_idx]
		results.append({
			"rank": rank_idx + 1,
			"player_id": int(s["player_id"]),
			"alive": bool(s["alive"]),
			"score": roundi(float(s["score"])),
			"multiplier": snappedf(float(s["multiplier"]), 0.01)
		})

	print("TardiChase Finished! Results: ", results)
	minigame_finished.emit(results)
