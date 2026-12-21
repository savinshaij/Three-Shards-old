class_name Game
extends Node
## Main game flow: title/start, room loading, checkpoints, death/respawn, pause, restart, finish.
## This node always processes, so it can handle input and fades while the tree is paused.

enum State { TITLE, PLAYING, PAUSED, TRANSITION, COMPLETE }

const LEGACY_ROOMS := [
	"res://scenes/rooms/room_01.tscn",
	"res://scenes/rooms/room_02.tscn",
]

## Old rooms kept intact so you can switch back anytime in the Inspector on Main:
## - "res://scenes/rooms/room_cavern.tscn" (previous per-block CaveBlock room)
## - "res://scenes/rooms/room_01.tscn" (original template room; set use_limbo_visuals = false)
@export_file("*.tscn") var initial_room: String = "res://scenes/rooms/room_labyrinth.tscn"
@export var use_limbo_visuals: bool = true

@onready var _world: Node2D = $World
@onready var _player: Player = $Player
@onready var _camera: GameCamera = $Camera
@onready var _limbo_filter: CanvasLayer = get_node_or_null("LimboFilter") as CanvasLayer
@onready var _hud: Hud = $Hud
@onready var _title_screen: TitleScreen = $TitleScreen
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _complete_screen: CompleteScreen = $CompleteScreen
@onready var _fade_rect: ColorRect = $FadeLayer/FadeRect

var _state: int = State.TITLE
var _room: Room = null
var _current_room_path: String = ""
var _respawn_room: String = ""
var _respawn_spawn: String = "start"
var _active_checkpoint_id: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_respawn_room = initial_room

	_player.died.connect(_on_player_died)
	_title_screen.start_requested.connect(_on_start_requested)
	_pause_menu.resume_requested.connect(_on_resume_requested)
	_pause_menu.restart_requested.connect(_on_restart_requested)
	_pause_menu.title_requested.connect(_on_title_requested)
	_complete_screen.play_again_requested.connect(_on_restart_requested)
	_complete_screen.title_requested.connect(_on_title_requested)

	_hud.bind_player(_player)
	_camera.set_target(_player)

	# Load the initial room behind the title screen so the title opens over the real level.
	_load_room(initial_room)
	_player.reset_for_room(_resolve_spawn("start"), true)
	_player.lock_for_transition()
	_fade_rect.modulate.a = 0.0
	_camera.snap_to_target()
	_enter_title_mode()


# ---------------------------------------------------------------------------
# State changes
# ---------------------------------------------------------------------------

func _enter_title_mode() -> void:
	_state = State.TITLE
	get_tree().paused = true
	_pause_menu.close()
	_complete_screen.close()
	_title_screen.open()


func _on_start_requested() -> void:
	if _state != State.TITLE:
		return
	_title_screen.close()
	get_tree().paused = false
	_player.set_controls_enabled(true)
	_state = State.PLAYING


func _pause_game() -> void:
	if _state != State.PLAYING:
		return
	_state = State.PAUSED
	get_tree().paused = true
	_pause_menu.open()


func _on_resume_requested() -> void:
	_resume_game()


func _resume_game() -> void:
	if _state != State.PAUSED:
		return
	_pause_menu.close()
	get_tree().paused = false
	_state = State.PLAYING


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _state == State.PLAYING:
			_pause_game()
			get_viewport().set_input_as_handled()
		elif _state == State.PAUSED:
			_resume_game()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		if _state == State.PLAYING or _state == State.PAUSED or _state == State.COMPLETE:
			_restart_run()
			get_viewport().set_input_as_handled()


func _on_restart_requested() -> void:
	_restart_run()


func _restart_run() -> void:
	# Restart means a fresh run: room 1, full health, no saved checkpoint.
	if _state == State.TRANSITION or _state == State.TITLE:
		return
	get_tree().paused = false
	_pause_menu.close()
	_complete_screen.close()
	_title_screen.close()
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.22)
	_respawn_room = initial_room
	_respawn_spawn = "start"
	_active_checkpoint_id = ""
	_load_room(initial_room)
	_player.reset_for_room(_resolve_spawn("start"), true)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.25)
	_player.set_controls_enabled(true)
	_state = State.PLAYING


