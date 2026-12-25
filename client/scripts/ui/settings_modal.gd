extends Control
## SettingsModal: Keyboard, gamepad, and touch-navigable settings modal exposing
## accessibility toggles, 4 semantic UI accent presets, stepped text scaling,
## pseudolocalization, audio/haptics extension slot, and live-preview updates.

signal closed

@onready var panel_container: PanelContainer = $CenterContainer/PanelContainer
@onready var title_label: Label = $CenterContainer/PanelContainer/VBoxContainer/TitleLabel
@onready var accessibility_header: Label = $CenterContainer/PanelContainer/VBoxContainer/AccessibilityHeader
@onready var reduced_motion_check: CheckBox = $CenterContainer/PanelContainer/VBoxContainer/ReducedMotionCheck
@onready var camera_shake_check: CheckBox = $CenterContainer/PanelContainer/VBoxContainer/CameraShakeCheck
@onready var opaque_panels_check: CheckBox = $CenterContainer/PanelContainer/VBoxContainer/OpaquePanelsCheck
@onready var pseudo_loc_check: CheckBox = $CenterContainer/PanelContainer/VBoxContainer/PseudoLocCheck
@onready var accent_label: Label = $CenterContainer/PanelContainer/VBoxContainer/AccentLabel
@onready var accent_option: OptionButton = $CenterContainer/PanelContainer/VBoxContainer/AccentOptionButton
@onready var text_scale_label: Label = $CenterContainer/PanelContainer/VBoxContainer/TextScaleLabel
@onready var text_scale_option: OptionButton = $CenterContainer/PanelContainer/VBoxContainer/TextScaleOptionButton
@onready var audio_haptics_header: Label = $CenterContainer/PanelContainer/VBoxContainer/AudioHapticsHeader
@onready var audio_haptics_slot: VBoxContainer = $CenterContainer/PanelContainer/VBoxContainer/AudioHapticsSlot
@onready var audio_placeholder_label: Label = $CenterContainer/PanelContainer/VBoxContainer/AudioHapticsSlot/AudioPlaceholderLabel
@onready var preview_label: Label = $CenterContainer/PanelContainer/VBoxContainer/PreviewLabel
@onready var close_button: Button = $CenterContainer/PanelContainer/VBoxContainer/CloseButton


func _ready() -> void:
	theme = AccessibilitySettings.ui_theme
	_setup_audio_haptics_controls()
	_setup_focus_navigation()
	_populate_controls()
	_refresh_localized_texts()
	_connect_signals()
	if reduced_motion_check != null and is_inside_tree():
		reduced_motion_check.grab_focus()


func _setup_audio_haptics_controls() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio == null or audio_haptics_slot == null:
		return
	if audio_placeholder_label != null:
		audio_placeholder_label.visible = false

	for ch in [["Master Volume", "master", audio.master_volume], ["Music Volume", "music", audio.music_volume], ["SFX Volume", "sfx", audio.sfx_volume]]:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = str(ch[0])
		lbl.custom_minimum_size.x = 130.0
		var slider := HSlider.new()
		slider.name = "Slider_%s" % str(ch[1])
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = float(ch[2])
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var channel_key := str(ch[1])
		slider.value_changed.connect(func(v: float) -> void:
			audio.set_channel_volume(channel_key, v)
		)
		row.add_child(lbl)
		row.add_child(slider)
		audio_haptics_slot.add_child(row)

	var mute_cb := CheckBox.new()
	mute_cb.name = "MuteAllCheck"
	mute_cb.text = "Mute All"
	mute_cb.button_pressed = audio.mute_all
	mute_cb.toggled.connect(func(v: bool) -> void: audio.set_mute_all(v))
	audio_haptics_slot.add_child(mute_cb)

	var voices_cb := CheckBox.new()
	voices_cb.name = "BattleVoicesCheck"
	voices_cb.text = "Battle Voices"
	voices_cb.button_pressed = audio.battle_voices_enabled
	voices_cb.toggled.connect(func(v: bool) -> void: audio.set_battle_voices(v))
	audio_haptics_slot.add_child(voices_cb)

	if audio.is_haptics_supported():
		var haptics_cb := CheckBox.new()
		haptics_cb.name = "HapticsCheck"
		haptics_cb.text = "Haptics"
		haptics_cb.button_pressed = audio.haptics_enabled
		haptics_cb.toggled.connect(func(v: bool) -> void: audio.set_haptics(v))
		audio_haptics_slot.add_child(haptics_cb)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close_modal()
		get_viewport().set_input_as_handled()


func _setup_focus_navigation() -> void:
	var focusables: Array[Control] = [
		reduced_motion_check,
		camera_shake_check,
		opaque_panels_check,
		pseudo_loc_check,
		accent_option,
		text_scale_option,
		close_button,
	]
	for ctl in focusables:
		if ctl != null:
			ctl.focus_mode = Control.FOCUS_ALL
			ctl.custom_minimum_size.y = maxf(ctl.custom_minimum_size.y, 40.0)


