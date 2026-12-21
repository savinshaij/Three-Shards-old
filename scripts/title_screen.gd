class_name TitleScreen
extends CanvasLayer
## Start screen. Emits start_requested when the player presses START or confirms the button.

signal start_requested

@onready var _start_button: Button = $Root/Center/VBox/StartButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_button.pressed.connect(_on_start_pressed)
	visible = false


func open() -> void:
	visible = true
	_start_button.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()


func _on_start_pressed() -> void:
	start_requested.emit()
