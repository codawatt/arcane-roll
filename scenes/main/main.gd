extends Node
## App root. Owns the persistent background, 3D world and UI layers,
## swaps screens, applies the display safe area, and routes Android Back
## and app-pause events to the active screen.

enum ScreenId { MAIN_MENU, ROLL }

const MAIN_MENU_SCENE: PackedScene = preload("res://scenes/menu/main_menu.tscn")
const ROLL_SCREEN_SCENE: PackedScene = preload("res://scenes/roll/roll_screen.tscn")

## The layout is made for 9:16. Up to that width the die keeps its share of the width.
const LAYOUT_ASPECT := 9.0 / 16.0

var _current_screen: Screen = null
var _current_id: ScreenId = ScreenId.MAIN_MENU

@onready var _safe_area: MarginContainer = $UILayer/SafeArea
@onready var _screen_host: Control = $UILayer/SafeArea/ScreenHost
@onready var _tray: DiceTray = $World/DiceTray
@onready var _camera: Camera3D = $World/CameraRig/Camera3D
@onready var _camera_fov := _camera.fov
@onready var _background: AppBackground = $BackgroundLayer/Background


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	Settings.changed.connect(_apply_accent)
	_apply_accent()
	get_viewport().size_changed.connect(_apply_safe_area)
	get_viewport().size_changed.connect(_fit_camera)
	_apply_safe_area()
	_fit_camera()
	_tray.set_kind(Settings.dice_kind)
	_background.set_bands_shown(false, false)  # Start hidden; the menu slides them in.
	_show_main_menu()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_handle_back()
		NOTIFICATION_APPLICATION_PAUSED:
			if _current_screen != null:
				_current_screen.on_app_paused()


func _unhandled_input(event: InputEvent) -> void:
	# Desktop stand-in for Android Back. On Android, the notification above handles it.
	if not OS.has_feature("android") and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_handle_back()


func _handle_back() -> void:
	if _current_screen != null and _current_screen.handle_back():
		return
	match _current_id:
		ScreenId.ROLL:
			_show_main_menu()
		ScreenId.MAIN_MENU:
			get_tree().quit()


func _show_main_menu() -> void:
	var menu := MAIN_MENU_SCENE.instantiate() as MainMenu
	menu.setup(_tray)
	# Deferred: the old screen is freed while its own button signal is still emitting.
	menu.start_requested.connect(_show_roll_screen, CONNECT_DEFERRED)
	_swap_screen(menu, ScreenId.MAIN_MENU)
	_background.set_bands_shown(true)


func _show_roll_screen() -> void:
	var roll := ROLL_SCREEN_SCENE.instantiate() as RollController
	_tray.finish_change()
	roll.setup(_tray)
	roll.exit_requested.connect(_show_main_menu, CONNECT_DEFERRED)
	_swap_screen(roll, ScreenId.ROLL)
	_background.set_bands_shown(false)


func _swap_screen(new_screen: Screen, id: ScreenId) -> void:
	if _current_screen != null:
		_screen_host.remove_child(_current_screen)  # Hide immediately, no 1-frame overlap.
		_current_screen.queue_free()
	_current_screen = new_screen
	_current_id = id
	_screen_host.add_child(new_screen)
	UiStyle.fade_in(new_screen)


## Every button in the app reacts to being pressed.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		UiStyle.add_press_feedback(node as BaseButton)


func _apply_accent() -> void:
	UiStyle.apply_accent(ThemeDB.get_project_theme())


## On wider screens (tablets) the die keeps its share of the height instead, so that it
## never grows into the texts above and below it.
func _fit_camera() -> void:
	var view := get_viewport().get_visible_rect().size
	if view.x / view.y <= LAYOUT_ASPECT:
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.fov = _camera_fov
	else:
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_camera_fov) / 2.0) / LAYOUT_ASPECT))


## Converts the OS safe area (window pixels) into viewport units and applies it
## as margins, so UI never sits under cutouts or system bars.
## Desktop reports monitor-level areas, so margins stay zero there.
func _apply_safe_area() -> void:
	var margins := Vector4.ZERO  # left, top, right, bottom
	if OS.has_feature("mobile"):
		var window_size := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if window_size.x > 0.0 and window_size.y > 0.0:
			var to_viewport := get_viewport().get_visible_rect().size / window_size
			margins = Vector4(
				safe.position.x * to_viewport.x,
				safe.position.y * to_viewport.y,
				(window_size.x - safe.end.x) * to_viewport.x,
				(window_size.y - safe.end.y) * to_viewport.y
			)
	_safe_area.add_theme_constant_override("margin_left", roundi(margins.x))
	_safe_area.add_theme_constant_override("margin_top", roundi(margins.y))
	_safe_area.add_theme_constant_override("margin_right", roundi(margins.z))
	_safe_area.add_theme_constant_override("margin_bottom", roundi(margins.w))
