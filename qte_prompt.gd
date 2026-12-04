class_name QTEPrompt
extends Node2D

signal button_resolved(player_id: int, is_hit: bool)
signal sequence_completed(player_id: int, hits: int, misses: int)

@export var button_node_scene: PackedScene = preload("res://QTEButtonNode.tscn")
@export var button_spacing: float = 76.0

## Add D-pad, analog stick, bumper, and trigger action names here as you bind them
@export var qte_actions: Array[String] = [
	"up", "down", "left", "right", "jump", "action1", "action2"
]

## Optional: Map action_name (String) -> icon Texture2D in the Inspector
@export var action_icons: Dictionary = {}

@onready var button_slots: Node2D = $ButtonSlots

var player_id: int = 0
var device_id: int = -1
var filter_by_device: bool = true
var active_actions: Array[String] = []

var _button_queue: Array[QTEButtonNode] = []
var _current_index: int = 0
var _hits: int = 0
var _misses: int = 0
var _is_active: bool = false
var _elapsed: float = 0.0
var _shrink_duration: float = 1.0


func start_sequence(
	p_player_id: int,
	p_device_id: int,
	combo_length: int,
	shrink_duration: float,
	p_filter_by_device: bool = true,
	other_active_sequences: Array = []
) -> Array[String]:
	cancel_sequence()

	player_id = p_player_id
	device_id = p_device_id
	filter_by_device = p_filter_by_device
	_shrink_duration = maxf(shrink_duration, 0.1)
	_elapsed = 0.0
	_current_index = 0
	_hits = 0
	_misses = 0

	var valid_actions: Array[String] = _get_valid_actions()
	if valid_actions.is_empty():
		push_warning("QTEPrompt: No valid actions found in InputMap.")
		return []

	active_actions = _roll_unique_sequence(valid_actions, combo_length, other_active_sequences)
	_is_active = true

	var total_width: float = (combo_length - 1) * button_spacing
	var start_x: float = -total_width * 0.5

	for i: int in range(combo_length):
		var chosen_action: String = active_actions[i]
		var icon_tex: Texture2D = action_icons.get(chosen_action, null) as Texture2D

		var btn: QTEButtonNode = button_node_scene.instantiate() as QTEButtonNode
		button_slots.add_child(btn)
		btn.position = Vector2(start_x + i * button_spacing, 0.0)
		btn.setup(chosen_action, icon_tex)
		_button_queue.append(btn)

	return active_actions


func cancel_sequence() -> void:
	_is_active = false
	active_actions.clear()
	for btn: QTEButtonNode in _button_queue:
		if is_instance_valid(btn):
			btn.queue_free()
	_button_queue.clear()


func _process(delta: float) -> void:
	if not _is_active:
		return

	_elapsed += delta
	var progress: float = _elapsed / _shrink_duration

	for i: int in range(_current_index, _button_queue.size()):
		if is_instance_valid(_button_queue[i]):
			_button_queue[i].set_ring_progress(progress)

	# Too late: shrinking circle closed before remaining buttons were pressed
	if progress >= 1.0:
		while _current_index < _button_queue.size():
			if is_instance_valid(_button_queue[_current_index]):
				_button_queue[_current_index].mark_miss()
			_advance_button(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_active or _current_index >= _button_queue.size():
		return

	if not event.is_pressed() or event.is_echo():
		return

	if filter_by_device and device_id >= 0 and event.device != device_id:
		return

	var pressed_action: String = _get_matching_qte_action(event)
	if pressed_action.is_empty():
		return

	var target_btn: QTEButtonNode = _button_queue[_current_index]
	if not is_instance_valid(target_btn):
		return

	# Must match the leftmost unresolved button; no penalty for pressing early
	if pressed_action == target_btn.expected_action:
		target_btn.mark_hit()
		_advance_button(true)
	else:
		target_btn.mark_miss()
		_advance_button(false)


func _advance_button(is_hit: bool) -> void:
	if is_hit:
		_hits += 1
	else:
		_misses += 1

	button_resolved.emit(player_id, is_hit)
	_current_index += 1

	if _current_index >= _button_queue.size():
		var final_hits: int = _hits
		var final_misses: int = _misses
		cancel_sequence()
		sequence_completed.emit(player_id, final_hits, final_misses)


func _roll_unique_sequence(
	valid_actions: Array[String],
	combo_length: int,
	other_sequences: Array
) -> Array[String]:
	var candidate: Array[String] = []
	for _attempt: int in range(10):
		candidate.clear()
		for _i: int in range(combo_length):
			candidate.append(valid_actions[randi() % valid_actions.size()])
		if not (candidate in other_sequences):
			return candidate
	return candidate


func _get_matching_qte_action(event: InputEvent) -> String:
	for action_name: String in qte_actions:
		if InputMap.has_action(action_name) and event.is_action_pressed(action_name):
			return action_name
	return ""


func _get_valid_actions() -> Array[String]:
	var valid: Array[String] = []
	for action_name: String in qte_actions:
		if InputMap.has_action(action_name):
			valid.append(action_name)
	return valid
