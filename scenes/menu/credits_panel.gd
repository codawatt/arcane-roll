class_name CreditsPanel
extends BottomSheet
## Credits and attribution: developer, third-party assets with their terms, and the
## Godot Engine notices its MIT license requires (engine license text, plus the
## engine's third-party components and their full license texts, shown on request).

## [heading, body] pairs. Keep in sync with THIRD_PARTY_NOTICES.md in the repository.
const CREDITS := [
	["Design & development", "Roșca Dragoș-Florin\ngithub.com/codawatt/arcane-roll"],
	[
		"Sound effects",
		(
			"Casino Audio, Interface Sounds, Impact Sounds\n"
			+ "by Kenney, kenney.nl - CC0 1.0 Universal (public domain)"
		)
	],
	[
		"Font",
		"Dungeon Crawler CB by sadboy\nSIL Open Font License 1.1 - text in the licenses below"
	],
	["Engine", "Made with Godot Engine\ngodotengine.org"],
]

## Parts of the Android version that Godot does not name itself.
const ANDROID_NOTICES := "res://assets/licenses/android.txt"

var _license_text: RichTextLabel
var _licenses_button: Button

@onready var _scroll: ScrollContainer = %Scroll
@onready var _body: VBoxContainer = %Body


func _ready() -> void:
	super()  # BottomSheet setup: anchoring, tap-outside, hidden start.
	%DoneButton.pressed.connect(close)
	for entry: Array in CREDITS:
		_add_section(entry[0], entry[1])
	# Required by Godot's MIT license: the engine's own license text.
	_add_section("Godot Engine license", _unwrap(Engine.get_license_text()))

	_licenses_button = Button.new()
	_licenses_button.add_theme_font_size_override("font_size", 44)
	_licenses_button.custom_minimum_size.y = 120.0
	_licenses_button.mouse_filter = Control.MOUSE_FILTER_PASS  # Drags on it still scroll.
	_licenses_button.pressed.connect(_toggle_licenses)
	_body.add_child(_licenses_button)
	_license_text = _make_text(26)
	_license_text.visible = false
	_body.add_child(_license_text)
	_update_licenses_button()


## Always open at the top, with the long license list collapsed.
func _on_opening() -> void:
	_license_text.visible = false
	_update_licenses_button()
	_scroll.scroll_vertical = 0


func _add_section(heading: String, body: String) -> void:
	var title := Label.new()
	title.text = heading
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", UiStyle.accent())
	_body.add_child(title)
	var text := _make_text(34)
	text.text = body
	_body.add_child(text)
	var gap := Control.new()
	gap.custom_minimum_size.y = 16.0
	_body.add_child(gap)


## Longer text uses the engine's plain font: the title font is hard to read when small
## and has no accented letters.
func _make_text(font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.add_theme_font_override("normal_font", ThemeDB.fallback_font)
	label.add_theme_color_override("default_color", Color(0.87, 0.85, 0.93))
	label.bbcode_enabled = false
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Let drags reach the ScrollContainer.
	label.add_theme_font_size_override("normal_font_size", font_size)
	return label


## The license comes with fixed line ends for a wide terminal. Joins the lines of each
## paragraph, so they wrap to the screen. Only line ends change, no words.
static func _unwrap(text: String) -> String:
	var result := ""
	for line: String in text.strip_edges().split("\n"):
		var paragraph_ended := (
			result.is_empty() or line.is_empty() or result[-1] in ["\n", ".", ":"]
		)
		if not result.is_empty():
			result += "\n" if paragraph_ended else " "
		result += line
	return result


func _toggle_licenses() -> void:
	if _license_text.text.is_empty():
		_license_text.text = _third_party_text()  # Built on first use: it is long.
	_license_text.visible = not _license_text.visible
	_update_licenses_button()


func _update_licenses_button() -> void:
	_licenses_button.text = ("Hide" if _license_text.visible else "Show") + " third-party licenses"


## The engine's bundled third-party components, their copyright holders and licenses,
## followed by each license's full text, straight from the running engine.
func _third_party_text() -> String:
	var lines := PackedStringArray(
		["Godot Engine includes the following third-party components:", ""]
	)
	for component: Dictionary in Engine.get_copyright_info():
		lines.append(component["name"])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("  Copyright " + holder)
			lines.append("  License: " + part["license"])
		lines.append("")
	lines.append(FileAccess.get_file_as_string(ANDROID_NOTICES))
	var licenses := Engine.get_license_info()
	for license_name: String in licenses:
		lines.append("--- %s ---" % license_name)
		lines.append(licenses[license_name])
		lines.append("")
	return "\n".join(lines)
