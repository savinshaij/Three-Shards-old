class_name PauseMenu
extends CanvasLayer
## Pause overlay. The Game node pauses the scene tree while this menu is open.

signal resume_requested
signal restart_requested
signal title_requested

@onready var _resume_button: Button = $Root/Center/VBox/ResumeButton
@onready var _restart_button: Button = $Root/Center/VBox/RestartButton
@onready var _title_button: Button = $Root/Center/VBox/TitleButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_title_button.pressed.connect(func() -> void: title_requested.emit())
	visible = false


func open() -> void:
	visible = true
	_resume_button.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()
