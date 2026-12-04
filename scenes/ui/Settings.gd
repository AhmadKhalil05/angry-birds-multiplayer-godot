extends Control

signal back_requested
const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")
var opened_from_pause := false
var _leaving := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UIStyle.get_theme()
	$BackgroundImage.visible = not opened_from_pause
	$Shade.color = Color(0.14, 0.2, 0.12, 0.6) if opened_from_pause else Color(0, 0, 0, 0)
	for entry in [["master", %VolumeSlider, %MasterValue, Preferences.master_volume], ["music", %MusicSlider, %MusicValue, Preferences.music_volume], ["effects", %EffectsSlider, %EffectsValue, Preferences.effects_volume]]:
		var channel: String = entry[0]
		var slider: HSlider = entry[1]
		var value_label: Label = entry[2]
		slider.set_value_no_signal(entry[3])
		value_label.text = "%d%%" % roundi(slider.value * 100)
		slider.value_changed.connect(_change_volume.bind(channel, value_label))
	%FullscreenCheck.set_pressed_no_signal(Preferences.fullscreen)
	%FullscreenCheck.toggled.connect(Preferences.set_fullscreen)
	$VBox/BackBtn.pressed.connect(_back)
	UIStyle.bind_buttons(self)
	$VBox/BackBtn.grab_focus()
	UIStyle.appear($VBox)


func _change_volume(value: float, channel: String, value_label: Label) -> void:
	value_label.text = "%d%%" % roundi(value * 100)
	Preferences.set_volume(channel, value)


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	if opened_from_pause:
		back_requested.emit()
	else:
		Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_back()
