extends Control
## SettingsModal: Keyboard, gamepad, and touch-navigable settings modal exposing accessibility toggles, UI accent presets, text scaling, and pseudolocalization.

signal closed

@onready var reduced_motion_check: CheckBox = $VBoxContainer/ReducedMotionCheck
@onready var camera_shake_check: CheckBox = $VBoxContainer/CameraShakeCheck
@onready var opaque_panels_check: CheckBox = $VBoxContainer/OpaquePanelsCheck
@onready var pseudo_loc_check: CheckBox = $VBoxContainer/PseudoLocCheck
@onready var accent_option: OptionButton = $VBoxContainer/AccentOptionButton
@onready var text_scale_option: OptionButton = $VBoxContainer/TextScaleOptionButton
@onready var close_button: Button = $VBoxContainer/CloseButton

func _ready() -> void:
	setup_ui()
	connect_signals()

func setup_ui() -> void:
	# Populate accent options
	if accent_option:
		accent_option.clear()
		for preset in AccessibilitySettings.ACCENT_PRESETS:
			accent_option.add_item(preset["name"])
		accent_option.selected = AccessibilitySettings.accent_preset
	
	# Populate text scale options
	if text_scale_option:
		text_scale_option.clear()
		text_scale_option.add_item("100% (Standard)", 0)
		text_scale_option.add_item("115% (Medium)", 1)
		text_scale_option.add_item("130% (Large)", 2)
		match AccessibilitySettings.text_scale:
			1.15: text_scale_option.selected = 1
			1.30: text_scale_option.selected = 2
			_: text_scale_option.selected = 0

	if reduced_motion_check:
		reduced_motion_check.button_pressed = AccessibilitySettings.reduced_motion
	if camera_shake_check:
		camera_shake_check.button_pressed = AccessibilitySettings.camera_shake
	if opaque_panels_check:
		opaque_panels_check.button_pressed = AccessibilitySettings.opaque_high_contrast_panels
	if pseudo_loc_check:
		pseudo_loc_check.button_pressed = AccessibilitySettings.pseudo_loc

func connect_signals() -> void:
	if reduced_motion_check:
		reduced_motion_check.toggled.connect(func(val): AccessibilitySettings.reduced_motion = val)
	if camera_shake_check:
		camera_shake_check.toggled.connect(func(val): AccessibilitySettings.camera_shake = val)
	if opaque_panels_check:
		opaque_panels_check.toggled.connect(func(val): AccessibilitySettings.opaque_high_contrast_panels = val)
	if pseudo_loc_check:
		pseudo_loc_check.toggled.connect(func(val): AccessibilitySettings.pseudo_loc = val)
	if accent_option:
		accent_option.item_selected.connect(func(idx): AccessibilitySettings.accent_preset = idx)
	if text_scale_option:
		text_scale_option.item_selected.connect(func(idx):
			match idx:
				1: AccessibilitySettings.text_scale = 1.15
				2: AccessibilitySettings.text_scale = 1.30
				_: AccessibilitySettings.text_scale = 1.0
		)
	if close_button:
		close_button.pressed.connect(func():
			emit_signal("closed")
			queue_free()
		)
