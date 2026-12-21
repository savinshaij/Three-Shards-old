class_name Player
extends CharacterBody2D
## Player controller: run, variable-height jump, dash, forward slash attack, and damage.
##
## ANIMATIONS: wired to $AnimatedSprite2D using res://assets/art/char/SHADOW Series black.png.
## Swap or tweak frames inside scenes/player.tscn (SpriteFrames):
## - idle: row 0 | run: row 1 | jump: row 2 | fall: row 4 | dash: row 5 | attack: row 10
## Old placeholder Visual/Body is kept hidden inside scenes/player.tscn.

signal died

@export_group("Movement")
@export var move_speed: float = 270.0
@export var ground_acceleration: float = 2600.0
@export var ground_friction: float = 3000.0
@export var air_acceleration: float = 1900.0
@export var air_friction: float = 600.0

@export_group("Jump")
@export var jump_velocity: float = -450.0
@export var gravity: float = 1500.0
@export var fall_gravity_multiplier: float = 1.25
@export var max_fall_speed: float = 950.0
#@export_range(0.0, 1.0) var jump_cut_multiplier: float = 1
@export var coyote_time: float = 0.1
@export var jump_buffer_time: float = 0.12

@export_group("Dash")
@export var dash_speed: float = 640.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.4

@export_group("Attack")
@export var attack_damage: int = 1
@export var attack_duration: float = 0.24
@export var attack_active_start: float = 0.03
@export var attack_active_end: float = 0.16
@export var attack_cooldown: float = 0.28
@export var attack_recoil_speed: float = 90.0

@export_group("Damage")
@export var invincibility_duration: float = 1.0
@export var hurt_lockout: float = 0.16
@export var knockback_force: Vector2 = Vector2(300.0, -280.0)

@onready var health: Health = $Health
@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _attack_hitbox: Area2D = $AttackHitbox
@onready var _player_light: PointLight2D = $PlayerLight
@onready var _visual: Node2D = $Visual

var facing: int = 1

var _controls_enabled: bool = true
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction: float = 1.0
var _air_dash_available: bool = true
var _attack_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _attack_hitbox_offset_x: float = 30.0
var _attack_hit_ids: Dictionary = {}
var _invincibility_timer: float = 0.0
var _hurt_timer: float = 0.0


func _ready() -> void:
	health.died.connect(_on_health_died)
	if _attack_hitbox != null:
		_attack_hitbox_offset_x = absf(_attack_hitbox.position.x)
		_attack_hitbox.monitoring = true
	if _sprite != null:
		_sprite.play("idle")


