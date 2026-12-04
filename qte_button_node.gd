class_name QTEButtonNode
extends Node2D

@export var start_ring_scale: float = 2.6
@export var end_ring_scale: float = 0.2
@export var target_ring_scale: float = 0.3
@export var base_ring_radius: float = 26.0

@onready var target_ring: Sprite2D = $TargetRing
@onready var button_icon: Sprite2D = $ButtonIcon
@onready var shrinking_ring: Sprite2D = $ShrinkingRing

var expected_action: String = ""
var is_resolved: bool = false

var _current_ring_scale: float = 2.6
var _fallback_label: Label = null


func setup(action_name: String, icon_texture: Texture2D) -> void:
	expected_action = action_name
	is_resolved = false
	_current_ring_scale = start_ring_scale

	target_ring.visible = true
	target_ring.scale = Vector2.ONE * target_ring_scale

	shrinking_ring.visible = true
	shrinking_ring.scale = Vector2.ONE * start_ring_scale
	shrinking_ring.modulate = Color.WHITE

	button_icon.modulate = Color.WHITE
	if icon_texture != null:
		button_icon.texture = icon_texture
	else:
		_create_fallback_label(action_name)

	queue_redraw()


func set_ring_progress(progress: float) -> void:
	if is_resolved:
		return
	_current_ring_scale = lerpf(start_ring_scale, end_ring_scale, clampf(progress, 0.0, 1.0))
	shrinking_ring.scale = Vector2.ONE * _current_ring_scale
	queue_redraw()


func mark_hit() -> void:
	is_resolved = true
	shrinking_ring.visible = false
	target_ring.visible = false
	button_icon.modulate = Color(0.3, 1.0, 0.4, 1.0)
	queue_redraw()


func mark_miss() -> void:
	is_resolved = true
	shrinking_ring.visible = false
	target_ring.visible = false
	button_icon.modulate = Color(1.0, 0.25, 0.25, 1.0)
	queue_redraw()


func _draw() -> void:
	# Fallback badge when ButtonIcon has no texture
	if button_icon.texture == null:
		var badge_color := Color(0.1, 0.1, 0.14, 0.85)
		if is_resolved:
			badge_color = Color(0.15, 0.45, 0.2, 0.9) if button_icon.modulate.g > 0.8 else Color(0.5, 0.15, 0.15, 0.9)
		draw_circle(Vector2.ZERO, 24.0, badge_color)

	# Fallback rings when TargetRing / ShrinkingRing have no textures
	if not is_resolved:
		if target_ring.texture == null:
			draw_arc(Vector2.ZERO, base_ring_radius * target_ring_scale, 0.0, TAU, 32, Color(1.0, 0.9, 0.4, 0.85), 2.0, true)
		if shrinking_ring.texture == null:
			draw_arc(Vector2.ZERO, base_ring_radius * _current_ring_scale, 0.0, TAU, 48, Color(0.4, 0.85, 1.0, 0.95), 3.0, true)


func _create_fallback_label(action_name: String) -> void:
	if _fallback_label != null:
		return
	_fallback_label = Label.new()
	_fallback_label.text = action_name.to_upper()
	_fallback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fallback_label.position = Vector2(-42, -14)
	_fallback_label.size = Vector2(84, 28)
	add_child(_fallback_label)
