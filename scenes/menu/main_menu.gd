class_name MainMenu
extends Screen
## Main menu (GDD §3): title, rotating dice preview, a bar to choose the kind of dice,
## Start / Customize / Credits, and the version label.

signal start_requested

const PREVIEW_SPIN_SPEED := 0.6  # rad/s around the vertical axis.
const PREVIEW_SPIN_RAMP := 1.5  # rad/s²: the spin eases in instead of starting abruptly.

var _tray: DiceTray
var _spin_speed := 0.0

@onready var _customize_panel: CustomizePanel = %CustomizePanel
@onready var _credits_panel: CreditsPanel = %CreditsPanel
@onready var _picker: DicePicker = %DicePicker


## Called by Main before the screen enters the tree.
func setup(tray: DiceTray) -> void:
	_tray = tray


## The preview eases into a square-on rest with a small overshoot instead of freezing.
## The die finishes that motion on its own after this screen is gone.
func _on_start_pressed() -> void:
	_tray.finish_change()
	_tray.settle_spin(_spin_speed)
	start_requested.emit()


func _ready() -> void:
	assert(_tray != null, "MainMenu.setup() must be called before the screen is added.")
	%StartButton.pressed.connect(_on_start_pressed)
	%CustomizeButton.pressed.connect(_customize_panel.open)
	%CreditsButton.pressed.connect(_credits_panel.open)
	%VersionLabel.text = "v%s" % ProjectSettings.get_setting("application/config/version")
	_picker.select(Settings.dice_kind)
	_picker.chosen.connect(_on_dice_chosen)


func _on_dice_chosen(kind: String) -> void:
	Settings.dice_kind = kind
	_tray.change_kind(kind)


func _process(delta: float) -> void:
	if _tray.is_busy():
		_spin_speed = 0.0
		return
	_spin_speed = move_toward(_spin_speed, PREVIEW_SPIN_SPEED, PREVIEW_SPIN_RAMP * delta)
	_tray.spin(_spin_speed * delta)  # Around the vertical axis only: the dice stay flat.


## Android Back closes an open panel first, instead of leaving the app.
func handle_back() -> bool:
	for panel: BottomSheet in [_customize_panel, _credits_panel]:
		if panel.is_open():
			panel.close()
			return true
	return false