func _populate_controls() -> void:
	if accent_option != null:
		accent_option.clear()
		for preset in AccessibilitySettings.ACCENT_PRESETS:
			accent_option.add_item(AccessibilitySettings.localize(preset["name_key"]))
		accent_option.selected = AccessibilitySettings.accent_preset

	if text_scale_option != null:
		text_scale_option.clear()
		text_scale_option.add_item(AccessibilitySettings.localize("UI_SETTINGS_TEXT_SCALE_100"), 0)
		text_scale_option.add_item(AccessibilitySettings.localize("UI_SETTINGS_TEXT_SCALE_115"), 1)
		text_scale_option.add_item(AccessibilitySettings.localize("UI_SETTINGS_TEXT_SCALE_130"), 2)
		if is_equal_approx(AccessibilitySettings.text_scale, 1.15):
			text_scale_option.selected = 1
		elif is_equal_approx(AccessibilitySettings.text_scale, 1.30):
			text_scale_option.selected = 2
		else:
			text_scale_option.selected = 0

	if reduced_motion_check != null:
		reduced_motion_check.set_pressed_no_signal(AccessibilitySettings.reduced_motion)
	if camera_shake_check != null:
		camera_shake_check.set_pressed_no_signal(AccessibilitySettings.camera_shake)
	if opaque_panels_check != null:
		opaque_panels_check.set_pressed_no_signal(AccessibilitySettings.opaque_high_contrast_panels)
	if pseudo_loc_check != null:
		pseudo_loc_check.set_pressed_no_signal(AccessibilitySettings.pseudo_loc)


func _refresh_localized_texts() -> void:
	if title_label != null:
		title_label.text = AccessibilitySettings.localize("UI_SETTINGS_TITLE")
	if accessibility_header != null:
		accessibility_header.text = AccessibilitySettings.localize("UI_SETTINGS_SECTION_ACCESSIBILITY")
	if reduced_motion_check != null:
		reduced_motion_check.text = AccessibilitySettings.localize("UI_SETTINGS_REDUCED_MOTION")
	if camera_shake_check != null:
		camera_shake_check.text = AccessibilitySettings.localize("UI_SETTINGS_CAMERA_SHAKE")
	if opaque_panels_check != null:
		opaque_panels_check.text = AccessibilitySettings.localize("UI_SETTINGS_OPAQUE_PANELS")
	if pseudo_loc_check != null:
		pseudo_loc_check.text = AccessibilitySettings.localize("UI_SETTINGS_PSEUDO_LOC")
	if accent_label != null:
		accent_label.text = AccessibilitySettings.localize("UI_SETTINGS_ACCENT_PRESET")
	if text_scale_label != null:
		text_scale_label.text = AccessibilitySettings.localize("UI_SETTINGS_TEXT_SCALE")
	if audio_haptics_header != null:
		audio_haptics_header.text = AccessibilitySettings.localize("UI_SETTINGS_SECTION_AUDIO_HAPTICS")
	if audio_placeholder_label != null:
		audio_placeholder_label.text = AccessibilitySettings.localize("UI_SETTINGS_AUDIO_PLACEHOLDER")
	if preview_label != null:
		preview_label.text = AccessibilitySettings.localize(
			"UI_SETTINGS_PREVIEW_LABEL",
			{"drifter": "Y33-H4W", "ap": 3}
		)
	if close_button != null:
		close_button.text = AccessibilitySettings.localize("UI_SETTINGS_CLOSE")


func _connect_signals() -> void:
	if reduced_motion_check != null:
		reduced_motion_check.toggled.connect(func(val: bool) -> void:
			AccessibilitySettings.reduced_motion = val
		)
	if camera_shake_check != null:
		camera_shake_check.toggled.connect(func(val: bool) -> void:
			AccessibilitySettings.camera_shake = val
		)
	if opaque_panels_check != null:
		opaque_panels_check.toggled.connect(func(val: bool) -> void:
			AccessibilitySettings.opaque_high_contrast_panels = val
		)
	if pseudo_loc_check != null:
		pseudo_loc_check.toggled.connect(func(val: bool) -> void:
			AccessibilitySettings.pseudo_loc = val
		)
	if accent_option != null:
		accent_option.item_selected.connect(func(idx: int) -> void:
			AccessibilitySettings.accent_preset = idx
		)
	if text_scale_option != null:
		text_scale_option.item_selected.connect(func(idx: int) -> void:
			match idx:
				1:
					AccessibilitySettings.text_scale = 1.15
				2:
					AccessibilitySettings.text_scale = 1.30
				_:
					AccessibilitySettings.text_scale = 1.0
		)
	if close_button != null:
		close_button.pressed.connect(_close_modal)

	if not AccessibilitySettings.settings_changed.is_connected(_on_settings_changed):
		AccessibilitySettings.settings_changed.connect(_on_settings_changed)
	if not AccessibilitySettings.theme_updated.is_connected(_on_theme_updated):
		AccessibilitySettings.theme_updated.connect(_on_theme_updated)


func _exit_tree() -> void:
	if AccessibilitySettings.settings_changed.is_connected(_on_settings_changed):
		AccessibilitySettings.settings_changed.disconnect(_on_settings_changed)
	if AccessibilitySettings.theme_updated.is_connected(_on_theme_updated):
		AccessibilitySettings.theme_updated.disconnect(_on_theme_updated)


func _on_settings_changed() -> void:
	_populate_controls()
	_refresh_localized_texts()


func _on_theme_updated() -> void:
	theme = AccessibilitySettings.ui_theme


func _close_modal() -> void:
	closed.emit()
	queue_free()