func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	var input_axis := 0.0
	if _controls_enabled and _hurt_timer <= 0.0 and _dash_timer <= 0.0:
		input_axis = Input.get_axis("move_left", "move_right")
		if absf(input_axis) > 0.01 and _attack_timer <= 0.0:
			facing = 1 if input_axis > 0.0 else -1

	if _controls_enabled:
		if Input.is_action_just_pressed("jump"):
			_jump_buffer_timer = jump_buffer_time
		if Input.is_action_just_pressed("dash"):
			_try_start_dash(input_axis)
		if Input.is_action_just_pressed("attack"):
			_try_start_attack()
		# Releasing jump early cuts the upward speed, so a tap gives a short hop.
		#if Input.is_action_just_released("jump") and velocity.y < 0.0 and _dash_timer <= 0.0:
		#	velocity.y *= jump_cut_multiplier

	if _dash_timer > 0.0:
		# Dash: fixed horizontal speed and no gravity for a short time.
		velocity = Vector2(_dash_direction * dash_speed, 0.0)
		_dash_timer -= delta
		if _dash_timer <= 0.0:
			velocity.x = clampf(velocity.x, -move_speed, move_speed)
	else:
		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and _hurt_timer <= 0.0:
			velocity.y = jump_velocity
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0

		if not is_on_floor():
			var current_gravity := gravity * (fall_gravity_multiplier if velocity.y > 0.0 else 1.0)
			velocity.y = minf(velocity.y + current_gravity * delta, max_fall_speed)
		elif velocity.y > 0.0:
			velocity.y = 0.0

		var acceleration := ground_acceleration if is_on_floor() else air_acceleration
		var friction := ground_friction if is_on_floor() else air_friction
		if absf(input_axis) > 0.01:
			velocity.x = move_toward(velocity.x, input_axis * move_speed, acceleration * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	move_and_slide()

	if is_on_floor():
		_coyote_timer = coyote_time
		_air_dash_available = true

	_update_facing_nodes()
	_process_attack_hits()
	_update_animation()
	_update_invincibility_visual()


func _tick_timers(delta: float) -> void:
	_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_attack_cooldown_timer = maxf(_attack_cooldown_timer - delta, 0.0)
	_hurt_timer = maxf(_hurt_timer - delta, 0.0)
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	_invincibility_timer = maxf(_invincibility_timer - delta, 0.0)


func _try_start_dash(input_axis: float) -> void:
	if _hurt_timer > 0.0 or _dash_timer > 0.0 or _dash_cooldown_timer > 0.0:
		return
	# One air dash per jump. Landing (or starting the dash on the floor) refills it.
	if not is_on_floor() and not _air_dash_available:
		return
	_dash_direction = signf(input_axis) if absf(input_axis) > 0.1 else float(facing)
	facing = 1 if _dash_direction >= 0.0 else -1
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown
	_attack_timer = 0.0
	_air_dash_available = is_on_floor()
	if _sprite != null and _sprite.sprite_frames.has_animation("dash"):
		_sprite.stop()
		_sprite.play("dash")


func _try_start_attack() -> void:
	if _hurt_timer > 0.0 or _dash_timer > 0.0 or _attack_cooldown_timer > 0.0:
		return
	_attack_timer = attack_duration
	_attack_cooldown_timer = attack_cooldown
	_attack_hit_ids.clear()
	_update_facing_nodes()
	# Attack animation uses row 10 of SHADOW Series black.png (5 frames with slash arc).
	if _sprite != null and _sprite.sprite_frames.has_animation("attack"):
		_sprite.stop()
		_sprite.play("attack")


func _process_attack_hits() -> void:
	if _attack_timer <= 0.0 or _attack_hitbox == null:
		return
	var elapsed := attack_duration - _attack_timer
	if elapsed < attack_active_start or elapsed > attack_active_end:
		return
	var hit_any := false
	for body in _attack_hitbox.get_overlapping_bodies():
		if body == self or not body.has_method("take_damage"):
			continue
		var id := body.get_instance_id()
		if _attack_hit_ids.has(id):
			continue
		_attack_hit_ids[id] = true
		body.take_damage(attack_damage, global_position)
		hit_any = true
	if hit_any:
		# Subtle Hollow Knight-style pushback when connecting a slash.
		velocity.x = -float(facing) * attack_recoil_speed


func _update_facing_nodes() -> void:
	if _sprite != null:
		_sprite.flip_h = facing < 0
	if _attack_hitbox != null:
		_attack_hitbox.position.x = _attack_hitbox_offset_x * float(facing)


func _update_animation() -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var anim_name := "idle"
	if _attack_timer > 0.0 and _sprite.sprite_frames.has_animation("attack"):
		anim_name = "attack"
	elif _dash_timer > 0.0 and _sprite.sprite_frames.has_animation("dash"):
		anim_name = "dash"
	elif not is_on_floor():
		if velocity.y < 0.0 and _sprite.sprite_frames.has_animation("jump"):
			anim_name = "jump"
		elif _sprite.sprite_frames.has_animation("fall"):
			anim_name = "fall"
	elif absf(velocity.x) > 10.0 and _sprite.sprite_frames.has_animation("run"):
		anim_name = "run"

	if _sprite.animation != anim_name:
		_sprite.play(anim_name)


func _update_invincibility_visual() -> void:
	# PLACEHOLDER ART: blinking is done with alpha. Swap in an animation or shader later.
	var alpha := 1.0
	if _invincibility_timer > 0.0:
		alpha = 0.35 if int(_invincibility_timer * 18.0) % 2 == 0 else 1.0
	if _sprite != null:
		_sprite.modulate.a = alpha
	if _visual != null:
		_visual.modulate.a = alpha


## Turns the soft radial light around the player on/off (on in Limbo cave, off in old template).
func set_limbo_light_enabled(enabled: bool) -> void:
	if _player_light != null:
		_player_light.visible = enabled


## Called by enemies, traps, or any other hazard.
func take_damage(amount: int, source_position: Vector2) -> void:
	if not _controls_enabled or _invincibility_timer > 0.0 or not health.is_alive():
		return
	var knock_direction := signf(global_position.x - source_position.x)
	if is_zero_approx(knock_direction):
		knock_direction = -float(facing)
	velocity = Vector2(knock_direction * knockback_force.x, knockback_force.y)
	_dash_timer = 0.0
	_attack_timer = 0.0
	_hurt_timer = hurt_lockout
	_invincibility_timer = invincibility_duration
	health.take_damage(amount)


func _on_health_died() -> void:
	_controls_enabled = false
	_dash_timer = 0.0
	_attack_timer = 0.0
	died.emit()


## Moves the player to a new room or respawn point and clears all movement state.
func reset_for_room(spawn_position: Vector2, restore_health: bool) -> void:
	global_position = spawn_position
	velocity = Vector2.ZERO
	facing = 1
	_controls_enabled = true
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown_timer = 0.0
	_attack_timer = 0.0
	_attack_cooldown_timer = 0.0
	_attack_hit_ids.clear()
	_air_dash_available = true
	_invincibility_timer = 0.0
	_hurt_timer = 0.0
	_update_facing_nodes()
	_update_animation()
	if _sprite != null:
		_sprite.modulate.a = 1.0
	_visual.modulate.a = 1.0
	if restore_health:
		health.restore_full()


## Freezes the player during fades, room changes, and the end screen.
func lock_for_transition() -> void:
	_controls_enabled = false
	velocity = Vector2.ZERO
	_dash_timer = 0.0
	_attack_timer = 0.0
	_hurt_timer = 0.0
	_invincibility_timer = 0.0
	_jump_buffer_timer = 0.0
	if _sprite != null:
		_sprite.modulate.a = 1.0
		_sprite.play("idle")
	_visual.modulate.a = 1.0


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
