## Settings.gd
## ============================================================
## Settings screen controller
##
## Owner: UI/UX Designer (layout & controls)
##        GDScript Developer (persistence via ConfigFile)
## ============================================================
extends Control

const Navigation = preload("res://scenes/game/network/SceneNavigation.gd")

const SAVE_PATH := "user://settings.cfg"
var _config := ConfigFile.new()

func _ready() -> void:
	$VBox/BackBtn.pressed.connect(_on_back_pressed)
	$VBox/VolumeSlider.value_changed.connect(_on_volume_changed)
	$VBox/FullscreenCheck.toggled.connect(_on_fullscreen_toggled)
	_load_settings()

# ------------------------------------------------------------------
# Persistence
# ------------------------------------------------------------------
func _load_settings() -> void:
	if _config.load(SAVE_PATH) == OK:
		var vol: float = _config.get_value("audio", "master_volume", 1.0)
		$VBox/VolumeSlider.value = vol
		AudioServer.set_bus_volume_db(0, linear_to_db(vol))

		var fs: bool = _config.get_value("display", "fullscreen", false)
		$VBox/FullscreenCheck.button_pressed = fs
		_apply_fullscreen(fs)

func _save_settings() -> void:
	_config.set_value("audio", "master_volume", $VBox/VolumeSlider.value)
	_config.set_value("display", "fullscreen", $VBox/FullscreenCheck.button_pressed)
	_config.save(SAVE_PATH)

# ------------------------------------------------------------------
# Control callbacks
# ------------------------------------------------------------------
func _on_volume_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(value))
	_save_settings()

func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_fullscreen(pressed)
	_save_settings()

func _on_back_pressed() -> void:
	Navigation.go_to(get_tree(), "res://scenes/ui/MainMenu.tscn")

func _apply_fullscreen(enabled: bool) -> void:
	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
