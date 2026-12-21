class_name HealthHud
extends Control
## Draws the health bar as orange rectangles (placeholder for masks/hearts).
## PLACEHOLDER ART: replace _draw() with TextureRect or Sprite2D icons when you have art.

const PIP_SIZE := Vector2(28.0, 36.0)
const PIP_GAP := 8.0
const FILLED_COLOR := Color(0.95, 0.55, 0.16, 1.0)
const EMPTY_COLOR := Color(0.21, 0.23, 0.28, 1.0)
const OUTLINE_COLOR := Color(0.52, 0.56, 0.65, 1.0)
const FLASH_TIME := 0.2

var _health: Health
var _flash_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func bind_health(new_health: Health) -> void:
	if new_health == null:
		return
	if _health != null and is_instance_valid(_health):
		if _health.health_changed.is_connected(_on_health_changed):
			_health.health_changed.disconnect(_on_health_changed)
		if _health.damaged.is_connected(_on_damaged):
			_health.damaged.disconnect(_on_damaged)
	_health = new_health
	_health.health_changed.connect(_on_health_changed)
	_health.damaged.connect(_on_damaged)
	_on_health_changed(_health.current, _health.max_health)


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	queue_redraw()


func _on_health_changed(_current: int, _maximum: int) -> void:
	queue_redraw()


func _on_damaged(_amount: int) -> void:
	_flash_left = FLASH_TIME
	queue_redraw()


func _draw() -> void:
	if _health == null:
		return
	for i in range(_health.max_health):
		var rect := Rect2(
			float(i) * (PIP_SIZE.x + PIP_GAP),
			0.0,
			PIP_SIZE.x,
			PIP_SIZE.y
		)
		var filled := i < _health.current
		var color := FILLED_COLOR if filled else EMPTY_COLOR
		if filled and _flash_left > 0.0:
			color = color.lerp(Color.WHITE, 0.6)
		draw_rect(rect, color)
		draw_rect(rect, OUTLINE_COLOR, false, 2.0)