func _on_title_requested() -> void:
	if _state == State.TRANSITION or _state == State.TITLE:
		return
	get_tree().paused = false
	_pause_menu.close()
	_complete_screen.close()
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.2)
	_respawn_room = initial_room
	_respawn_spawn = "start"
	_active_checkpoint_id = ""
	_load_room(initial_room)
	_player.reset_for_room(_resolve_spawn("start"), true)
	_player.lock_for_transition()
	_camera.snap_to_target()
	_fade_rect.modulate.a = 0.0
	_enter_title_mode()


# ---------------------------------------------------------------------------
# Room loading and transitions
# ---------------------------------------------------------------------------

func _load_room(room_path: String) -> void:
	if _room != null and is_instance_valid(_room):
		# Remove the old room right away so its doors and traps stop working during the fade.
		_world.remove_child(_room)
		_room.queue_free()

	var packed := load(room_path) as PackedScene
	if packed == null:
		push_error("Game: could not load room '%s'." % room_path)
		return
	_room = packed.instantiate() as Room
	_world.add_child(_room)
	_current_room_path = room_path
	_room.exit_requested.connect(_on_room_exit_requested)
	_room.checkpoint_activated.connect(_on_checkpoint_activated)
	_room.sync_checkpoints(_active_checkpoint_id)
	_hud.set_room_info(_room.room_title, _room.hint)
	_camera.set_bounds(_room.get_level_bounds())
	_apply_visual_mode(room_path)


func _apply_visual_mode(room_path: String) -> void:
	var limbo_active := use_limbo_visuals and not LEGACY_ROOMS.has(room_path)
	if _limbo_filter != null:
		_limbo_filter.visible = limbo_active
	_player.set_limbo_light_enabled(limbo_active)


func _resolve_spawn(spawn_id: String) -> Vector2:
	# A checkpoint id wins over a plain spawn marker.
	var checkpoint := _room.get_checkpoint(spawn_id)
	if checkpoint != null:
		return checkpoint.get_respawn_position()
	return _room.get_spawn_position(spawn_id)


func _on_room_exit_requested(target_room: String, target_spawn: String, is_finish: bool) -> void:
	if _state != State.PLAYING:
		return
	if is_finish or target_room.is_empty():
		_complete_level()
	else:
		_transition_to_room(target_room, target_spawn)


func _transition_to_room(target_room: String, target_spawn: String) -> void:
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.2)
	_load_room(target_room)
	_player.reset_for_room(_resolve_spawn(target_spawn), false)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.25)
	_player.set_controls_enabled(true)
	_state = State.PLAYING


func _complete_level() -> void:
	_state = State.COMPLETE
	_player.lock_for_transition()
	get_tree().paused = true
	_complete_screen.open()


# ---------------------------------------------------------------------------
# Checkpoints, death, and respawn
# ---------------------------------------------------------------------------

func _on_checkpoint_activated(checkpoint_id: String, _respawn_position: Vector2) -> void:
	if _room == null:
		return
	_active_checkpoint_id = checkpoint_id
	_respawn_room = _current_room_path
	_respawn_spawn = checkpoint_id
	_room.sync_checkpoints(checkpoint_id)
	_player.health.restore_full()
	_hud.show_toast("Checkpoint saved - Health restored")


func _on_player_died() -> void:
	if _state != State.PLAYING:
		return
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.3)
	# Always reload the room so enemies, traps, and doors start fresh.
	_load_room(_respawn_room)
	_player.reset_for_room(_resolve_spawn(_respawn_spawn), true)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.3)
	_player.set_controls_enabled(true)
	_state = State.PLAYING
	var message := "Respawned at checkpoint"
	if _room.get_checkpoint(_respawn_spawn) == null:
		message = "Respawned at room start"
	_hud.show_toast(message)


func _fade_to(alpha: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_rect, "modulate:a", alpha, duration)
	await tween.finished
