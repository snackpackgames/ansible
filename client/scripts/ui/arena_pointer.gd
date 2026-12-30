class_name ArenaPointer
extends RefCounted
## Tells taps from drags on the 3D arena. Touch arrives here as the mouse events Godot makes from it.

signal tapped(position: Vector2)
signal dragged(delta: Vector2)
signal back_tapped()

const DRAG_THRESHOLD_PX := 14.0

var _button: int = MOUSE_BUTTON_NONE
var _start: Vector2
var _last: Vector2
var _dragging: bool = false


func handle(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.pressed:
			_button = event.button_index
			_start = event.position
			_last = event.position
			_dragging = false
		elif event.button_index == _button:
			_button = MOUSE_BUTTON_NONE
			if _dragging:
				return
			if event.button_index == MOUSE_BUTTON_LEFT:
				tapped.emit(event.position)
			else:
				back_tapped.emit()
	elif event is InputEventMouseMotion and _button != MOUSE_BUTTON_NONE:
		_dragging = _dragging or event.position.distance_to(_start) > DRAG_THRESHOLD_PX
		if _dragging:
			dragged.emit(event.position - _last)
			_last = event.position


## Forget a press, for when the arena stops taking input half-way through it.
func cancel() -> void:
	_button = MOUSE_BUTTON_NONE
