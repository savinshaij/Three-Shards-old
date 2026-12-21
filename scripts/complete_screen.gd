class_name CompleteScreen
extends CanvasLayer
## End-of-template overlay, shown when the player enters the finish door in room 2.

signal play_again_requested
signal title_requested

@onready var _play_again_button: Button = $Root/Center/VBox/PlayAgainButton
@onready var _title_button: Button = $Root/Center/VBox/TitleButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_play_again_button.pressed.connect(func() -> void: play_again_requested.emit())
	_title_button.pressed.connect(func() -> void: title_requested.emit())
	visible = false


func open() -> void:
	visible = true
	_play_again_button.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()
