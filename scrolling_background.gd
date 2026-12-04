class_name ScrollingBackground
extends Node2D

@export var fallback_bg_color: Color = Color(0.14, 0.16, 0.20, 1.0)
@export var fallback_stripe_color: Color = Color(0.24, 0.28, 0.34, 1.0)
@export var fallback_stripe_spacing: float = 160.0

var scroll_speed: float = 400.0
var _fallback_offset: float = 0.0


func _process(delta: float) -> void:
	if "scroll_offset" in self:
		var offset: Vector2 = get("scroll_offset")
		offset.x -= scroll_speed * delta
		if "repeat_size" in self:
			var rep: Vector2 = get("repeat_size")
			if rep.x > 0.0:
				offset.x = fposmod(offset.x, rep.x)
		set("scroll_offset", offset)
	elif "region_rect" in self and bool(get("region_enabled")):
		var rect: Rect2 = get("region_rect")
		rect.position.x += scroll_speed * delta
		set("region_rect", rect)
	else:
		_fallback_offset = fposmod(_fallback_offset - scroll_speed * delta, fallback_stripe_spacing)
		queue_redraw()


func _draw() -> void:
	if get_child_count() > 0:
		return
	if "texture" in self and get("texture") != null:
		return

	var view_size: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, view_size), fallback_bg_color, true)

	var x: float = _fallback_offset
	while x < view_size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, view_size.y), fallback_stripe_color, 2.0)
		x += fallback_stripe_spacing
